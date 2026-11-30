import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:islamic_prayer_app/services/app_update_service.dart';
import 'package:package_info_plus/package_info_plus.dart';

const _updateUri =
    'https://github.com/walidelsayedgemini-dev/islamic_prayer_app/releases/latest';

PackageInfo _packageInfo({
  String version = '1.0.4',
  String buildNumber = '5',
}) {
  return PackageInfo(
    appName: 'الفردوس',
    packageName: 'com.islamic.app.islamic_prayer_app',
    version: version,
    buildNumber: buildNumber,
    buildSignature: 'test-signature',
  );
}

Map<String, Object> _policy({
  String latestVersion = '1.0.5',
  Object latestBuildNumber = 6,
  String updateUrl = _updateUri,
}) =>
    {
      'latestVersion': latestVersion,
      'latestBuildNumber': latestBuildNumber,
      'updateUrl': updateUrl,
    };

class _MemoryPolicyCache implements UpdatePolicyCache {
  _MemoryPolicyCache([this.value]);

  String? value;
  int writes = 0;

  @override
  Future<String?> read() async => value;

  @override
  Future<void> write(String policyJson) async {
    writes++;
    value = policyJson;
  }
}

Future<AppUpdateStatus> _check({
  required String installedVersion,
  required String installedBuildNumber,
  required String latestVersion,
  required int latestBuildNumber,
}) async {
  final client = MockClient((request) async {
    expect(request.url, AppUpdateService.defaultPolicyUri);
    return http.Response(
      jsonEncode(_policy(
        latestVersion: latestVersion,
        latestBuildNumber: latestBuildNumber,
      )),
      200,
      headers: const {'content-type': 'application/json'},
    );
  });
  addTearDown(client.close);
  return AppUpdateService(
    client: client,
    isMobileTarget: true,
    policyCache: _MemoryPolicyCache(),
    packageInfoLoader: () async => _packageInfo(
      version: installedVersion,
      buildNumber: installedBuildNumber,
    ),
  ).checkForUpdate();
}

