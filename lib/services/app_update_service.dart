import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';

class AppUpdateStatus {
  const AppUpdateStatus.upToDate()
      : updateRequired = false,
        currentVersion = null,
        currentBuildNumber = null,
        latestVersion = null,
        latestBuildNumber = null,
        updateUri = null;

  const AppUpdateStatus.required({
    required this.currentVersion,
    required this.currentBuildNumber,
    required this.latestVersion,
    required this.latestBuildNumber,
    required this.updateUri,
  }) : updateRequired = true;

  final bool updateRequired;
  final String? currentVersion;
  final int? currentBuildNumber;
  final String? latestVersion;
  final int? latestBuildNumber;
  final Uri? updateUri;

  String get currentVersionLabel =>
      _formatVersion(currentVersion, currentBuildNumber);

  String get latestVersionLabel =>
      _formatVersion(latestVersion, latestBuildNumber);

  static String _formatVersion(String? version, int? buildNumber) {
    if (version == null) return '';
    if (buildNumber == null) return version;
    return '$version+$buildNumber';
  }
}

class AppUpdateService {
  AppUpdateService({
    http.Client? client,
    Future<PackageInfo> Function()? packageInfoLoader,
    bool? isMobileTarget,
    Uri? policyUri,
    Duration requestTimeout = const Duration(seconds: 4),
  })  : _client = client ?? http.Client(),
        _packageInfoLoader = packageInfoLoader ?? PackageInfo.fromPlatform,
        _isMobileTargetOverride = isMobileTarget,
        _policyUri = policyUri ?? defaultPolicyUri,
        _requestTimeout = requestTimeout;

  static const String defaultPolicyUrl =
      'https://raw.githubusercontent.com/walidelsayedgemini-dev/islamic_prayer_app/main/app_update.json';
  static final Uri defaultPolicyUri = Uri.parse(defaultPolicyUrl);

  static const Set<String> _allowedUpdateHosts = {
    'github.com',
    'play.google.com',
    'apps.apple.com',
  };

  final http.Client _client;
  final Future<PackageInfo> Function() _packageInfoLoader;
  final bool? _isMobileTargetOverride;
  final Uri _policyUri;
  final Duration _requestTimeout;

  bool get _isMobileTarget {
    if (_isMobileTargetOverride case final override?) return override;
    return !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
  }

  Future<AppUpdateStatus> checkForUpdate() async {
    if (!_isMobileTarget) return const AppUpdateStatus.upToDate();

    try {
      final installed = await _packageInfoLoader();
      final response = await _client.get(
        _policyUri,
        headers: const {
          'Accept': 'application/json',
          'Cache-Control': 'no-cache',
        },
      ).timeout(_requestTimeout);
      if (response.statusCode != 200) {
        return const AppUpdateStatus.upToDate();
      }

      final decoded = jsonDecode(response.body);
      if (decoded is! Map<String, dynamic>) {
        return const AppUpdateStatus.upToDate();
      }

      final latestVersion = decoded['latestVersion'];
      final latestBuildNumber = _parseBuildNumber(decoded['latestBuildNumber']);
      final updateUrl = decoded['updateUrl'];
      final installedBuildNumber = int.tryParse(installed.buildNumber);
      if (latestVersion is! String ||
          latestBuildNumber == null ||
          latestBuildNumber < 0 ||
          installedBuildNumber == null ||
          installedBuildNumber < 0 ||
          !_isValidVersion(latestVersion) ||
          !_isValidVersion(installed.version) ||
          updateUrl is! String) {
        return const AppUpdateStatus.upToDate();
      }

      final updateUri = Uri.tryParse(updateUrl);
      if (updateUri == null ||
          updateUri.scheme != 'https' ||
          !_allowedUpdateHosts.contains(updateUri.host.toLowerCase())) {
        return const AppUpdateStatus.upToDate();
      }

      final versionComparison =
          compareVersionNames(installed.version, latestVersion);
      final updateRequired = versionComparison < 0 ||
          (versionComparison == 0 && installedBuildNumber < latestBuildNumber);
      if (!updateRequired) return const AppUpdateStatus.upToDate();

      return AppUpdateStatus.required(
        currentVersion: installed.version,
        currentBuildNumber: installedBuildNumber,
        latestVersion: latestVersion,
        latestBuildNumber: latestBuildNumber,
        updateUri: updateUri,
      );
    } catch (error) {
      // Updates must not make the app unusable when a device is offline or the
      // public policy endpoint is temporarily unavailable.
      debugPrint('App update check unavailable: $error');
      return const AppUpdateStatus.upToDate();
    }
  }

  static int compareVersionNames(String left, String right) {
    final leftParts = _versionParts(left);
    final rightParts = _versionParts(right);
    if (leftParts == null || rightParts == null) return 0;

    final count = leftParts.length > rightParts.length
        ? leftParts.length
        : rightParts.length;
    for (var index = 0; index < count; index++) {
      final leftPart = index < leftParts.length ? leftParts[index] : 0;
      final rightPart = index < rightParts.length ? rightParts[index] : 0;
      if (leftPart != rightPart) return leftPart.compareTo(rightPart);
    }
    return 0;
  }

  static bool _isValidVersion(String value) => _versionParts(value) != null;

  static List<int>? _versionParts(String value) {
    var normalized = value.trim();
    if (normalized.startsWith('v') || normalized.startsWith('V')) {
      normalized = normalized.substring(1);
    }
    final core = normalized.split(RegExp(r'[-+]')).first;
    if (!RegExp(r'^\d+(?:\.\d+)*$').hasMatch(core)) return null;
    return core.split('.').map(int.parse).toList();
  }

  static int? _parseBuildNumber(Object? value) {
    if (value is int) return value;
    if (value is String) return int.tryParse(value);
    return null;
  }
}
