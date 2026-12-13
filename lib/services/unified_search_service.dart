import 'dart:collection';

import '../models/arena_games_catalog.dart';
import '../models/islamic_books_catalog.dart';
import '../models/islamic_stories_data.dart';
import '../models/quran_model.dart';
import '../models/sahih_hadith_data.dart';
import '../models/unified_search_result.dart';

/// Searches only content already bundled with the application. No network calls
/// are made by this service.
class UnifiedSearchService {
  UnifiedSearchService._();

  static const int defaultMaxResults = 60;
  static const int defaultMaxResultsPerSource = 12;
  static const int minQueryLength = 2;
  static const int _maxSnippetLength = 220;
  static const int _normalizationCacheCapacity = 1200;
  static const int _maxCachedTextLength = 8192;
  static final LinkedHashMap<String, String> _normalizationCache =
      LinkedHashMap<String, String>();

  /// Shares the Quran reader's Arabic normalization and treats Arabic-Indic and
  /// Persian digits like their Western equivalents for source references.
  static String normalizeQuery(String input) {
    final cached = _normalizationCache.remove(input);
    if (cached != null) {
      _normalizationCache[input] = cached;
      return cached;
    }
    final normalized = normalizeArabicForSearch(input)
        .replaceAllMapped(RegExp(r'[٠-٩۰-۹]'), (match) {
          final code = match.group(0)!.codeUnitAt(0);
          final western = code >= 0x06F0 ? code - 0x06F0 : code - 0x0660;
          return String.fromCharCode(0x30 + western);
        })
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    if (input.length > _maxCachedTextLength) return normalized;
    if (_normalizationCache.length >= _normalizationCacheCapacity) {
      _normalizationCache.remove(_normalizationCache.keys.first);
    }
    _normalizationCache[input] = normalized;
    return normalized;
  }

  /// Queries the Quran asset first, followed by local catalogs in a fixed order:
  /// adhkar, hadith, stories, and books. Catalog order is preserved within each
  /// source; there is no relevance sort that could make results jump around.
  static Future<List<UnifiedSearchResult>> search(
    String query, {
    int maxResults = defaultMaxResults,
    int maxResultsPerSource = defaultMaxResultsPerSource,
    Set<UnifiedSearchSource>? sources,
  }) async {
    final normalized = normalizeQuery(query);
    if (normalized.runes.length < minQueryLength) return const [];

    final boundedPerSource = maxResultsPerSource.clamp(1, 40);
    final boundedTotal = maxResults.clamp(1, 120);
    final selectedSources = sources ?? UnifiedSearchSource.values.toSet();
    final results = <UnifiedSearchResult>[];

    if (selectedSources.contains(UnifiedSearchSource.quran)) {
      final surahs = await QuranRepository.loadCompleteQuran();
      final quranHits = QuranRepository.searchInsideAyahs(
        surahs,
        normalized,
        limit: 40,
      );
      for (final hit in quranHits) {
        results.add(UnifiedSearchResult(
          source: UnifiedSearchSource.quran,
          title: 'سورة ${hit.surah.cleanName} • الآية ${hit.ayah.number}',
          snippet: _snippet(hit.ayah.text),
          location:
              'سورة ${hit.surah.cleanName} • الآية ${hit.ayah.number} • الجزء ${hit.ayah.juz} • الصفحة ${hit.ayah.page}',
          stableKey: 'quran:${hit.surah.number}:${hit.ayah.number}',
          fullText: hit.ayah.text,
          surahNumber: hit.surah.number,
          ayahNumber: hit.ayah.number,
        ));
      }
    }

    results.addAll(searchCatalogs(
      normalized,
      maxResults: 120,
      maxResultsPerSource: 40,
      sources: selectedSources,
    ));
    return List.unmodifiable(
      _rankAndLimit(results, normalized, boundedTotal, boundedPerSource),
    );
  }

