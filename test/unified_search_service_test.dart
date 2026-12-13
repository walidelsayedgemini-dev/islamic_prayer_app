import 'package:flutter_test/flutter_test.dart';

import 'package:islamic_prayer_app/models/arena_games_catalog.dart';
import 'package:islamic_prayer_app/models/unified_search_result.dart';
import 'package:islamic_prayer_app/services/unified_search_service.dart';

void main() {
  group('UnifiedSearchService', () {
    test('normalizes Arabic letters, diacritics, and Arabic-Indic digits', () {
      expect(
        UnifiedSearchService.normalizeQuery('إِسْلَامٌ ١٢'),
        'اسلام 12',
      );
    });

    test('ranks normalized title matches and keeps order stable', () {
      final results = UnifiedSearchService.searchCatalogs('سيد الاستغفار');
      expect(results, isNotEmpty);
      expect(
        UnifiedSearchService.normalizeQuery(results.first.title),
        contains('سيد الاستغفار'),
      );
      expect(
        results.map((result) => result.stableKey).toList(),
        UnifiedSearchService.searchCatalogs('سيد الاستغفار')
            .map((result) => result.stableKey)
            .toList(),
      );
    });

    test('filters results by selected source and enforces per-source cap', () {
      final booksOnly = UnifiedSearchService.searchCatalogs(
        'النيات',
        sources: {UnifiedSearchSource.book},
      );
      expect(booksOnly, isNotEmpty);
      expect(booksOnly.every((hit) => hit.source == UnifiedSearchSource.book),
          isTrue);

      final limited = UnifiedSearchService.searchCatalogs(
        'الله',
        maxResults: 60,
        maxResultsPerSource: 2,
      );
      for (final source in UnifiedSearchSource.values) {
        expect(
          limited.where((hit) => hit.source == source).length,
          lessThanOrEqualTo(2),
        );
      }
    });

    test('includes the existing adhkar text without inventing a target ID', () {
      final results = UnifiedSearchService.searchCatalogs('سيد الاستغفار');
      final dhikr = results.firstWhere(
        (result) => result.source == UnifiedSearchSource.adhkar,
      );
      expect(dhikr.title, contains('سيد الاستغفار'));
      expect(dhikr.fullText, contains('اللَّهُمَّ أَنْتَ رَبِّي'));
      expect(dhikr.fullText, contains('وَأَبُوءُ لَكَ بِذَنْبِي'));
      expect(dhikr.location, contains('النصوص المختارة'));
      expect(dhikr.bookId, isNull);
      expect(dhikr.hadithId, isNull);
      expect(dhikr.storyId, isNull);
    });

    test('async search respects source filters', () async {
      final results = await UnifiedSearchService.search(
        'النيات',
        sources: {UnifiedSearchSource.book},
      );
      expect(results, isNotEmpty);
      expect(results.every((hit) => hit.source == UnifiedSearchSource.book),
          isTrue);
    });

    test('honors the overall result cap', () {
      final results = UnifiedSearchService.searchCatalogs(
        'الله',
        maxResults: 3,
        maxResultsPerSource: 40,
      );
      expect(results.length, lessThanOrEqualTo(3));
    });

    test('indexes font-size settings with direct section routing metadata', () {
      final results = UnifiedSearchService.searchCatalogs(
        'حجم الخط',
        sources: {UnifiedSearchSource.settings},
      );

      expect(results, isNotEmpty);
      expect(results.first.source, UnifiedSearchSource.settings);
      expect(results.first.settingsSectionId, 'comfort');
      expect(results.first.settingsQuery, 'حجم الخط');
      expect(results.first.location, contains('الإعدادات'));
    });

    test('routes the saved collection, diagnostics and data saver by name', () {
      final saved = UnifiedSearchService.searchCatalogs('محفوظاتي',
          sources: {UnifiedSearchSource.tool});
      final diagnostics = UnifiedSearchService.searchCatalogs('تشخيص التطبيق',
          sources: {UnifiedSearchSource.tool});
      final saver = UnifiedSearchService.searchCatalogs('توفير البيانات',
          sources: {UnifiedSearchSource.settings});

      expect(saved.first.toolId, 'saved_items');
      expect(diagnostics.first.toolId, 'diagnostics');
      expect(saver.first.settingsSectionId, 'data_and_status');
      expect(saver.first.settingsQuery, 'توفير البيانات');
    });

    test('indexes existing game titles with their unchanged catalog ids', () {
      final game = ArenaGamesCatalog.featuredGames.firstWhere(
        (destination) => destination.definition != null,
      );
      final results = UnifiedSearchService.searchCatalogs(
        game.title,
        sources: {UnifiedSearchSource.game},
      );

      expect(results, isNotEmpty);
      expect(results.first.source, UnifiedSearchSource.game);
      expect(results.first.gameId, game.id);
      expect(results.first.stableKey, 'game:${game.id}');
    });
  });
}
