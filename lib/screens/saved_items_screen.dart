import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/adhkar_session.dart';
import '../models/arena_games_catalog.dart';
import '../models/islamic_books_catalog.dart';
import '../models/islamic_stories_data.dart';
import '../models/quran_model.dart';
import '../models/theme_favorites_store.dart';
import '../providers/settings_provider.dart';
import '../services/adhkar_session_store.dart';
import '../services/arena_library_store.dart';
import '../services/offline_content_download_service.dart';
import '../services/quran_bookmarks_store.dart';
import '../theme/islamic_theme.dart';
import '../widgets/calm_ui.dart';
import '../widgets/unified_theme_hub.dart';
import 'arena_hub_screen.dart';
import 'islamic_books_sheet.dart';
import 'islamic_stories_screen.dart';
import 'quran_azkar_sheet.dart';
import 'quran_reader_screen.dart';

enum SavedItemsCategory { all, quran, themes, books, stories, games, adhkar }

extension SavedItemsCategoryPresentation on SavedItemsCategory {
  String get label => switch (this) {
        SavedItemsCategory.all => 'الكل',
        SavedItemsCategory.quran => 'علامات القرآن',
        SavedItemsCategory.themes => 'المظاهر',
        SavedItemsCategory.books => 'الكتب المحفوظة',
        SavedItemsCategory.stories => 'القصص المحفوظة',
        SavedItemsCategory.games => 'الألعاب المفضلة',
        SavedItemsCategory.adhkar => 'جلسات الأذكار',
      };

  IconData get icon => switch (this) {
        SavedItemsCategory.all => Icons.bookmark_rounded,
        SavedItemsCategory.quran => Icons.menu_book_rounded,
        SavedItemsCategory.themes => Icons.palette_outlined,
        SavedItemsCategory.books => Icons.library_books_outlined,
        SavedItemsCategory.stories => Icons.auto_stories_outlined,
        SavedItemsCategory.games => Icons.sports_esports_outlined,
        SavedItemsCategory.adhkar => Icons.auto_awesome_outlined,
      };
}

class SavedItemsScreen extends StatefulWidget {
  const SavedItemsScreen({super.key});

  @override
  State<SavedItemsScreen> createState() => _SavedItemsScreenState();
}

class _SavedRecord {
  final SavedItemsCategory category;
  final String id;
  final String title;
  final String subtitle;
  final IconData icon;
  final String? imageAsset;
  final Object payload;

  const _SavedRecord({
    required this.category,
    required this.id,
    required this.title,
    required this.subtitle,
    required this.icon,
    required this.payload,
    this.imageAsset,
  });
}

class _SavedAdhkarSession {
  final AdhkarSessionPeriod period;
  final AdhkarSessionState state;
  final String currentTitle;

  const _SavedAdhkarSession({
    required this.period,
    required this.state,
    required this.currentTitle,
  });
}

class _SavedItemsScreenState extends State<SavedItemsScreen> {
  final TextEditingController _searchController = TextEditingController();
  SavedItemsCategory _category = SavedItemsCategory.all;
  String _query = '';
  bool _loading = true;
  String? _loadError;
  Set<SavedItemsCategory> _sourceErrors = const {};
  int _staleRecords = 0;

  List<QuranBookmark> _bookmarks = const [];
  List<QuranSurah> _quranSurahs = const [];
  Set<String> _themeKeys = const {};
  Set<String> _gameIds = const {};
  Set<String> _downloadedIds = const {};
  List<_SavedAdhkarSession> _adhkarSessions = const [];