  /// Searches the non-Quran catalogs synchronously. Kept public so tests can
  /// verify normalization and ordering without loading Flutter's asset bundle.
  static List<UnifiedSearchResult> searchCatalogs(
    String query, {
    int maxResults = defaultMaxResults,
    int maxResultsPerSource = defaultMaxResultsPerSource,
    Set<UnifiedSearchSource>? sources,
  }) {
    final normalized = normalizeQuery(query);
    if (normalized.runes.length < minQueryLength) return const [];

    final perSource = maxResultsPerSource.clamp(1, 40);
    const candidateLimitPerSource = 40;
    final total = maxResults.clamp(1, 120);
    final results = <UnifiedSearchResult>[];

    // This mirrors only the six exact entries already rendered by
    // _selectedAdhkar in quran_azkar_sheet.dart. That private list remains the
    // content source; no reader/catalog file is modified.
    for (final dhikr in _existingAdhkar) {
      if (_matches(normalized, [dhikr.title, dhikr.text, dhikr.reference])) {
        results.add(UnifiedSearchResult(
          source: UnifiedSearchSource.adhkar,
          title: dhikr.title,
          snippet: _snippet(_firstMatchingText(
            normalized,
            [dhikr.title, dhikr.text, dhikr.reference],
          )),
          location: 'النصوص المختارة • ${dhikr.title}',
          stableKey: 'adhkar:${dhikr.title}',
          fullText: dhikr.text,
        ));
        if (_countSource(results, UnifiedSearchSource.adhkar) >=
            candidateLimitPerSource) {
          break;
        }
      }
    }

    for (final hadith in SahihHadithCatalog.allHadiths) {
      final searchable = [
        hadith.title,
        hadith.arabicText,
        hadith.sourceReference,
        hadith.narrator,
        hadith.sharhAndTafsir,
        hadith.practicalBenefit,
      ];
      if (!_matches(normalized, searchable)) continue;
      final chapterTitle = _hadithChapterTitle(hadith.chapterId);
      results.add(UnifiedSearchResult(
        source: UnifiedSearchSource.hadith,
        title: hadith.title,
        snippet: _snippet(_firstMatchingText(normalized, searchable)),
        location: '$chapterTitle • ${hadith.sourceReference}',
        stableKey: 'hadith:${hadith.id}',
        fullText: hadith.arabicText,
        hadithId: hadith.id,
      ));
      if (_countSource(results, UnifiedSearchSource.hadith) >=
          candidateLimitPerSource) {
        break;
      }
    }

    for (final story in IslamicStoriesCatalog.allStories) {
      final searchable = <String>[
        story.title,
        story.subtitle,
        story.primarySource,
        ...story.chapters.expand((chapter) => [chapter.heading, chapter.body]),
        ...story.lessons,
      ];
      if (!_matches(normalized, searchable)) continue;
      final matchingChapter = story.chapters.cast<StoryChapter?>().firstWhere(
            (chapter) =>
                chapter != null &&
                _matches(normalized, [chapter.heading, chapter.body]),
            orElse: () => null,
          );
      final matchedText = _firstMatchingText(normalized, searchable);
      final location = matchingChapter == null
          ? '${story.category.shortLabel} • مصدر القصة: ${story.primarySource}'
          : '${story.category.shortLabel} • ${matchingChapter.heading}';
      results.add(UnifiedSearchResult(
        source: UnifiedSearchSource.story,
        title: story.title,
        snippet: _snippet(matchedText),
        location: location,
        stableKey: 'story:${story.id}',
        fullText: matchedText,
        storyId: story.id,
      ));
      if (_countSource(results, UnifiedSearchSource.story) >=
          candidateLimitPerSource) {
        break;
      }
    }

    for (final book in IslamicBooksCatalog.allBooks) {
      final chapter = book.chapters.cast<IslamicBookChapter?>().firstWhere(
            (candidate) =>
                candidate != null &&
                _matches(normalized, [
                  candidate.title,
                  candidate.contentArabic,
                  candidate.explanation,
                  candidate.narrator,
                ]),
            orElse: () => null,
          );
      final bookFields = [
        book.title,
        book.author,
        book.accreditation,
        book.summary,
      ];
      if (chapter == null && !_matches(normalized, bookFields)) continue;
      final matchedText = chapter == null
          ? _firstMatchingText(normalized, bookFields)
          : _firstMatchingText(normalized, [
              chapter.title,
              chapter.contentArabic,
              chapter.explanation,
              chapter.narrator,
            ]);
      final location = chapter == null
          ? 'عنوان الكتاب أو نبذته • ${book.category.label}'
          : 'الفصل ${chapter.number}: ${chapter.title} • ${book.category.label}';
      results.add(UnifiedSearchResult(
        source: UnifiedSearchSource.book,
        title: book.title,
        snippet: _snippet(matchedText),
        location: location,
        stableKey: 'book:${book.id}',
        fullText: matchedText,
        bookId: book.id,
      ));
      if (_countSource(results, UnifiedSearchSource.book) >=
          candidateLimitPerSource) {
        break;
      }
    }

    if (sources == null || sources.contains(UnifiedSearchSource.settings)) {
      for (final entry in _settingsSearchIndex) {
        if (!_matches(
            normalized, [entry.title, entry.snippet, ...entry.terms])) {
          continue;
        }
        results.add(UnifiedSearchResult(
          source: UnifiedSearchSource.settings,
          title: entry.title,
          snippet: entry.snippet,
          location: 'الإعدادات • ${entry.sectionTitle}',
          stableKey: 'settings:${entry.id}',
          settingsSectionId: entry.id,
          settingsQuery: entry.query,
        ));
      }
    }

    if (sources == null || sources.contains(UnifiedSearchSource.tool)) {
      for (final entry in _toolSearchIndex) {
        if (!_matches(
            normalized, [entry.title, entry.snippet, ...entry.terms])) {
          continue;
        }
        results.add(UnifiedSearchResult(
          source: UnifiedSearchSource.tool,
          title: entry.title,
          snippet: entry.snippet,
          location: 'أدوات الفردوس • ${entry.group}',
          stableKey: 'tool:${entry.id}',
          toolId: entry.id,
        ));
      }
    }

    if (sources == null || sources.contains(UnifiedSearchSource.game)) {
      for (final game in ArenaGamesCatalog.allGames) {
        if (!_matches(normalized, [
          game.title,
          game.category,
          game.story,
          game.howToPlay,
          '${game.number}',
        ])) {
          continue;
        }
        results.add(UnifiedSearchResult(
          source: UnifiedSearchSource.game,
          title: game.title,
          snippet: game.story,
          location: 'الألعاب • ${game.category} • اللعبة ${game.number}',
          stableKey: 'game:${game.id}',
          gameId: game.id,
        ));
      }
      const millionaire = ArenaFeaturedGame.islamicMillionaire;
      if (_matches(normalized, [
        millionaire.title,
        millionaire.category,
        millionaire.story,
      ])) {
        results.add(UnifiedSearchResult(
          source: UnifiedSearchSource.game,
          title: millionaire.title,
          snippet: millionaire.story,
          location: 'الألعاب • ${millionaire.category}',
          stableKey: 'game:${millionaire.id}',
          gameId: millionaire.id,
        ));
      }
    }

    final filtered = sources == null
        ? results
        : results.where((result) => sources.contains(result.source)).toList();
    return List.unmodifiable(
        _rankAndLimit(filtered, normalized, total, perSource));
  }

