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

Future<AppUpdateStatus> _check({
  required String installedVersion,
  required String installedBuildNumber,
  required String latestVersion,
  required int latestBuildNumber,
}) async {
  final client = MockClient((request) async {
    expect(request.url, AppUpdateService.defaultPolicyUri);
    return http.Response(
      jsonEncode({
        'latestVersion': latestVersion,
        'latestBuildNumber': latestBuildNumber,
        'updateUrl': _updateUri,
      }),
      200,
      headers: const {'content-type': 'application/json'},
    );
  });

  addTearDown(client.close);
  return AppUpdateService(
    client: client,
    isMobileTarget: true,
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

    test('compares version components numerically', () {
      expect(AppUpdateService.compareVersionNames('1.0.10', '1.0.9'), 1);
      expect(AppUpdateService.compareVersionNames('1.2', '1.2.0'), 0);
      expect(AppUpdateService.compareVersionNames('v2.0.0', '1.99.99'), 1);
    });

    test('fails open when the policy endpoint is unavailable', () async {
      final client = MockClient((_) async => throw Exception('offline'));
      addTearDown(client.close);

      final status = await AppUpdateService(
        client: client,
        isMobileTarget: true,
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
