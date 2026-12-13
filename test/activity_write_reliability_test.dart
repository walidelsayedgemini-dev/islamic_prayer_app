import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_prayer_app/services/activity_stats_store.dart';
import 'package:islamic_prayer_app/services/quran_bookmarks_store.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';

class _FailOncePreferencesStore extends InMemorySharedPreferencesStore {
  _FailOncePreferencesStore() : super.empty();

  var failNextWrite = true;

  @override
  Future<bool> setValue(String valueType, String key, Object value) async {
    if (failNextWrite) {
      failNextWrite = false;
      throw StateError('simulated preference write failure');
    }
    return super.setValue(valueType, key, value);
  }
}

QuranBookmark _bookmark(int ayah) => QuranBookmark(
      surahNumber: 1,
      ayahNumber: ayah,
      surahName: 'الفاتحة',
      savedAt: DateTime.utc(2026, 12, 13),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('serializes concurrent tasbih increments without losing updates',
      () async {
    final now = DateTime(2026, 12, 13);

    await Future.wait(List.generate(
      30,
      (_) => TasbihDailyStore.increment(now: now),
    ));

    final data = await TasbihDailyStore.load();
    expect(data[activityDayKey(now)], 30);
  });

  test('concurrent Quran page saves preserve every unique page', () async {
    final now = DateTime(2026, 12, 13);
    await Future.wait(List.generate(
      30,
      (index) => QuranWirdStore.markPage(index + 1, now: now),
    ));
    expect(await QuranWirdStore.loadToday(now: now),
        List.generate(30, (index) => index + 1).toSet());
  });

  test('failed Quran page write is reported and the next save succeeds',
      () async {
    final now = DateTime(2026, 12, 13);
    final store = _FailOncePreferencesStore();
    SharedPreferencesStorePlatform.instance = store;
    addTearDown(() => SharedPreferences.setMockInitialValues({}));
    await expectLater(QuranWirdStore.markPage(1, now: now), throwsStateError);
    final pages = await QuranWirdStore.markPage(2, now: now);
    expect(pages, contains(2));
    expect(await QuranWirdStore.loadToday(now: now), contains(2));
  });

  test('the latest concurrent bookmark snapshot wins', () async {
    final first = [_bookmark(1)];
    final latest = [_bookmark(2), _bookmark(3)];

    await Future.wait([
      QuranBookmarksStore.save(first),
      QuranBookmarksStore.save(latest),
    ]);

    expect(
        (await QuranBookmarksStore.load())
            .map((bookmark) => bookmark.ayahNumber),
        [2, 3]);
  });

  test('a failed write does not poison the following queue operation',
      () async {
    final store = _FailOncePreferencesStore();
    SharedPreferencesStorePlatform.instance = store;
    addTearDown(() => SharedPreferences.setMockInitialValues({}));

    await expectLater(
      QuranBookmarksStore.save([_bookmark(1)]),
      throwsStateError,
    );
    await QuranBookmarksStore.save([_bookmark(2)]);

    expect((await QuranBookmarksStore.load()).single.ayahNumber, 2);
  });
}