  static List<UnifiedSearchResult> _rankAndLimit(
    List<UnifiedSearchResult> results,
    String query,
    int totalLimit,
    int perSourceLimit,
  ) {
    final ranked =
        List<({int index, int score, UnifiedSearchResult result})>.generate(
      results.length,
      (index) => (
        index: index,
        score: _relevanceScore(results[index], query),
        result: results[index],
      ),
      growable: false,
    )..sort((a, b) {
            final byScore = b.score.compareTo(a.score);
            if (byScore != 0) return byScore;
            final bySource =
                a.result.source.index.compareTo(b.result.source.index);
            return bySource != 0 ? bySource : a.index.compareTo(b.index);
          });

    final counts = <UnifiedSearchSource, int>{};
    final limited = <UnifiedSearchResult>[];
    for (final hit in ranked) {
      final count = counts[hit.result.source] ?? 0;
      if (count >= perSourceLimit) continue;
      counts[hit.result.source] = count + 1;
      limited.add(hit.result);
      if (limited.length >= totalLimit) break;
    }
    return limited;
  }

  static int _relevanceScore(UnifiedSearchResult result, String query) {
    final title = normalizeQuery(result.title);
    final location = normalizeQuery(result.location);
    final snippet = normalizeQuery(result.snippet);
    final fullText = normalizeQuery(result.fullText ?? '');
    if (title == query) return 1000;
    if (title.startsWith(query)) return 900;
    if (title.contains(query)) return 800;
    if (location.startsWith(query) || location.contains(query)) return 700;
    if (snippet.startsWith(query) || snippet.contains(query)) return 600;
    if (fullText.contains(query)) return 500;
    final tokens = query.split(' ').where((token) => token.length > 1);
    if (tokens.isNotEmpty &&
        tokens.every((token) =>
            title.contains(token) ||
            location.contains(token) ||
            snippet.contains(token) ||
            fullText.contains(token))) {
      return 300;
    }
    return 0;
  }

