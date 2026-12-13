import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:islamic_prayer_app/models/quran_model.dart';
import 'package:islamic_prayer_app/providers/audio_player_provider.dart';
import 'package:islamic_prayer_app/providers/firdaws_user_provider.dart';
import 'package:islamic_prayer_app/providers/settings_provider.dart';
import 'package:islamic_prayer_app/screens/saved_items_screen.dart';
import 'package:islamic_prayer_app/services/arena_library_store.dart';
import 'package:islamic_prayer_app/services/quran_bookmarks_store.dart';

class _RecordingObserver extends NavigatorObserver {
  int pushes = 0;

  @override
  void didPush(Route<dynamic> route, Route<dynamic>? previousRoute) {
    pushes++;
    super.didPush(route, previousRoute);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({
      'theme_favorites_v1': <String>['kaaba_black_gold'],
      ArenaLibraryStore.favoritesStorageKey: <String>['islamic_millionaire'],
    });
  });

  Future<void> pumpSaved(
    WidgetTester tester, {
    NavigatorObserver? observer,
  }) async {
    await tester.binding.setSurfaceSize(const Size(800, 1200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.runAsync(QuranRepository.loadCompleteQuran);
    await QuranBookmarksStore.save([
      QuranBookmark(
        surahNumber: 1,
        ayahNumber: 1,
        surahName: 'الفاتحة',
        savedAt: DateTime(2026, 1, 1),
      ),
    ]);
    await tester.pumpWidget(
      MultiProvider(
        providers: [
          ChangeNotifierProvider(create: (_) => SettingsProvider()),
          ChangeNotifierProvider(create: (_) => AudioPlayerProvider()),
          ChangeNotifierProvider(create: (_) => FirdawsUserProvider()),
        ],
        child: MaterialApp(
          home: const SavedItemsScreen(),
          navigatorObservers: [if (observer != null) observer],
        ),
      ),
    );
    for (var i = 0; i < 24; i++) {
      await tester.pump(const Duration(milliseconds: 250));
      if (find.textContaining('سورة الفاتحة').evaluate().isNotEmpty) return;
    }
    fail('Saved Items screen did not load seeded records');
  }

  testWidgets(
      'shows real saved sources and filters by category and Arabic text',
      (tester) async {
    await pumpSaved(tester);

    expect(find.textContaining('سورة الفاتحة'), findsOneWidget);
    expect(find.text('حديقة الليل الأسود والذهب'), findsOneWidget);
    expect(find.text('من سيربح المليون؟'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('saved-category-themes')));
    await tester.pump();
    expect(find.text('حديقة الليل الأسود والذهب'), findsOneWidget);
    expect(find.textContaining('سورة الفاتحة'), findsNothing);

    await tester.tap(find.byKey(const ValueKey('saved-items-search')));
    await tester.enterText(
      find.byKey(const ValueKey('saved-items-search')),
      'الفاتحة ١',
    );
    await tester.pump();
    expect(find.text('لا توجد محفوظات مطابقة'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('opens a Quran bookmark at its ayah without changing stores',
      (tester) async {
    final observer = _RecordingObserver();
    await pumpSaved(tester, observer: observer);

    final bookmark = find.byKey(
      const ValueKey('saved-record-quran-1:1'),
    );
    await tester.ensureVisible(bookmark);
    await tester.tap(bookmark);
    await tester.pump(const Duration(milliseconds: 900));
    expect(observer.pushes, greaterThanOrEqualTo(2));
    expect(
      (await SharedPreferences.getInstance())
          .getString(QuranBookmarksStore.prefsKey),
      isNotNull,
    );
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
