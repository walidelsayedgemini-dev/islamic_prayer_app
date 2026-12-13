import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:islamic_prayer_app/models/adhkar_session.dart';
import 'package:islamic_prayer_app/models/backup_bundle.dart';
import 'package:islamic_prayer_app/services/adhkar_session_store.dart';
import 'package:islamic_prayer_app/services/backup_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
      'guided-session and simple-view preferences round trip, undo stays internal',
      () async {
    final preferences = await SharedPreferences.getInstance();
    final session = jsonEncode({
      'v': 2,
      'selectedPeriod': 'morning',
      'periods': {
        'morning': {
          'index': 1,
          'counts': {'morning-item': 2},
          'completed': false
        },
        'evening': {'index': 0, 'counts': {}, 'completed': false},
      },
    });
    await preferences.setString('adhkar_guided_session_v1', session);
    await preferences.setBool('tasbih_simple_view_enabled', true);
    await preferences.setString('tasbih_last_reset_snapshot', '{"counter":10}');
    final raw = await BackupService.exportBackup(preferences: preferences);
    final preview = await BackupService.inspectBackup(raw);
    expect(preview.bundle.values['adhkar_guided_session_v1'], session);
    expect(preview.bundle.values['tasbih_simple_view_enabled'], isTrue);
    expect(
        preview.bundle.values, isNot(contains('tasbih_last_reset_snapshot')));
    await preferences.remove('adhkar_guided_session_v1');
    await preferences.setBool('tasbih_simple_view_enabled', false);
    final report =
        await BackupService.restorePreview(preview, preferences: preferences);
    expect(report.succeeded, isTrue);
    expect(report.restoredCount, 2);
    expect(preferences.getString('adhkar_guided_session_v1'), session);
    expect(preferences.getBool('tasbih_simple_view_enabled'), isTrue);
    expect(
        preferences.getString('tasbih_last_reset_snapshot'), '{"counter":10}');
    final morning = await AdhkarSessionStore.load(
      validIds: ['morning-item'],
      itemCount: 4,
      period: AdhkarSessionPeriod.morning,
    );
    final evening = await AdhkarSessionStore.load(
      validIds: ['morning-item'],
      itemCount: 4,
      period: AdhkarSessionPeriod.evening,
    );
    expect(morning?.itemIndex, 1);
    expect(morning?.counts['morning-item'], 2);
    expect(evening?.itemIndex, 0);
    expect(evening?.counts, isEmpty);
  });

  test('session progress and presentation settings use independent categories',
      () {
    expect(BackupBundle.categoryForKey('adhkar_guided_session_v1'),
        BackupCategory.prayerWorship);
    expect(BackupBundle.categoryForKey('tasbih_simple_view_enabled'),
        BackupCategory.preferences);
    final worship = BackupBundle.capture({
      'adhkar_guided_session_v1': '{"v":2}',
      'tasbih_simple_view_enabled': true,
    }, categories: {
      BackupCategory.prayerWorship
    });
    expect(worship.values.keys, ['adhkar_guided_session_v1']);
  });
}