  static int _countSource(
    List<UnifiedSearchResult> results,
    UnifiedSearchSource source,
  ) =>
      results.where((result) => result.source == source).length;

  static String _hadithChapterTitle(String id) {
    for (final chapter in SahihHadithCatalog.chapters) {
      if (chapter.id == id) return chapter.title;
    }
    return 'أحاديث صحيحة';
  }

  static bool _matches(String query, Iterable<String> fields) =>
      fields.any((field) => normalizeQuery(field).contains(query));

  static String _firstMatchingText(String query, List<String> fields) {
    for (final field in fields) {
      if (normalizeQuery(field).contains(query)) return field;
    }
    return fields.isEmpty ? '' : fields.first;
  }

  static String _snippet(String text) {
    final clean = text.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.length <= _maxSnippetLength) return clean;
    return '${clean.substring(0, _maxSnippetLength).trimRight()}…';
  }
}

class _SettingsSearchEntry {
  final String id;
  final String title;
  final String sectionTitle;
  final String snippet;
  final String query;
  final List<String> terms;

  const _SettingsSearchEntry({
    required this.id,
    required this.title,
    required this.sectionTitle,
    required this.snippet,
    required this.query,
    required this.terms,
  });
}

class _ToolSearchEntry {
  final String id;
  final String title;
  final String group;
  final String snippet;
  final List<String> terms;

  const _ToolSearchEntry({
    required this.id,
    required this.title,
    required this.group,
    required this.snippet,
    required this.terms,
  });
}

