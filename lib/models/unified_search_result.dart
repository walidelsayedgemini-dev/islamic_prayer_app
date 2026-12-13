enum UnifiedSearchSource {
  quran,
  adhkar,
  hadith,
  story,
  book,
  settings,
  tool,
  game,
}

extension UnifiedSearchSourcePresentation on UnifiedSearchSource {
  String get label => switch (this) {
        UnifiedSearchSource.quran => 'القرآن الكريم',
        UnifiedSearchSource.adhkar => 'الأذكار',
        UnifiedSearchSource.hadith => 'الحديث الصحيح',
        UnifiedSearchSource.story => 'القصص الإسلامية',
        UnifiedSearchSource.book => 'الكتب الإسلامية',
        UnifiedSearchSource.settings => 'الإعدادات',
        UnifiedSearchSource.tool => 'أدوات الفردوس',
        UnifiedSearchSource.game => 'الألعاب',
      };

  String get iconName => switch (this) {
        UnifiedSearchSource.quran => 'menu_book',
        UnifiedSearchSource.adhkar => 'auto_awesome',
        UnifiedSearchSource.hadith => 'format_quote',
        UnifiedSearchSource.story => 'auto_stories',
        UnifiedSearchSource.book => 'library_books',
        UnifiedSearchSource.settings => 'tune',
        UnifiedSearchSource.tool => 'apps',
        UnifiedSearchSource.game => 'sports_esports',
      };
}

/// A match in one of the app's bundled Islamic content catalogs.
///
/// Optional references are populated only where the destination screen has a
/// corresponding, existing selection parameter. Adhkar and books deliberately
/// carry no invented target IDs.
class UnifiedSearchResult {
  final UnifiedSearchSource source;
  final String title;
  final String snippet;
  final String location;
  final String stableKey;
  final String? fullText;
  final int? surahNumber;
  final int? ayahNumber;
  final String? hadithId;
  final String? storyId;
  final String? bookId;
  final String? settingsSectionId;
  final String? settingsQuery;
  final String? toolId;
  final String? gameId;

  const UnifiedSearchResult({
    required this.source,
    required this.title,
    required this.snippet,
    required this.location,
    required this.stableKey,
    this.fullText,
    this.surahNumber,
    this.ayahNumber,
    this.hadithId,
    this.storyId,
    this.bookId,
    this.settingsSectionId,
    this.settingsQuery,
    this.toolId,
    this.gameId,
  });
}
