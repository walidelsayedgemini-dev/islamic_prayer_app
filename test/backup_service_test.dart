import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_prayer_app/models/backup_bundle.dart';
import 'package:islamic_prayer_app/screens/backup_screen.dart';
import 'package:islamic_prayer_app/services/backup_service.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class _FailOnceAfterWriteStore extends InMemorySharedPreferencesStore {
  _FailOnceAfterWriteStore()
      : super.withData(<String, Object>{
          'flutter.theme': 'day',
          'flutter.firdaws_total_dhikr': 3,
        });

  bool _failed = false;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (!_failed && key == 'flutter.theme' && value == 'emerald_gold') {
      _failed = true;
      await super.setValue(valueType, key, value);
      return false;
    }
    return super.setValue(valueType, key, value);
  }
}

class _FailJournalWriteStore extends InMemorySharedPreferencesStore {
  _FailJournalWriteStore()
      : super.withData(<String, Object>{
          'flutter.theme': 'day',
          'flutter.firdaws_total_dhikr': 3,
        });

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (key == 'flutter.${BackupService.recoveryJournalKey}') return false;
    return super.setValue(valueType, key, value);
  }
}

class _FailOnceJournalCleanupStore extends InMemorySharedPreferencesStore {
  _FailOnceJournalCleanupStore()
      : super.withData(<String, Object>{
          'flutter.theme': 'day',
          'flutter.firdaws_total_dhikr': 3,
        });

  bool _failedCleanup = false;

  @override
  Future<bool> remove(String key) async {
    if (!_failedCleanup &&
        key == 'flutter.${BackupService.recoveryJournalKey}') {
      _failedCleanup = true;
      return false;
    }
    return super.remove(key);
  }
}