const List<_SettingsSearchEntry> _settingsSearchIndex = [
  _SettingsSearchEntry(
    id: 'appearance',
    title: 'خط واجهة التطبيق',
    sectionTitle: 'المظهر والثيمات',
    snippet: 'اختيار الخط والطابع وإضاءة الواجهة.',
    query: 'خط واجهة التطبيق',
    terms: ['المظهر', 'الثيمات', 'الخط', 'إضاءة الواجهة'],
  ),
  _SettingsSearchEntry(
    id: 'comfort',
    title: 'حجم الخط وتكبير النص',
    sectionTitle: 'الراحة والقراءة',
    snippet: 'تكبير النص الإضافي وتفضيلات سهولة القراءة.',
    query: 'حجم الخط',
    terms: ['حجم الخط', 'تكبير النص', 'القراءة', 'راحة', 'تسهيل'],
  ),
  _SettingsSearchEntry(
    id: 'notifications',
    title: 'الأذان والتنبيهات',
    sectionTitle: 'الأذان والتنبيهات',
    snippet: 'الصوت والإشعارات والمنبهات والتذكيرات.',
    query: 'الأذان والتنبيهات',
    terms: ['أذان', 'إشعارات', 'منبه', 'صوت', 'تذكير'],
  ),
  _SettingsSearchEntry(
    id: 'location',
    title: 'الموقع والمدن المحفوظة',
    sectionTitle: 'الموقع والمدن المحفوظة',
    snippet: 'تحديد الموقع واختيار المدن المحفوظة.',
    query: 'الموقع والمدن المحفوظة',
    terms: ['مدينة', 'سفر', 'GPS', 'المكان'],
  ),
  _SettingsSearchEntry(
    id: 'prayer',
    title: 'حساب مواقيت الصلاة',
    sectionTitle: 'حساب مواقيت الصلاة',
    snippet: 'خيارات الحساب والمذهب والمواقيت.',
    query: 'حساب مواقيت الصلاة',
    terms: ['الصلاة', 'الحساب', 'العصر', 'الفجر', 'المغرب'],
  ),
  _SettingsSearchEntry(
    id: 'account',
    title: 'الحساب والمحتوى',
    sectionTitle: 'الحساب والمحتوى',
    snippet: 'الملف الشخصي والتنزيلات والمحتوى.',
    query: 'الحساب والمحتوى',
    terms: ['الملف الشخصي', 'تنزيلات', 'محتوى'],
  ),
  _SettingsSearchEntry(
    id: 'data_and_status',
    title: 'توفير البيانات',
    sectionTitle: 'استخدام البيانات وحالة التطبيق',
    snippet: 'تقليل استهلاك الباقة عند عرض الصور والوسائط الاختيارية.',
    query: 'توفير البيانات',
    terms: ['الإنترنت', 'الباقة', 'استهلاك البيانات', 'صور', 'وسائط'],
  ),
  _SettingsSearchEntry(
    id: 'games',
    title: 'تجربة ألعاب الفردوس',
    sectionTitle: 'تجربة ألعاب الفردوس',
    snippet: 'تفضيلات الاهتزاز والرسوم والصوت للألعاب.',
    query: 'تجربة ألعاب الفردوس',
    terms: ['الألعاب', 'اهتزازات', 'رسوم', 'صعوبة', 'بطارية'],
  ),
  _SettingsSearchEntry(
    id: 'advanced',
    title: 'تخصيصات إضافية',
    sectionTitle: 'تخصيصات إضافية',
    snippet: 'خيارات اللمس والخلفية والويدجت والمؤثرات.',
    query: 'تخصيصات إضافية',
    terms: ['متقدم', 'لمس', 'خلفية', 'ويدجت', 'مؤثرات صوتية'],
  ),
];

