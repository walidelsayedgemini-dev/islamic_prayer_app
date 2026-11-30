import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_prayer_app/models/backup_bundle.dart';
import 'package:islamic_prayer_app/screens/backup_screen.dart';
import 'package:islamic_prayer_app/services/backup_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues(<String, Object>{});
  });

  test('export is allowlisted and omits coordinates, system, audio and alarms',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'firdaws_total_dhikr': 42,
      'theme': 'emerald_gold',
      'quran_khatma_plan_v1': jsonEncode(<String, Object?>{
        'startedAt': 1764417600000,
        'targetType': 'dailyPages',
        'targetValue': 5,
        'completedPages': <int>[1, 2, 3],
      }),
      'quran_khatma_auto_record_on_save_v1': true,
      'firdaws_game_journey_v1': jsonEncode(<String, Object?>{
        'version': 1,
        'completedStages': <String>['journey_memory_gate'],
      }),
      'lat': 24.7,
      'lng': 46.6,
      'adhan_voice': 'madinah',
      'reminder_quiet_enabled_v1': true,
      BackupService.reminderEnabledKey: true,
      'flutter.system.key': 'system-value',
      'last_backup_at': 'previous-export',
      'firdaws_user_profile': '{"private":"profile"}',
    });
    final raw = await BackupService.exportBackup(
      now: DateTime.utc(2026, 1, 2),
    );
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final data = decoded['data'] as Map<String, dynamic>;

    expect(decoded['version'], BackupBundle.currentVersion);
    expect(
      data.keys,
      containsAll(<String>[
        'theme',
        'firdaws_total_dhikr',
        'quran_khatma_plan_v1',
        'quran_khatma_auto_record_on_save_v1',
        'firdaws_game_journey_v1',
      ]),
    );
    expect(data.keys, isNot(contains('lat')));
    expect(data.keys, isNot(contains('lng')));
    expect(data.keys, isNot(contains('adhan_voice')));
    expect(data.keys, isNot(contains('reminder_quiet_enabled_v1')));
    expect(data.keys, isNot(contains(BackupService.reminderEnabledKey)));
    expect(data.keys, isNot(contains('flutter.system.key')));
    expect(data.keys, isNot(contains('last_backup_at')));
    expect(data.keys, isNot(contains('firdaws_user_profile')));
    expect(raw, isNot(contains('24.7')));
  });

  test('last backup time is recorded only after explicit successful copy',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    await BackupService.exportBackup(now: DateTime.utc(2026, 1, 2));
    expect(await BackupService.lastBackupAt(), isNull);

    final successAt = DateTime.utc(2026, 1, 3, 12);
    await BackupService.markSuccessfulExport(at: successAt);
    expect(await BackupService.lastBackupAt(), successAt);
  });

  test('restore summary exposes counts but never preference values', () async {
    SharedPreferences.setMockInitialValues(<String, Object>{'theme': 'day'});
    final bundle = BackupBundle.capture(
      <String, Object?>{
        'theme': 'emerald_gold',
        'firdaws_total_dhikr': 7,
      },
      exportedAt: DateTime.utc(2026, 1, 2),
    );
    final preview = await BackupService.inspectBackup(bundle.toPlainText());
    final summary = await BackupService.summarizeRestore(preview);

    expect(summary.updatedCount, 1);
    expect(summary.addedCount, 1);
    expect(summary.unchangedCount, 0);
    expect(summary.toString(), isNot(contains('emerald_gold')));
  });

  test('v1 plaintext preview imports only allowlisted, structurally valid keys',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'lat': 15.0,
      'theme': 'day',
    });
    final oldBackup = jsonEncode(<String, Object?>{
      'app': 'firdaws',
      'version': 1,
      'exportedAt': '2025-04-03T00:00:00.000Z',
      'data': <String, Object?>{
        'theme': <String, Object>{'t': 's', 'v': 'emerald_gold'},
        'firdaws_total_dhikr': <String, Object>{'t': 'i', 'v': 81},
        'lat': <String, Object>{'t': 'd', 'v': 1.25},
        'unknown_pref': <String, Object>{'t': 's', 'v': 'ignored'},
      },
    });

    final preview = await BackupService.inspectBackup(oldBackup);
    expect(preview.isLegacy, isTrue);
    expect(preview.isEncrypted, isFalse);
    expect(preview.restoreCount, 2);
    expect(preview.ignoredKeyCount, 2);
    final report = await BackupService.restorePreview(preview);
    final prefs = await SharedPreferences.getInstance();
    expect(report.succeeded, isTrue);
    expect(prefs.getString('theme'), 'emerald_gold');
    expect(prefs.getInt('firdaws_total_dhikr'), 81);
    expect(prefs.getDouble('lat'), 15.0);
    expect(prefs.get('unknown_pref'), isNull);
  });

  test('invalid JSON stored in an allowlisted field is rejected before writes',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{'theme': 'day'});
    final raw = jsonEncode(<String, Object?>{
      'app': 'firdaws',
      'version': 2,
      'exportedAt': '2026-01-01T00:00:00.000Z',
      'encrypted': false,
      'data': <String, Object?>{
        'firdaws_prayer_logs': <String, Object>{'t': 's', 'v': '{not-json'},
        'theme': <String, Object>{'t': 's', 'v': 'emerald_gold'},
      },
    });

    await expectLater(
      BackupService.inspectBackup(raw),
      throwsA(isA<FormatException>()),
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('theme'), 'day');
  });

  test('authenticated AES-GCM export round-trips; wrong password is rejected',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'theme': 'emerald_gold',
      'firdaws_total_dhikr': 7,
      'lat': 10.25,
      'adhan_voice': 'madinah',
    });
    const password = 'a-long-test-password-2026';
    final raw = await BackupService.exportBackup(password: password);
    final envelope = jsonDecode(raw) as Map<String, dynamic>;

    expect(envelope['encrypted'], isTrue);
    expect(envelope['ciphertext'], isA<String>());
    expect(raw, isNot(contains('emerald_gold')));
    expect(raw, isNot(contains('adhan_voice')));
    await expectLater(
      BackupService.inspectBackup(raw, password: 'incorrect-test-password'),
      throwsA(isA<FormatException>()),
    );

    final preview = await BackupService.inspectBackup(raw, password: password);
    expect(preview.isEncrypted, isTrue);
    expect(preview.bundle.values['theme'], 'emerald_gold');
    expect(preview.bundle.values['firdaws_total_dhikr'], 7);
    expect(preview.bundle.values.containsKey('lat'), isFalse);
  });

  testWidgets('backup screen explains encryption and local-only scope',
      (tester) async {
    await tester.pumpWidget(const MaterialApp(home: BackupScreen()));
    await tester.pump();

    expect(find.text('تشفير النسخة بكلمة مرور'), findsOneWidget);
    expect(find.textContaining('لا يوجد رفع أو مزامنة سحابية'), findsOneWidget);
    expect(find.text('تحقق ومعاينة'), findsOneWidget);
    expect(find.text('تذكير اختياري داخل شاشة النسخ'), findsOneWidget);
    expect(find.textContaining('لا يرسل إشعارًا بعد إغلاق التطبيق'),
        findsOneWidget);
    final restoreField = tester.widget<TextField>(find.byType(TextField).first);
    expect(
        restoreField.decoration?.labelText, 'نص النسخة الاحتياطية للاستعادة');
  });
}