String _prayerLogsWithPrivateNotes() => jsonEncode(<String, Object?>{
      '2026-11-30': <String, Object?>{
        'dateKey': '2026-11-30',
        'prayers': <String, String>{'fajr': 'onTime'},
        'dailyNote': 'private prayer note',
        'nested': <String, Object?>{
          'dailyNote': 'nested private note',
          'kept': 'record data',
        },
      },
    });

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
      'firdaws_family_challenge_v1': jsonEncode(<String, Object?>{
        'members': <Object?>[
          <String, String>{
            'name': 'private-family-name',
            'customPhotoBase64': 'private-family-photo-bytes',
          },
        ],
      }),
      'account_secret': 'private-secret-value',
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
    expect(data.keys, isNot(contains('firdaws_family_challenge_v1')));
    expect(data.keys, isNot(contains('account_secret')));
    expect(raw, isNot(contains('24.7')));
    expect(raw, isNot(contains('private-family-name')));
    expect(raw, isNot(contains('private-family-photo-bytes')));
    expect(raw, isNot(contains('private-secret-value')));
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

  test(
      'encrypted export rejects wrong passwords and altered or truncated data before writes',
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
    expect(raw, isNot(contains(password)));
    expect(
      envelope.keys.toSet(),
      <String>{
        'app',
        'version',
        'exportedAt',
        'encrypted',
        'encryption',
        'ciphertext',
        'tag',
      },
    );
    expect(
      (envelope['encryption'] as Map).keys.toSet(),
      <String>{'algorithm', 'kdf', 'iterations', 'salt', 'nonce'},
    );
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('theme', 'day');
    await prefs.setInt('firdaws_total_dhikr', 99);
    expect(
      prefs.getKeys(),
      <String>{'theme', 'firdaws_total_dhikr', 'lat', 'adhan_voice'},
    );

    Future<void> expectRejectedWithoutWrites(String candidate,
        {String? candidatePassword}) async {
      await expectLater(
        BackupService.inspectBackup(candidate, password: candidatePassword),
        throwsA(isA<FormatException>()),
      );
      expect(prefs.getString('theme'), 'day');
      expect(prefs.getInt('firdaws_total_dhikr'), 99);
    }

    await expectLater(
      BackupService.inspectBackup(raw, password: 'incorrect-test-password'),
      throwsA(isA<FormatException>()),
    );
    expect(prefs.getString('theme'), 'day');
    expect(prefs.getInt('firdaws_total_dhikr'), 99);

    final ciphertext = base64Decode(envelope['ciphertext'] as String);
    ciphertext[ciphertext.length ~/ 2] ^= 1;
    final alteredEnvelope = Map<String, dynamic>.from(envelope)
      ..['ciphertext'] = base64Encode(ciphertext);
    await expectRejectedWithoutWrites(jsonEncode(alteredEnvelope),
        candidatePassword: password);

    final originalCiphertext = base64Decode(envelope['ciphertext'] as String);
    final truncatedEnvelope = Map<String, dynamic>.from(envelope)
      ..['ciphertext'] = base64Encode(
        originalCiphertext.sublist(0, originalCiphertext.length - 1),
      );
    await expectRejectedWithoutWrites(jsonEncode(truncatedEnvelope),
        candidatePassword: password);
    await expectRejectedWithoutWrites(raw.substring(0, raw.length - 12),
        candidatePassword: password);

    final preview = await BackupService.inspectBackup(raw, password: password);
    expect(preview.isEncrypted, isTrue);
    expect(preview.bundle.values['theme'], 'emerald_gold');
    expect(preview.bundle.values['firdaws_total_dhikr'], 7);
    expect(preview.bundle.values.containsKey('lat'), isFalse);
    expect(prefs.getString('theme'), 'day');
    expect(prefs.getInt('firdaws_total_dhikr'), 99);
  });

  test('failed restore rolls partially applied values back to the old state',
      () async {
    final store = _FailOnceAfterWriteStore();
    SharedPreferencesStorePlatform.instance = store;
    final prefs = await SharedPreferences.getInstance();
    final bundle = BackupBundle.capture(
      <String, Object?>{
        'theme': 'emerald_gold',
        'firdaws_total_dhikr': 81,
      },
      exportedAt: DateTime.utc(2026, 1, 2),
    );
    final preview = await BackupService.inspectBackup(bundle.toPlainText());

    final report = await BackupService.restorePreview(
      preview,
      preferences: prefs,
    );

    expect(report.succeeded, isFalse);
    expect(report.rolledBack, isTrue);
    expect(report.attemptedCount, 2);
    expect(prefs.getString('theme'), 'day');
    expect(prefs.getInt('firdaws_total_dhikr'), 3);
  });

  test('startup recovery replays a leftover journal after a partial restore',
      () async {
    final journal = jsonEncode(<String, Object?>{
      'app': 'firdaws',
      'version': 1,
      'entries': <String, Object?>{
        'theme': <String, Object?>{'present': true, 'value': 'day'},
        'firdaws_total_dhikr': <String, Object?>{
          'present': true,
          'value': 3,
        },
        'firdaws_salawat_count': <String, Object?>{'present': false},
      },
    });
    SharedPreferences.setMockInitialValues(<String, Object>{
      'theme': 'emerald_gold',
      'firdaws_total_dhikr': 81,
      'firdaws_salawat_count': 5,
      BackupService.recoveryJournalKey: journal,
    });
    final prefs = await SharedPreferences.getInstance();

    final recovery = await BackupService.recoverInterruptedRestore(
      preferences: prefs,
    );

    expect(recovery.succeeded, isTrue);
    expect(recovery.didRecover, isTrue);
    expect(prefs.getString('theme'), 'day');
    expect(prefs.getInt('firdaws_total_dhikr'), 3);
    expect(prefs.get('firdaws_salawat_count'), isNull);
    expect(prefs.get(BackupService.recoveryJournalKey), isNull);
  });

  test('restore aborts without mutating preferences when journal write fails',
      () async {
    final store = _FailJournalWriteStore();
    SharedPreferencesStorePlatform.instance = store;
    final prefs = await SharedPreferences.getInstance();
    final bundle = BackupBundle.capture(
      <String, Object?>{
        'theme': 'emerald_gold',
        'firdaws_total_dhikr': 81,
      },
      exportedAt: DateTime.utc(2026, 1, 2),
    );
    final preview = await BackupService.inspectBackup(bundle.toPlainText());

    final report = await BackupService.restorePreview(
      preview,
      preferences: prefs,
    );

    await prefs.reload();
    expect(report.succeeded, isFalse);
    expect(report.attemptedCount, 0);
    expect(prefs.getString('theme'), 'day');
    expect(prefs.getInt('firdaws_total_dhikr'), 3);
    expect(prefs.get(BackupService.recoveryJournalKey), isNull);
  });

  test('cleanup failure rolls back now and leaves journal for startup retry',
      () async {
    final store = _FailOnceJournalCleanupStore();
    SharedPreferencesStorePlatform.instance = store;
    final prefs = await SharedPreferences.getInstance();
    final bundle = BackupBundle.capture(
      <String, Object?>{
        'theme': 'emerald_gold',
        'firdaws_total_dhikr': 81,
      },
      exportedAt: DateTime.utc(2026, 1, 2),
    );
    final preview = await BackupService.inspectBackup(bundle.toPlainText());

    final report = await BackupService.restorePreview(
      preview,
      preferences: prefs,
    );

    expect(report.succeeded, isFalse);
    expect(report.failure, contains('تعذر حذف سجل التعافي'));
    expect(prefs.getString('theme'), 'day');
    expect(prefs.getInt('firdaws_total_dhikr'), 3);
    expect(prefs.getString(BackupService.recoveryJournalKey), isNotNull);

    final recovery = await BackupService.recoverInterruptedRestore(
      preferences: prefs,
    );
    expect(recovery.succeeded, isTrue);
    expect(recovery.didRecover, isTrue);
    expect(prefs.get(BackupService.recoveryJournalKey), isNull);
    expect(prefs.getString('theme'), 'day');
    expect(prefs.getInt('firdaws_total_dhikr'), 3);
  });

  test('plaintext export removes nested private notes but keeps prayer records',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'firdaws_prayer_logs': _prayerLogsWithPrivateNotes(),
    });
    final prefs = await SharedPreferences.getInstance();
    final raw = await BackupService.exportBackup(preferences: prefs);
    expect(raw, isNot(contains('private prayer note')));
    expect(raw, isNot(contains('nested private note')));

    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    final data = decoded['data'] as Map<String, dynamic>;
    final logs = jsonDecode(
      (data['firdaws_prayer_logs'] as Map<String, dynamic>)['v'] as String,
    ) as Map<String, dynamic>;
    final record = logs['2026-11-30'] as Map<String, dynamic>;
    expect(record['dateKey'], '2026-11-30');
    expect(record['prayers'], <String, String>{'fajr': 'onTime'});
    expect(record.containsKey('dailyNote'), isFalse);
    expect(record['nested'], <String, String>{'kept': 'record data'});
  });

  test('encrypted export redacts daily notes after authenticated decoding',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'firdaws_prayer_logs': _prayerLogsWithPrivateNotes(),
    });
    const password = 'private-note-redaction-password';
    final raw = await BackupService.exportBackup(password: password);
    expect(raw, isNot(contains('private prayer note')));
    final preview = await BackupService.inspectBackup(raw, password: password);
    final logs = jsonDecode(
      preview.bundle.values['firdaws_prayer_logs']! as String,
    ) as Map<String, dynamic>;
    final record = logs['2026-11-30'] as Map<String, dynamic>;
    expect(record['prayers'], containsPair('fajr', 'onTime'));
    expect(record.containsKey('dailyNote'), isFalse);
    expect((record['nested'] as Map).containsKey('dailyNote'), isFalse);
  });

  test('legacy v1 import strips dailyNote before preview and restore',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    final oldBackup = jsonEncode(<String, Object?>{
      'app': 'firdaws',
      'version': 1,
      'exportedAt': '2025-04-03T00:00:00.000Z',
      'data': <String, Object?>{
        'firdaws_prayer_logs': <String, Object>{
          't': 's',
          'v': _prayerLogsWithPrivateNotes(),
        },
      },
    });

    final preview = await BackupService.inspectBackup(oldBackup);
    final cleanLogs = preview.bundle.values['firdaws_prayer_logs']! as String;
    expect(cleanLogs, isNot(contains('private prayer note')));
    expect(cleanLogs, isNot(contains('nested private note')));
    final report = await BackupService.restorePreview(preview);
    final prefs = await SharedPreferences.getInstance();
    expect(report.succeeded, isTrue);
    final restored = prefs.getString('firdaws_prayer_logs')!;
    expect(restored, isNot(contains('private prayer note')));
    final logs = jsonDecode(restored) as Map<String, dynamic>;
    expect(
      (logs['2026-11-30'] as Map<String, dynamic>)['prayers'],
      containsPair('fajr', 'onTime'),
    );
  });

  test('each category can be exported independently; defaults include all',
      () async {
    SharedPreferences.setMockInitialValues(<String, Object>{
      'firdaws_total_dhikr': 15,
      'firdaws_game_journey_v1': '{"version":1}',
      'quran_bookmarks_v1': '{"saved":true}',
      'theme': 'emerald_gold',
    });
    final prefs = await SharedPreferences.getInstance();
    const categoryExamples = <BackupCategory, String>{
      BackupCategory.prayerWorship: 'firdaws_total_dhikr',
      BackupCategory.games: 'firdaws_game_journey_v1',
      BackupCategory.learning: 'quran_bookmarks_v1',
      BackupCategory.preferences: 'theme',
    };

    for (final entry in categoryExamples.entries) {
      final raw = await BackupService.exportBackup(
        preferences: prefs,
        categories: {entry.key},
      );
      final data = (jsonDecode(raw) as Map<String, dynamic>)['data']
          as Map<String, dynamic>;
      expect(data.keys, {entry.value});
      expect(BackupBundle.categoryForKey(entry.value), entry.key);
    }

    final defaultRaw = await BackupService.exportBackup(preferences: prefs);
    final defaultData = (jsonDecode(defaultRaw) as Map<String, dynamic>)['data']
        as Map<String, dynamic>;
    expect(defaultData.keys, containsAll(categoryExamples.values));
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