const List<_ToolSearchEntry> _toolSearchIndex = [
  _ToolSearchEntry(
    id: 'home',
    title: 'اليوم',
    group: 'التنقل الرئيسي',
    snippet: 'الصفحة الرئيسية ومواقيت الصلاة.',
    terms: ['الرئيسية', 'مواقيت الصلاة'],
  ),
  _ToolSearchEntry(
    id: 'journey',
    title: 'السجل',
    group: 'التنقل الرئيسي',
    snippet: 'متابعة سجل الصلاة والأعمال.',
    terms: ['سجل', 'متابعة'],
  ),
  _ToolSearchEntry(
    id: 'qibla',
    title: 'القبلة',
    group: 'التنقل الرئيسي',
    snippet: 'الانتقال إلى شاشة اتجاه القبلة.',
    terms: ['اتجاه القبلة'],
  ),
  _ToolSearchEntry(
    id: 'calendar',
    title: 'التقويم',
    group: 'التنقل الرئيسي',
    snippet: 'التاريخ الهجري ومواعيد التقويم.',
    terms: ['التاريخ الهجري'],
  ),
  _ToolSearchEntry(
    id: 'tasbih',
    title: 'السبحة',
    group: 'التنقل الرئيسي',
    snippet: 'عداد الذكر ومتابعة التسبيح.',
    terms: ['عداد الذكر', 'التسبيح'],
  ),
  _ToolSearchEntry(
    id: 'jannati',
    title: 'جنتي',
    group: 'التنقل الرئيسي',
    snippet: 'مساحة جنتي والأعمال اليومية.',
    terms: ['الأعمال اليومية'],
  ),
  _ToolSearchEntry(
    id: 'help_me',
    title: 'سكينة',
    group: 'التنقل الرئيسي',
    snippet: 'المساندة والمعرفة والأسئلة.',
    terms: ['المساندة', 'المعرفة', 'أسئلة'],
  ),
  _ToolSearchEntry(
    id: 'more',
    title: 'المزيد',
    group: 'التنقل الرئيسي',
    snippet: 'كل وجهات الفردوس والأنشطة.',
    terms: ['وجهات', 'أنشطة'],
  ),
  _ToolSearchEntry(
    id: 'library',
    title: 'المكتبة',
    group: 'التنقل الرئيسي',
    snippet: 'القرآن والأذكار والقراءة والتعلّم.',
    terms: ['قراءة', 'تعلّم'],
  ),
  _ToolSearchEntry(
    id: 'saved_items',
    title: 'محفوظاتي',
    group: 'المكتبة',
    snippet: 'علامات المصحف والمحتوى المفضل في مكان واحد.',
    terms: ['العلامات المرجعية', 'المحفوظات', 'المفضلة'],
  ),
  _ToolSearchEntry(
    id: 'diagnostics',
    title: 'تشخيص التطبيق',
    group: 'الإعدادات',
    snippet: 'إصدار التطبيق وحالة الموقع والتنبيهات على هذا الجهاز.',
    terms: ['أذونات', 'صلاحيات', 'الإصدار', 'تشخيص', 'حالة الجهاز'],
  ),
  _ToolSearchEntry(
    id: 'settings',
    title: 'الإعدادات',
    group: 'التنقل الرئيسي',
    snippet: 'المظهر والموقع والتنبيهات والراحة.',
    terms: ['الضبط', 'التخصيص', 'الراحة'],
  ),
  _ToolSearchEntry(
    id: 'arena',
    title: 'صالة الألعاب والرحلات',
    group: 'أنشطة اختيارية',
    snippet: 'استكشف الألعاب وخيارات اللعب مع العائلة.',
    terms: ['الألعاب', 'اللعب', 'الرحلات'],
  ),
  _ToolSearchEntry(
    id: 'game_journey',
    title: 'رحلة ألعاب الفردوس',
    group: 'أنشطة اختيارية',
    snippet: 'مسار مراحل وشارات وتحديات أسبوعية اختيارية.',
    terms: ['رحلة الألعاب', 'المراحل', 'الشارات', 'التحديات'],
  ),
  _ToolSearchEntry(
    id: 'family_challenge',
    title: 'تحدي العائلة',
    group: 'أنشطة اختيارية',
    snippet: 'أنشطة للمشاركة مع العائلة.',
    terms: ['العائلة', 'تحدي'],
  ),
  _ToolSearchEntry(
    id: 'events_missions',
    title: 'أعمال المناسبات',
    group: 'أنشطة اختيارية',
    snippet: 'تصفّح المهمات والأنشطة المتاحة.',
    terms: ['المهام', 'الأحداث', 'المناسبات'],
  ),
  _ToolSearchEntry(
    id: 'hasanat_store',
    title: 'مقتنيات الإنجاز',
    group: 'أنشطة اختيارية',
    snippet: 'المقتنيات والسجل السابق.',
    terms: ['متجر الحسنات', 'الحسنات', 'المتجر'],
  ),
  _ToolSearchEntry(
    id: 'prayer_stats',
    title: 'إحصائيات الصلاة',
    group: 'أنشطة اختيارية',
    snippet: 'التزامك خلال الأسبوع والشهر.',
    terms: ['إحصائيات', 'أسبوع', 'شهر', 'التزام'],
  ),
  _ToolSearchEntry(
    id: 'backup',
    title: 'النسخ الاحتياطي',
    group: 'أنشطة اختيارية',
    snippet: 'صدّر بياناتك أو استعدها.',
    terms: ['النسخ', 'تصدير', 'استعادة', 'بيانات'],
  ),
  _ToolSearchEntry(
    id: 'privacy',
    title: 'الخصوصية والبيانات',
    group: 'أنشطة اختيارية',
    snippet: 'تحكم في بيانات التطبيق.',
    terms: ['الخصوصية', 'حذف البيانات', 'مسح البيانات'],
  ),
  _ToolSearchEntry(
    id: 'about_me',
    title: 'الملف الشخصي',
    group: 'أنشطة اختيارية',
    snippet: 'معلوماتك وأهدافك الشخصية.',
    terms: ['الحساب', 'الملف', 'الشخصي'],
  ),
  _ToolSearchEntry(
    id: 'millionaire',
    title: 'مسابقة المليونير',
    group: 'أنشطة اختيارية',
    snippet: 'افتح المسابقة من صالة الألعاب.',
    terms: ['المليونير', 'مسابقة'],
  ),
];

