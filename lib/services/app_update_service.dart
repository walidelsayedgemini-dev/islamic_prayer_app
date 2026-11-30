import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

/// Storage boundary for the most recently validated remote update policy.
/// Implementations should store only the policy JSON, never device data.
abstract interface class UpdatePolicyCache {
  Future<String?> read();

  Future<void> write(String policyJson);
}

class AppUpdateService {
  AppUpdateService({
    http.Client? client,
    Future<PackageInfo> Function()? packageInfoLoader,
    bool? isMobileTarget,
    Uri? policyUri,
    Duration requestTimeout = const Duration(seconds: 4),
    UpdatePolicyCache? policyCache,
  })  : _client = client ?? http.Client(),
        _packageInfoLoader = packageInfoLoader ?? PackageInfo.fromPlatform,
        _isMobileTargetOverride = isMobileTarget,
        _policyUri = policyUri ?? defaultPolicyUri,
        _requestTimeout = requestTimeout,
        _policyCache = policyCache ?? _SharedPreferencesUpdatePolicyCache();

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
  final UpdatePolicyCache _policyCache;

  bool get _isMobileTarget {
    if (_isMobileTargetOverride case final override?) return override;
    return !kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.android ||
            defaultTargetPlatform == TargetPlatform.iOS);
  }

  Future<AppUpdateStatus> checkForUpdate() async {
    if (!_isMobileTarget) return const AppUpdateStatus.upToDate();

    late final PackageInfo installed;
    try {
      installed = await _packageInfoLoader();
    } catch (error) {
      debugPrint('App update check unavailable: $error');
      return const AppUpdateStatus.upToDate();
    }

    final installedBuildNumber = int.tryParse(installed.buildNumber);
    if (installedBuildNumber == null ||
        installedBuildNumber < 0 ||
        !_isValidVersion(installed.version)) {
      return const AppUpdateStatus.upToDate();
    }

    late final http.Response response;
    try {
      response = await _client.get(
        _policyUri,
        headers: const {
          'Accept': 'application/json',
          'Cache-Control': 'no-cache',
        },
      ).timeout(_requestTimeout);
    } catch (error) {
      // A temporary connectivity failure may use only a previously validated
      // policy. Missing or invalid cached data remains fail-open.
      debugPrint('App update policy unavailable: $error');
      return _statusFromCache(installed, installedBuildNumber);
    }

    if (response.statusCode != 200) {
      return _statusFromCache(installed, installedBuildNumber);
    }

    final policy = _parsePolicy(response.body);
    if (policy == null) {
      // An invalid response is not an offline condition and must not replace
      // (or apply) a previously cached policy.
      return const AppUpdateStatus.upToDate();
    }

    try {
      await _policyCache.write(policy.toJson());
    } catch (error) {
      // Persistence is best-effort; a valid live policy is still authoritative.
      debugPrint('App update policy cache unavailable: $error');
    }
    return _statusFor(installed, installedBuildNumber, policy);
  }

  Future<AppUpdateStatus> _statusFromCache(
    PackageInfo installed,
    int installedBuildNumber,
  ) async {
    try {
      final cachedPolicyJson = await _policyCache.read();
      if (cachedPolicyJson == null) {
        return const AppUpdateStatus.upToDate();
      }
      final policy = _parsePolicy(cachedPolicyJson);
      if (policy == null) {
        return const AppUpdateStatus.upToDate();
      }
      return _statusFor(installed, installedBuildNumber, policy);
    } catch (error) {
      // Corrupt/unreadable local cache must never prevent app startup.
      debugPrint('Cached app update policy unavailable: $error');
      return const AppUpdateStatus.upToDate();
    }
  }

  static _UpdatePolicy? _parsePolicy(String json) {
    try {
      final decoded = jsonDecode(json);
      if (decoded is! Map<String, dynamic>) return null;

      final latestVersion = decoded['latestVersion'];
      final latestBuildNumber = _parseBuildNumber(decoded['latestBuildNumber']);
      final updateUrl = decoded['updateUrl'];
      if (latestVersion is! String ||
          !_isValidVersion(latestVersion) ||
          latestBuildNumber == null ||
          latestBuildNumber < 0 ||
          updateUrl is! String) {
        return null;
      }

      final updateUri = Uri.tryParse(updateUrl);
      if (updateUri == null ||
          updateUri.scheme.toLowerCase() != 'https' ||
          updateUri.host.isEmpty ||
          updateUri.userInfo.isNotEmpty ||
          updateUri.port != 443 ||
          !_allowedUpdateHosts.contains(updateUri.host.toLowerCase())) {
        return null;
      }

      return _UpdatePolicy(
        latestVersion: latestVersion,
        latestBuildNumber: latestBuildNumber,
        updateUri: updateUri,
      );
    } on FormatException {
      return null;
    }
  }

  static AppUpdateStatus _statusFor(
    PackageInfo installed,
    int installedBuildNumber,
    _UpdatePolicy policy,
  ) {
    final versionComparison =
        compareVersionNames(installed.version, policy.latestVersion);
    final updateRequired = versionComparison < 0 ||
        (versionComparison == 0 &&
            installedBuildNumber < policy.latestBuildNumber);
    if (!updateRequired) return const AppUpdateStatus.upToDate();

    return AppUpdateStatus.required(
      currentVersion: installed.version,
      currentBuildNumber: installedBuildNumber,
      latestVersion: policy.latestVersion,
      latestBuildNumber: policy.latestBuildNumber,
      updateUri: policy.updateUri,
    );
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
    final parts = core.split('.').map(int.tryParse).toList();
    if (parts.any((part) => part == null)) return null;
    return parts.cast<int>();
  }

  static int? _parseBuildNumber(Object? value) {
    if (value is int) return value;
    if (value is String) return int.tryParse(value);
    return null;
  }
}

class _UpdatePolicy {
  const _UpdatePolicy({
    required this.latestVersion,
    required this.latestBuildNumber,
    required this.updateUri,
  });

  final String latestVersion;
  final int latestBuildNumber;
  final Uri updateUri;

  String toJson() => jsonEncode({
        'latestVersion': latestVersion,
        'latestBuildNumber': latestBuildNumber,
        'updateUrl': updateUri.toString(),
      });
}

class _SharedPreferencesUpdatePolicyCache implements UpdatePolicyCache {
  static const String _key = 'app_update_validated_policy_v1';

  @override
  Future<String?> read() async {
    final preferences = await SharedPreferences.getInstance();
    return preferences.getString(_key);
  }

  @override
  Future<void> write(String policyJson) async {
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_key, policyJson);
  }
}