void main() {
  group('AppUpdateService', () {
    test('requires every newer release version', () async {
      final status = await _check(
        installedVersion: '1.0.4',
        installedBuildNumber: '5',
        latestVersion: '1.0.5',
        latestBuildNumber: 6,
      );
      expect(status.updateRequired, isTrue);
      expect(status.currentVersionLabel, '1.0.4+5');
      expect(status.latestVersionLabel, '1.0.5+6');
      expect(status.updateUri, Uri.parse(_updateUri));
    });

    test('requires a newer build even when the display version is unchanged',
        () async {
      final status = await _check(
        installedVersion: '1.0.4',
        installedBuildNumber: '5',
        latestVersion: '1.0.4',
        latestBuildNumber: 6,
      );
      expect(status.updateRequired, isTrue);
    });

    test('does not block the latest build or a newer installed version',
        () async {
      final latest = await _check(
        installedVersion: '1.0.4',
        installedBuildNumber: '5',
        latestVersion: '1.0.4',
        latestBuildNumber: 5,
      );
      final newerInstalled = await _check(
        installedVersion: '1.0.10',
        installedBuildNumber: '2',
        latestVersion: '1.0.9',
        latestBuildNumber: 99,
      );
      expect(latest.updateRequired, isFalse);
      expect(newerInstalled.updateRequired, isFalse);
    });

    test('caches a validated online policy without extra remote fields',
        () async {
      final cache = _MemoryPolicyCache();
      final client = MockClient((_) async => http.Response(
            jsonEncode({..._policy(), 'untrustedExtra': 'not cached'}),
            200,
          ));
      addTearDown(client.close);

      final status = await AppUpdateService(
        client: client,
        isMobileTarget: true,
        policyCache: cache,
        packageInfoLoader: () async => _packageInfo(),
      ).checkForUpdate();

      expect(status.updateRequired, isTrue);
      expect(cache.writes, 1);
      expect(
        jsonDecode(cache.value!) as Map<String, dynamic>,
        _policy(),
      );
    });

    test('uses a valid cached policy when offline', () async {
      final cache = _MemoryPolicyCache(jsonEncode(_policy()));
      final client = MockClient((_) async => throw Exception('offline'));
      addTearDown(client.close);

      final status = await AppUpdateService(
        client: client,
        isMobileTarget: true,
        policyCache: cache,
        packageInfoLoader: () async => _packageInfo(),
      ).checkForUpdate();

      expect(status.updateRequired, isTrue);
      expect(status.latestVersionLabel, '1.0.5+6');
      expect(status.updateUri, Uri.parse(_updateUri));
      expect(cache.writes, 0);
    });

    test('fails open when offline with a corrupt cached policy', () async {
      final cache = _MemoryPolicyCache('{bad json');
      final client = MockClient((_) async => throw Exception('offline'));
      addTearDown(client.close);

      final status = await AppUpdateService(
        client: client,
        isMobileTarget: true,
        policyCache: cache,
        packageInfoLoader: () async => _packageInfo(),
      ).checkForUpdate();

      expect(status.updateRequired, isFalse);
      expect(cache.writes, 0);
    });

    test('invalid remote policy does not overwrite valid cached policy',
        () async {
      final validCachedPolicy = jsonEncode(_policy());
      final cache = _MemoryPolicyCache(validCachedPolicy);
      final client = MockClient((_) async => http.Response(
            jsonEncode(_policy(
              latestVersion: 'not-a-version',
              latestBuildNumber: 999,
            )),
            200,
          ));
      addTearDown(client.close);

      final status = await AppUpdateService(
        client: client,
        isMobileTarget: true,
        policyCache: cache,
        packageInfoLoader: () async => _packageInfo(),
      ).checkForUpdate();

      expect(status.updateRequired, isFalse);
      expect(cache.value, validCachedPolicy);
      expect(cache.writes, 0);
    });

    test('uses the cached policy after a request timeout', () async {
      final cache = _MemoryPolicyCache(jsonEncode(_policy()));
      final requestNeverCompletes = Completer<http.Response>();
      final client = MockClient((_) => requestNeverCompletes.future);
      addTearDown(client.close);

      final status = await AppUpdateService(
        client: client,
        isMobileTarget: true,
        policyCache: cache,
        requestTimeout: const Duration(milliseconds: 10),
        packageInfoLoader: () async => _packageInfo(),
      ).checkForUpdate();

      expect(status.updateRequired, isTrue);
      expect(cache.writes, 0);
    });

    test('compares version components numerically', () {
      expect(AppUpdateService.compareVersionNames('1.0.10', '1.0.9'), 1);
      expect(AppUpdateService.compareVersionNames('1.2', '1.2.0'), 0);
      expect(AppUpdateService.compareVersionNames('v2.0.0', '1.99.99'), 1);
    });

    test('fails open when the policy endpoint is unavailable and cache empty',
        () async {
      final client = MockClient((_) async => throw Exception('offline'));
      addTearDown(client.close);
      final status = await AppUpdateService(
        client: client,
        isMobileTarget: true,
        policyCache: _MemoryPolicyCache(),
        packageInfoLoader: () async => _packageInfo(),
      ).checkForUpdate();
      expect(status.updateRequired, isFalse);
    });

    test('does not request a policy on non-mobile targets', () async {
      var requestCount = 0;
      var packageInfoRead = false;
      final client = MockClient((_) async {
        requestCount++;
        return http.Response('{}', 200);
      });
      addTearDown(client.close);
      final status = await AppUpdateService(
        client: client,
        isMobileTarget: false,
        policyCache: _MemoryPolicyCache(),
        packageInfoLoader: () async {
          packageInfoRead = true;
          return _packageInfo();
        },
      ).checkForUpdate();
      expect(status.updateRequired, isFalse);
      expect(requestCount, 0);
      expect(packageInfoRead, isFalse);
    });
  });
}