  @override
  void initState() {
    super.initState();
    _loadItems();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadItems({bool showLoading = true}) async {
    if (!mounted) return;
    if (showLoading) setState(() => _loading = true);

    final sourceErrors = <SavedItemsCategory>{};
    var staleRecords = 0;
    List<QuranBookmark> bookmarks = const [];
    List<QuranSurah> quranSurahs = const [];
    Set<String> themeKeys = const {};
    Set<String> gameIds = const {};
    Set<String> downloadedIds = const {};
    List<_SavedAdhkarSession> adhkarSessions = const [];

    try {
      bookmarks = await QuranBookmarksStore.load();
      if (bookmarks.isNotEmpty) {
        try {
          quranSurahs = await QuranRepository.loadCompleteQuran();
        } catch (_) {
          sourceErrors.add(SavedItemsCategory.quran);
        }
      }
    } catch (_) {
      sourceErrors.add(SavedItemsCategory.quran);
    }
    if (quranSurahs.isNotEmpty) {
      staleRecords += bookmarks.where((bookmark) {
        final surahIndex = bookmark.surahNumber - 1;
        if (surahIndex < 0 || surahIndex >= quranSurahs.length) return true;
        final surah = quranSurahs[surahIndex];
        return bookmark.ayahNumber < 1 ||
            bookmark.ayahNumber > surah.ayahs.length;
      }).length;
    } else if (bookmarks.isNotEmpty) {
      staleRecords += bookmarks.length;
    }

    try {
      final prefs = await SharedPreferences.getInstance();
      const favorites = ThemeFavoritesStore();
      themeKeys = favorites.read(
        prefs,
        IslamicTheme.allThemes.map((theme) => theme.key),
      );
    } catch (_) {
      sourceErrors.add(SavedItemsCategory.themes);
    }

    try {
      final library = ArenaLibraryStore();
      final validIds = ArenaGamesCatalog.featuredGames.map((game) => game.id);
      await library.init(validIds: validIds);
      gameIds = library.favoriteIds;
    } catch (_) {
      sourceErrors.add(SavedItemsCategory.games);
    }

    try {
      final downloads = OfflineContentDownloadService.instance;
      await downloads.init().timeout(const Duration(seconds: 2));
      downloadedIds = downloads.downloadedIds;
      final knownIds = <String>{
        ...IslamicBooksCatalog.allBooks.map((book) => book.id),
        ...IslamicStoriesCatalog.allStories.map((story) => story.id),
      };
      staleRecords +=
          downloadedIds.where((id) => !knownIds.contains(id)).length;
    } catch (_) {
      sourceErrors.add(SavedItemsCategory.books);
      sourceErrors.add(SavedItemsCategory.stories);
    }

    try {
      final sessions = <_SavedAdhkarSession>[];
      for (final period in AdhkarSessionPeriod.values) {
        final ids = QuranAzkarSheet.guidedAdhkarIds(period);
        final state = await AdhkarSessionStore.load(
          validIds: ids,
          itemCount: ids.length,
          period: period,
        );
        if (state != null) {
          sessions.add(
            _SavedAdhkarSession(
              period: period,
              state: state,
              currentTitle: QuranAzkarSheet.guidedAdhkarTitle(
                period,
                state.itemIndex,
              ),
            ),
          );
        }
      }
      adhkarSessions = List.unmodifiable(sessions);
    } catch (_) {
      sourceErrors.add(SavedItemsCategory.adhkar);
    }

    if (!mounted) return;
    setState(() {
      _loading = false;
      _loadError =
          sourceErrors.length >= 5 ? 'تعذّر قراءة مساحتك المحفوظة الآن.' : null;
      _sourceErrors = Set.unmodifiable(sourceErrors);
      _staleRecords = staleRecords;
      _bookmarks = bookmarks;
      _quranSurahs = quranSurahs;
      _themeKeys = themeKeys;
      _gameIds = gameIds;
      _downloadedIds = downloadedIds;
      _adhkarSessions = adhkarSessions;
    });
  }

  List<_SavedRecord> get _records {
    final records = <_SavedRecord>[];
    for (final bookmark in _bookmarks) {
      final surahIndex = bookmark.surahNumber - 1;
      if (surahIndex < 0 || surahIndex >= _quranSurahs.length) continue;
      final surah = _quranSurahs[surahIndex];
      if (bookmark.ayahNumber < 1 || bookmark.ayahNumber > surah.ayahs.length) {
        continue;
      }
      records.add(
        _SavedRecord(
          category: SavedItemsCategory.quran,
          id: bookmark.id,
          title:
              'سورة ${bookmark.surahName.isEmpty ? surah.cleanName : bookmark.surahName} • الآية ${_arabicDigits(bookmark.ayahNumber)}',
          subtitle: 'علامة مرجعية محفوظة في المصحف الشريف',
          icon: Icons.menu_book_rounded,
          payload: bookmark,
        ),
      );
    }

    for (final key in _themeKeys) {
      final theme = IslamicTheme.getThemeOption(key);
      final spec = FirdawsParadiseRegistry.forKey(theme.key);
      records.add(
        _SavedRecord(
          category: SavedItemsCategory.themes,
          id: theme.key,
          title: spec.title,
          subtitle: '${theme.category.label} • مظهر مفضل محفوظ',
          icon: theme.icon,
          imageAsset: spec.imageAsset,
          payload: theme,
        ),
      );
    }

    for (final book in IslamicBooksCatalog.allBooks) {
      if (!_downloadedIds.contains(book.id)) continue;
      records.add(
        _SavedRecord(
          category: SavedItemsCategory.books,
          id: book.id,
          title: book.title,
          subtitle: '${book.author} • نسخة محفوظة للقراءة دون اتصال',
          icon: Icons.library_books_outlined,
          payload: book,
        ),
      );
    }

    for (final story in IslamicStoriesCatalog.allStories) {
      if (!_downloadedIds.contains(story.id)) continue;
      records.add(
        _SavedRecord(
          category: SavedItemsCategory.stories,
          id: story.id,
          title: story.title,
          subtitle:
              '${story.category.shortLabel} • قصة محفوظة للقراءة دون اتصال',
          icon: Icons.auto_stories_outlined,
          payload: story,
        ),
      );
    }

    for (final game in ArenaGamesCatalog.featuredGames) {
      if (!_gameIds.contains(game.id)) continue;
      records.add(
        _SavedRecord(
          category: SavedItemsCategory.games,
          id: game.id,
          title: game.title,
          subtitle: '${game.category} • لعبة مفضلة',
          icon: Icons.sports_esports_outlined,
          payload: game,
        ),
      );
    }

    for (final session in _adhkarSessions) {
      records.add(
        _SavedRecord(
          category: SavedItemsCategory.adhkar,
          id: 'adhkar:${session.period.storageValue}',
          title: '${session.period.arabicLabel} • ${session.currentTitle}',
          subtitle: session.state.completed
              ? 'جلسة محفوظة • اكتملت الجولة الحالية'
              : 'جلسة محفوظة • موضع الذكر والعداد محفوظان',
          icon: Icons.auto_awesome_outlined,
          payload: session,
        ),
      );
    }
    return records;
  }

  List<_SavedRecord> get _visibleRecords {
    final normalized = _normalize(_query);
    return _records.where((record) {
      if (_category != SavedItemsCategory.all && record.category != _category) {
        return false;
      }
      if (normalized.isEmpty) return true;
      return _normalize('${record.title} ${record.subtitle}')
          .contains(normalized);
    }).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final records = _visibleRecords;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: theme.scaffoldBackgroundColor,
        appBar: AppBar(
          title: const Text('محفوظاتي'),
          leading: IconButton(
            key: const ValueKey('saved-items-back'),
            tooltip: 'العودة',
            icon: const Icon(Icons.arrow_back_rounded),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
          actions: [
            IconButton(
              key: const ValueKey('saved-items-refresh'),
              tooltip: 'تحديث المحفوظات',
              icon: const Icon(Icons.refresh_rounded),
              onPressed: _loading ? null : () => _loadItems(),
            ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1120),
              child: CustomScrollView(
                slivers: [
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                    sliver: SliverToBoxAdapter(child: _buildIntro(scheme)),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                    sliver: SliverToBoxAdapter(
                      child: _buildSearchAndFilters(scheme),
                    ),
                  ),
                  if (_sourceErrors.isNotEmpty || _staleRecords > 0)
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                      sliver: SliverToBoxAdapter(
                        child: _buildStatusNotice(scheme),
                      ),
                    ),
                  if (_loading)
                    const SliverFillRemaining(
                      hasScrollBody: false,
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (_loadError != null)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _buildErrorState(scheme),
                    )
                  else if (records.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _buildEmptyState(),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                      sliver: SliverList.builder(
                        itemCount: records.length,
                        itemBuilder: (context, index) => Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: _buildRecordCard(records[index]),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildIntro(ColorScheme scheme) {
    return CalmCard(
      color: scheme.surface,
      padding: const EdgeInsets.all(20),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const CalmIconBadge(Icons.bookmark_rounded, size: 58),
          const SizedBox(width: 15),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'مساحتك المحفوظة',
                  style: Theme.of(context)
                      .textTheme
                      .titleLarge
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  'علاماتك وتفضيلاتك المحفوظة من المصادر الموجودة فعلاً في الفردوس، بلا نسخ موازية أو سجل جديد.',
                  softWrap: true,
                  style: Theme.of(context)
                      .textTheme
                      .bodyMedium
                      ?.copyWith(color: scheme.onSurfaceVariant, height: 1.55),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchAndFilters(ColorScheme scheme) {
    final allRecords = _records;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          key: const ValueKey('saved-items-search'),
          controller: _searchController,
          textDirection: TextDirection.rtl,
          textInputAction: TextInputAction.search,
          onChanged: (value) => setState(() => _query = value),
          decoration: InputDecoration(
            hintText: 'ابحث في محفوظاتك',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: _query.isEmpty
                ? null
                : IconButton(
                    tooltip: 'مسح البحث',
                    icon: const Icon(Icons.clear_rounded),
                    onPressed: () {
                      _searchController.clear();
                      setState(() => _query = '');
                    },
                  ),
            filled: true,
            fillColor: scheme.surface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(17),
              borderSide: BorderSide(color: scheme.outlineVariant),
            ),
            enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(17),
              borderSide: BorderSide(color: scheme.outlineVariant),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          height: 47,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            itemCount: SavedItemsCategory.values.length,
            separatorBuilder: (_, __) => const SizedBox(width: 8),
            itemBuilder: (context, index) {
              final category = SavedItemsCategory.values[index];
              final count = category == SavedItemsCategory.all
                  ? allRecords.length
                  : allRecords
                      .where((record) => record.category == category)
                      .length;
              return ChoiceChip(
                key: ValueKey('saved-category-${category.name}'),
                selected: _category == category,
                avatar: Icon(category.icon, size: 18),
                label: Text('${category.label} ($count)'),
                onSelected: (_) => setState(() => _category = category),
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildStatusNotice(ColorScheme scheme) {
    final parts = <String>[];
    if (_sourceErrors.contains(SavedItemsCategory.quran)) {
      parts.add('علامات القرآن');
    }
    if (_sourceErrors.contains(SavedItemsCategory.themes)) parts.add('المظاهر');
    if (_sourceErrors.contains(SavedItemsCategory.games)) parts.add('الألعاب');
    if (_sourceErrors.contains(SavedItemsCategory.books) ||
        _sourceErrors.contains(SavedItemsCategory.stories)) {
      parts.add('التنزيلات');
    }
    if (_sourceErrors.contains(SavedItemsCategory.adhkar)) parts.add('الأذكار');
    final messages = <String>[];
    if (parts.isNotEmpty) {
      messages.add(
        'تعذّر التحقق من: ${parts.join('، ')}. لم نعرض سجلات غير مؤكدة.',
      );
    }
    if (_staleRecords > 0) {
      messages.add(
        'تم تجاهل ${_arabicDigits(_staleRecords)} سجلًا قديماً أو غير متاح؛ لم تُحذف أي بيانات.',
      );
    }
    return Container(
      width: double.infinity,
      padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
      decoration: BoxDecoration(
        color: scheme.errorContainer.withOpacity(.55),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.error.withOpacity(.28)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.info_outline_rounded, color: scheme.error),
          const SizedBox(width: 9),
          Expanded(
            child: Text(
              messages.join('\n'),
              softWrap: true,
              style: TextStyle(color: scheme.onErrorContainer, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorState(ColorScheme scheme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: CalmCard(
          color: scheme.surface,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.cloud_off_rounded, size: 48, color: scheme.error),
              const SizedBox(height: 12),
              Text(
                _loadError!,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'لم نغيّر أي سجل محفوظ. يمكنك المحاولة مرة أخرى.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 14),
              FilledButton.icon(
                onPressed: () => _loadItems(),
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    final hasFilter =
        _query.trim().isNotEmpty || _category != SavedItemsCategory.all;
    return Center(
      child: CalmEmptyState(
        icon: hasFilter
            ? Icons.search_off_rounded
            : Icons.bookmark_border_rounded,
        title: hasFilter ? 'لا توجد محفوظات مطابقة' : 'لا توجد محفوظات بعد',
        subtitle: hasFilter
            ? 'جرّب كلمة أخرى أو اعرض كل الفئات.'
            : 'ستظهر هنا علامات القرآن والمظاهر المفضلة والألعاب والتنزيلات التي تحفظها من مصادرها الأصلية.',
      ),
    );
  }

  Widget _buildRecordCard(_SavedRecord record) {
    final scheme = Theme.of(context).colorScheme;
    final image = record.imageAsset == null
        ? CalmIconBadge(record.icon, size: 52)
        : ClipRRect(
            borderRadius: BorderRadius.circular(17),
            child: SizedBox(
              width: 74,
              height: 66,
              child: Image.asset(
                record.imageAsset!,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) =>
                    CalmIconBadge(record.icon, size: 52),
              ),
            ),
          );
    return Semantics(
      button: true,
      label: '${record.title}. ${record.subtitle}',
      child: CalmCard(
        key: ValueKey('saved-record-${record.category.name}-${record.id}'),
        color: scheme.surface,
        padding: const EdgeInsetsDirectional.fromSTEB(14, 14, 10, 14),
        onTap: () => _openRecord(record),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            image,
            const SizedBox(width: 13),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    record.title,
                    softWrap: true,
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w800, height: 1.35),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    record.subtitle,
                    softWrap: true,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.45,
                        ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 7),
            Icon(Icons.chevron_left_rounded, color: scheme.primary),
          ],
        ),
      ),
    );
  }

  Future<void> _openRecord(_SavedRecord record) async {
    switch (record.category) {
      case SavedItemsCategory.quran:
        final bookmark = record.payload as QuranBookmark;
        final surahIndex = bookmark.surahNumber - 1;
        if (surahIndex < 0 || surahIndex >= _quranSurahs.length) return;
        final surah = _quranSurahs[surahIndex];
        if (bookmark.ayahNumber < 1 ||
            bookmark.ayahNumber > surah.ayahs.length) {
          return;
        }
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => QuranReaderScreen(
              initialSurahNumber: bookmark.surahNumber,
              initialHighlightAyah: bookmark.ayahNumber,
            ),
          ),
        );
        break;
      case SavedItemsCategory.themes:
        await _showThemeActions(record.payload as ThemeOption);
        break;
      case SavedItemsCategory.books:
        final settings = _settingsOrNull();
        if (settings == null || !mounted) return;
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => IslamicBooksSheet(
              themeOption: IslamicTheme.getThemeOption(settings.selectedTheme),
              isNightMode: settings.isNightEffective,
            ),
          ),
        );
        break;
      case SavedItemsCategory.stories:
        final story = record.payload as IslamicStory;
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => IslamicStoriesScreen(initialStoryId: story.id),
          ),
        );
        break;
      case SavedItemsCategory.games:
        final game = record.payload as ArenaFeaturedGame;
        await Navigator.of(context).push<void>(
          MaterialPageRoute<void>(
            builder: (_) => ArenaHubScreen(initialGameId: game.id),
          ),
        );
        break;
      case SavedItemsCategory.adhkar:
        final settings = _settingsOrNull();
        if (settings == null || !mounted) return;
        await QuranAzkarSheet.showAzkarReader(
          context,
          Theme.of(context).colorScheme.primary,
        );
        break;
      case SavedItemsCategory.all:
        break;
    }
    if (mounted) await _loadItems(showLoading: false);
  }

  Future<void> _showThemeActions(ThemeOption theme) async {
    final action = await showDialog<String>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text(theme.name),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Image.asset(
                  FirdawsParadiseRegistry.forKey(theme.key).imageAsset,
                  height: 138,
                  fit: BoxFit.cover,
                  errorBuilder: (_, __, ___) => Container(
                    height: 138,
                    color: Theme.of(dialogContext).colorScheme.primaryContainer,
                    child: Icon(theme.icon, size: 44),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(theme.subtitle, softWrap: true),
              const SizedBox(height: 8),
              const Text(
                'المعاينة لا تغيّر مظهرك. اختر التطبيق صراحةً إذا أردت استخدامه.',
                softWrap: true,
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop('preview'),
              child: const Text('معاينة المعرض'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop('apply'),
              child: const Text('تطبيق المظهر'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || action == null) return;
    if (action == 'preview') {
      await ThemeHubSheet.show(context);
      return;
    }
    final settings = _settingsOrNull();
    if (settings == null) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('تعذّر الوصول إلى إعدادات المظهر الآن.'),
          ),
        );
      }
      return;
    }
    settings.setTheme(theme.key);
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('تم تطبيق «${theme.name}» على التطبيق.')),
      );
      setState(() {});
    }
  }

  SettingsProvider? _settingsOrNull() {
    try {
      return Provider.of<SettingsProvider>(context, listen: false);
    } catch (_) {
      return null;
    }
  }
}

String _normalize(String value) {
  return value
      .toLowerCase()
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
      .replaceAll('أ', 'ا')
      .replaceAll('إ', 'ا')
      .replaceAll('آ', 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll('ة', 'ه')
      .replaceAllMapped(RegExp(r'[٠-٩۰-۹]'), (match) {
    final value = match.group(0)!;
    const arabic = '٠١٢٣٤٥٦٧٨٩';
    const persian = '۰۱۲۳۴۵۶۷۸۹';
    final arabicIndex = arabic.indexOf(value);
    return (arabicIndex >= 0 ? arabicIndex : persian.indexOf(value)).toString();
  });
}

String _arabicDigits(int value) {
  const digits = '٠١٢٣٤٥٦٧٨٩';
  return value
      .toString()
      .split('')
      .map((digit) => digits[int.parse(digit)])
      .join();
}
