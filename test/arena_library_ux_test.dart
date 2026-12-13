import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:shared_preferences_platform_interface/shared_preferences_platform_interface.dart';
import 'package:shared_preferences_platform_interface/types.dart';
import 'package:islamic_prayer_app/models/arena_games_catalog.dart';
import 'package:islamic_prayer_app/screens/arena_hub_screen.dart';
import 'package:islamic_prayer_app/services/arena_library_store.dart';
import 'package:islamic_prayer_app/theme/islamic_theme.dart';

class _DelayedPreferencesStore extends InMemorySharedPreferencesStore {
  _DelayedPreferencesStore() : super.empty();
  final ready = Completer<void>();

  @override
  Future<Map<String, Object>> getAllWithParameters(
      GetAllParameters parameters) async {
    await ready.future;
    return super.getAllWithParameters(parameters);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final validIds = ArenaGamesCatalog.featuredGames
      .map((destination) => destination.id)
      .toList(growable: false);

  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('sanitizes invalid IDs and keeps recent entries unique and bounded',
      () async {
    expect(validIds.toSet(), hasLength(validIds.length));
    expect(validIds, contains('islamic_millionaire'));

    SharedPreferences.setMockInitialValues({
      ArenaLibraryStore.favoritesStorageKey: [validIds.first, 'removed-id'],
      ArenaLibraryStore.recentStorageKey: [
        'removed-id',
        validIds[1],
        validIds[1],
        validIds[2],
      ],
    });

    final store = ArenaLibraryStore();
    await store.init(validIds: validIds);

    expect(store.favoriteIds, {validIds.first});
    expect(store.recentIds, [validIds[1], validIds[2]]);

    for (var index = 0; index < validIds.length; index++) {
      await store.recordRecent(validIds[index]);
    }
    await store.recordRecent(validIds.first);

    expect(store.recentIds, hasLength(ArenaLibraryStore.maxRecentCount));
    expect(
        store.recentIds.toSet(), hasLength(ArenaLibraryStore.maxRecentCount));
    expect(store.recentIds.first, validIds.first);
    expect(store.recentIds, isNot(contains('removed-id')));
  });

  test('favorite toggles persist and reopen with the same bounded library',
      () async {
    final firstStore = ArenaLibraryStore();
    await firstStore.init(validIds: validIds);

    expect(await firstStore.toggleFavorite(validIds[2]), isTrue);
    expect(await firstStore.toggleFavorite('unsupported-id'), isFalse);
    await firstStore.recordRecent(validIds[2]);
    await firstStore.recordRecent(validIds[4]);

    final reopenedStore = ArenaLibraryStore();
    await reopenedStore.init(validIds: validIds);

    expect(reopenedStore.isFavorite(validIds[2]), isTrue);
    expect(reopenedStore.isFavorite('unsupported-id'), isFalse);
    expect(reopenedStore.recentIds, [validIds[4], validIds[2]]);

    expect(await reopenedStore.toggleFavorite(validIds[2]), isFalse);
    final finalStore = ArenaLibraryStore();
    await finalStore.init(validIds: validIds);
    expect(finalStore.isFavorite(validIds[2]), isFalse);
  });

  testWidgets(
      'first favorite tap waits for slow storage then survives reopening',
      (tester) async {
    final previousPlatform = SharedPreferencesStorePlatform.instance;
    final delayed = _DelayedPreferencesStore();
    SharedPreferencesStorePlatform.instance = delayed;
    addTearDown(
        () => SharedPreferencesStorePlatform.instance = previousPlatform);
    await tester.binding.setSurfaceSize(const Size(800, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    Widget app() => MaterialApp(
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: IslamicTheme.getTheme('emerald_gold', isNight: true),
          home: const ArenaHubScreen(),
        );
    await tester.pumpWidget(app());
    final favorite = find.byKey(ValueKey('arena-favorite-${validIds.first}'));
    await tester.scrollUntilVisible(favorite, 300,
        scrollable: find.byType(Scrollable).first);
    await Scrollable.ensureVisible(tester.element(favorite), alignment: .5);
    await tester.pump();
    expect(tester.widget<IconButton>(favorite).onPressed, isNotNull);
    await tester.tap(favorite);
    await tester.pump();
    delayed.ready.complete();
    for (var i = 0; i < 5; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final preferences = await SharedPreferences.getInstance();
    expect(preferences.getStringList(ArenaLibraryStore.favoritesStorageKey),
        contains(validIds.first));
    expect(tester.widget<IconButton>(favorite).tooltip, 'إزالة من المفضلة');
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(app());
    await tester.pump(const Duration(milliseconds: 300));
    await tester.scrollUntilVisible(favorite, 300,
        scrollable: find.byType(Scrollable).first);
    expect(tester.widget<IconButton>(favorite).tooltip, 'إزالة من المفضلة');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
