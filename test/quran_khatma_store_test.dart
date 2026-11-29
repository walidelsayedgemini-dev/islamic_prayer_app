import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_prayer_app/models/quran_khatma_plan.dart';
import 'package:islamic_prayer_app/services/quran_khatma_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'quran_wird_goal_pages': 20,
      'quran_wird_today_v1': '{"d":"2026-11-29","p":[1,2,3]}',
      'quran_bookmarks_v1': '[{"s":1,"a":1,"n":"الفاتحة","t":0}]',
    });
  });

  group('QuranKhatmaStore', () {
    test('automatic page recording is opt-in and persists independently',
        () async {
      expect(await QuranKhatmaStore.autoRecordOnSaveEnabled(), isFalse);
      await QuranKhatmaStore.setAutoRecordOnSaveEnabled(true);
      expect(await QuranKhatmaStore.autoRecordOnSaveEnabled(), isTrue);
      await QuranKhatmaStore.setAutoRecordOnSaveEnabled(false);
      expect(await QuranKhatmaStore.autoRecordOnSaveEnabled(), isFalse);
      expect(await QuranKhatmaStore.load(), isNull);
    });

    test('starts from today with no inferred old wird or bookmark progress',
        () async {
      final plan = await QuranKhatmaStore.startNew(
        targetType: QuranKhatmaTargetType.dailyPages,
        targetValue: 5,
        now: DateTime(2026, 11, 29, 10),
      );
      expect(plan.startedAt, DateTime(2026, 11, 29, 10));
      expect(plan.completedPages, isEmpty);
      expect(plan.reminderEnabled, isFalse);
      expect((await QuranKhatmaStore.load())!.completedPages, isEmpty);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getInt('quran_wird_goal_pages'), 20);
      expect(prefs.getString('quran_wird_today_v1'),
          '{"d":"2026-11-29","p":[1,2,3]}');
      expect(prefs.getString('quran_bookmarks_v1'),
          '[{"s":1,"a":1,"n":"الفاتحة","t":0}]');
    });

    test('persists unique manual pages and ignores invalid pages', () async {
      await QuranKhatmaStore.startNew(
        targetType: QuranKhatmaTargetType.duration,
        targetValue: 30,
      );
      await QuranKhatmaStore.recordPage(7);
      await QuranKhatmaStore.recordPage(7);
      await QuranKhatmaStore.recordPage(605);
      await QuranKhatmaStore.recordPage(1);

      final plan = await QuranKhatmaStore.load();
      expect(plan!.completedPages, {1, 7});
      expect(plan.pagesRemaining, 602);
    });

    test('pause blocks recording and stopping preserves the local record',
        () async {
      final started = await QuranKhatmaStore.startNew(
        targetType: QuranKhatmaTargetType.duration,
        targetValue: 60,
      );
      final paused = started.copyWith(isPaused: true);
      await QuranKhatmaStore.save(paused);
      await QuranKhatmaStore.recordPage(12);
      expect((await QuranKhatmaStore.load())!.completedPages, isEmpty);

      await QuranKhatmaStore.save(paused.copyWith(isActive: false));
      expect((await QuranKhatmaStore.load())!.isActive, isFalse);
      expect(await QuranKhatmaStore.recordPage(13), isNotNull);
      expect((await QuranKhatmaStore.load())!.completedPages, isEmpty);
    });

    test('delete removes only the khatma plan key', () async {
      await QuranKhatmaStore.startNew(
        targetType: QuranKhatmaTargetType.dailyPages,
        targetValue: 2,
      );
      await QuranKhatmaStore.delete();
      final prefs = await SharedPreferences.getInstance();
      expect(await QuranKhatmaStore.load(), isNull);
      expect(prefs.getInt('quran_wird_goal_pages'), 20);
      expect(prefs.getString('quran_bookmarks_v1'), isNotNull);
    });
  });
}
