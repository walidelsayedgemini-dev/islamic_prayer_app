import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:islamic_prayer_app/models/backup_bundle.dart';
import 'package:islamic_prayer_app/services/arena_library_store.dart';
import 'package:islamic_prayer_app/services/backup_service.dart';
import 'package:islamic_prayer_app/services/home_shortcuts_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test('UX preferences round trip through allowlisted categorized backups',
      () async {
    final preferences = await SharedPreferences.getInstance();
    expect(await HomeShortcutsStore.save(['quran', 'arena']), isTrue);
    await preferences.setBool('quran_focus_reading_mode', true);
    await preferences.setStringList(ArenaLibraryStore.favoritesStorageKey,
        ['game_06', 'islamic_millionaire']);
    await preferences.setStringList(
        ArenaLibraryStore.recentStorageKey, ['islamic_millionaire']);
    await preferences.setString('private_profile', 'not part of the backup');

    final raw = await BackupService.exportBackup(preferences: preferences);
    final preview = await BackupService.inspectBackup(raw);
    expect(
        preview.bundle.values[HomeShortcutsStore.prefsKey], ['quran', 'arena']);
    expect(preview.bundle.values['quran_focus_reading_mode'], isTrue);
    expect(preview.bundle.values[ArenaLibraryStore.favoritesStorageKey],
        ['game_06', 'islamic_millionaire']);
    expect(preview.bundle.values[ArenaLibraryStore.recentStorageKey],
        ['islamic_millionaire']);
    expect(preview.bundle.values, isNot(contains('private_profile')));

    await preferences.remove(HomeShortcutsStore.prefsKey);
    await preferences.remove('quran_focus_reading_mode');
    await preferences.remove(ArenaLibraryStore.favoritesStorageKey);
    await preferences.remove(ArenaLibraryStore.recentStorageKey);
    final report =
        await BackupService.restorePreview(preview, preferences: preferences);
    expect(report.succeeded, isTrue);
    expect(report.restoredCount, 4);
    expect(await HomeShortcutsStore.load(), ['quran', 'arena']);
    expect(preferences.getBool('quran_focus_reading_mode'), isTrue);
    expect(preferences.getStringList(ArenaLibraryStore.recentStorageKey),
        ['islamic_millionaire']);
  });

  test(
      'preferences and game-library categories remain independently selectable',
      () {
    final values = <String, Object?>{
      HomeShortcutsStore.prefsKey: ['quran'],
      'quran_focus_reading_mode': false,
      ArenaLibraryStore.favoritesStorageKey: ['game_06'],
      ArenaLibraryStore.recentStorageKey: ['game_06'],
    };
    final preferences =
        BackupBundle.capture(values, categories: {BackupCategory.preferences});
    final games =
        BackupBundle.capture(values, categories: {BackupCategory.games});
    expect(
        preferences.values.keys,
        unorderedEquals(
            [HomeShortcutsStore.prefsKey, 'quran_focus_reading_mode']));
    expect(
        games.values.keys,
        unorderedEquals([
          ArenaLibraryStore.favoritesStorageKey,
          ArenaLibraryStore.recentStorageKey,
        ]));
  });

  test('new reader and theme preferences use strict backup types', () async {
    final preferences = BackupBundle.capture(
      <String, Object?>{
        'quran_font_size': 30.0,
        'quran_line_spacing': 2.1,
        'theme_favorites_v1': <String>['garden_morning'],
        'feature_help_seen_v1_quran_reader': true,
      },
      categories: {BackupCategory.preferences},
    );

    expect(
        preferences.values.keys,
        unorderedEquals(<String>[
          'quran_font_size',
          'quran_line_spacing',
          'theme_favorites_v1',
        ]));
    final raw = preferences.toPlainText();
    final preview = await BackupService.inspectBackup(raw);
    final sharedPreferences = await SharedPreferences.getInstance();
    final restore = await BackupService.restorePreview(
      preview,
      preferences: sharedPreferences,
    );
    expect(restore.succeeded, isTrue);
    expect(sharedPreferences.getDouble('quran_font_size'), 30.0);
    expect(sharedPreferences.getDouble('quran_line_spacing'), 2.1);
    expect(sharedPreferences.getStringList('theme_favorites_v1'),
        ['garden_morning']);
    expect(
        () => BackupBundle.capture(
              <String, Object?>{'quran_font_size': 30},
              categories: {BackupCategory.preferences},
            ),
        throwsFormatException);
  });
}
