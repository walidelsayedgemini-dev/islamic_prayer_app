import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_prayer_app/services/activity_stats_store.dart';
import 'package:islamic_prayer_app/services/backup_service.dart';
import 'package:islamic_prayer_app/services/quran_bookmarks_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  activityTests();

  test('toggle adds a bookmark then removes it', () {
    final b = QuranBookmark(
        surahNumber: 2,
        ayahNumber: 255,
        surahName: 'البقرة',
        savedAt: DateTime(2026));
    final added = QuranBookmarksStore.toggle([], b);
    expect(added.length, 1);
    expect(QuranBookmarksStore.toggle(added, b), isEmpty);
  });

  test('bookmarks persist through save and load', () async {
    SharedPreferences.setMockInitialValues({});
    final b = QuranBookmark(
        surahNumber: 18,
        ayahNumber: 10,
        surahName: 'الكهف',
        savedAt: DateTime(2026));
    await QuranBookmarksStore.save([b]);
    final loaded = await QuranBookmarksStore.load();
    expect(loaded.single.id, '18:10');
    expect(loaded.single.surahName, 'الكهف');
  });

  test('backup export then confirmed restore preserves allowed value types', () async {
    SharedPreferences.setMockInitialValues({
      'comfort_v1_high_contrast': true,
      'firdaws_total_dhikr': 7,
      'comfort_v1_text_scale': 1.5,
      'theme': 'emerald_gold',
      'firdaws_unlocked_titles': <String>['x', 'y'],
      'private_or_unknown_key': 'not exported',
    });
    final json = await BackupService.exportBackup(
      now: DateTime.utc(2026, 11, 25),
    );
    SharedPreferences.setMockInitialValues({});
    final preview = await BackupService.inspectBackup(json);
    final report = await BackupService.restorePreview(preview);
    final prefs = await SharedPreferences.getInstance();

    expect(report.succeeded, isTrue);
    expect(report.restoredCount, 5);
    expect(prefs.getBool('comfort_v1_high_contrast'), true);
    expect(prefs.getInt('firdaws_total_dhikr'), 7);
    expect(prefs.getDouble('comfort_v1_text_scale'), 1.5);
    expect(prefs.getString('theme'), 'emerald_gold');
    expect(prefs.getStringList('firdaws_unlocked_titles'), ['x', 'y']);
    expect(prefs.getString('private_or_unknown_key'), isNull);
  });

  test('inspecting invalid text throws FormatException', () async {
    await expectLater(
      BackupService.inspectBackup('{"hello":1}'),
      throwsA(isA<FormatException>()),
    );
  });
}

void activityTests() {
  test('tasbih daily store counts per day and sums ranges', () async {
    SharedPreferences.setMockInitialValues({});
    final now = DateTime(2026, 11, 25);
    await TasbihDailyStore.increment(now: now);
    await TasbihDailyStore.increment(now: now);
    await TasbihDailyStore.increment(now: DateTime(2026, 11, 22));
    final data = await TasbihDailyStore.load();
    expect(TasbihDailyStore.sumLastDays(data, 1, now: now), 2);
    expect(TasbihDailyStore.sumLastDays(data, 7, now: now), 3);
  });

  test('wird store tracks distinct pages per day and resets next day',
      () async {
    SharedPreferences.setMockInitialValues({});
    final day = DateTime(2026, 11, 25);
    await QuranWirdStore.markPage(5, now: day);
    final pages = await QuranWirdStore.markPage(5, now: day);
    expect(pages.length, 1);
    await QuranWirdStore.markPage(6, now: day);
    expect((await QuranWirdStore.loadToday(now: day)).length, 2);
    expect(await QuranWirdStore.loadToday(now: DateTime(2026, 11, 26)), isEmpty);
    expect(QuranWirdStore.daysToFinish(2), 302);
  });

  test('backup reminder is due after a week', () {
    final now = DateTime(2026, 11, 25);
    expect(BackupService.isDue(null, now: now), true);
    expect(BackupService.isDue(DateTime(2026, 11, 20), now: now), false);
    expect(BackupService.isDue(DateTime(2026, 11, 10), now: now), true);
  });
}