class _ExistingDhikr {
  final String title;
  final String text;
  final String reference;

  const _ExistingDhikr(this.title, this.text, this.reference);
}

const List<_ExistingDhikr> _existingAdhkar = [
  _ExistingDhikr(
    '😴 ذكر النوم',
    'بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا.',
    'كان النبي ﷺ يقولها إذا أراد أن ينام (صحيح البخاري 6324).',
  ),
  _ExistingDhikr(
    '🌤️ ذكر الاستيقاظ',
    'الْحَمْدُ لِلَّهِ الَّذِي أَحْيَانَا بَعْدَ مَا أَمَاتَنَا وَإِلَيْهِ النُّشُورُ.',
    'كان النبي ﷺ يقولها إذا استيقظ من نومه (صحيح البخاري 6312).',
  ),
  _ExistingDhikr(
    '🌅 أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ',
    'أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ، وَالْحَمْدُ لِلَّهِ، لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ.',
    'يُقال مرة واحدة كل صباح ومساء لحفظ الملك لله والاعتراف بتوحيده (صحيح مسلم).',
  ),
  _ExistingDhikr(
    '💎 سيد الاستغفار',
    'اللَّهُمَّ أَنْتَ رَبِّي لَا إِلَهَ إِلَّا أَنْتَ، خَلَقْتَنِي وَأَنَا عَبْدُكَ، وَأَنَا عَلَى عَهْدِكَ وَوَعْدِكَ مَا اسْتَطَعْتُ، أَعُوذُ بِكَ مِنْ شَرِّ مَا صَنَعْتُ، أَبُوءُ لَكَ بِنِعْمَتِكَ عَلَيَّ، وَأَبُوءُ لَكَ بِذَنْبِي فَاغْفِرْ لِي فَإِنَّهُ لَا يَغْفِرُ الذُّنُوبَ إِلَّا أَنْتَ.',
    'من قالها موقناً بها فمات من يومه أو ليلته دخل الجنة — صحيح البخاري (6306).',
  ),
  _ExistingDhikr(
    '🛡️ بِسْمِ اللَّهِ الَّذِي لَا يَضُرُّ مَعَ اسْمِهِ شَيْءٍ (3 مرات)',
    'بِسْمِ اللَّهِ الَّذِي لَا يَضُرُّ مَعَ اسْمِهِ شَيْءٌ فِي الْأَرْضِ وَلَا فِي السَّمَاءِ وَهُوَ السَّمِيعُ الْعَلِيمُ.',
    'من قالها ثلاثاً إذا أصبح وثلاثاً إذا أمسى لم يضره شيء أبداً (حديث صحيح).',
  ),
  _ExistingDhikr(
    '✨ رَضِيتُ بِاللَّهِ رَبًّا (3 مرات)',
    'رَضِيتُ بِاللَّهِ رَبًّا، وَبِالْإِسْلَامِ دِينًا، وَبِمُحَمَّدٍ ﷺ نَبِيًّا وَرَسُولًا.',
    'كان حقاً على الله تعالى أن يرضيه يوم القيامة (حديث حسن).',
  ),
];
