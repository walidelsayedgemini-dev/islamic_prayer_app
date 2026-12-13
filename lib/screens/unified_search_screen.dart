import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/unified_search_result.dart';
import '../providers/settings_provider.dart';
import '../services/search_history_store.dart';
import '../services/unified_search_service.dart';
import '../theme/islamic_theme.dart';
import 'about_me_screen.dart';
import 'arena_hub_screen.dart';
import 'backup_screen.dart';
import 'diagnostics_screen.dart';
import 'events_missions_screen.dart';
import 'family_challenge_screen.dart';
import 'game_journey_screen.dart';
import 'hasanat_store_screen.dart';
import 'islamic_books_sheet.dart';
import 'islamic_stories_screen.dart';
import 'main_navigation_screen.dart';
import 'prayer_stats_screen.dart';
import 'privacy_data_screen.dart';
import 'quran_azkar_sheet.dart';
import 'quran_reader_screen.dart';
import 'sahih_hadith_screen.dart';
import 'saved_items_screen.dart';
import 'settings_screen.dart';

class UnifiedSearchScreen extends StatefulWidget {
  const UnifiedSearchScreen({super.key});

  @override
  State<UnifiedSearchScreen> createState() => _UnifiedSearchScreenState();
}

class _UnifiedSearchScreenState extends State<UnifiedSearchScreen> {
  static const Duration _debounceDuration = Duration(milliseconds: 320);

  final TextEditingController _controller = TextEditingController();
  Timer? _debounce;
  String _query = '';
  List<UnifiedSearchResult> _results = const [];
  final SearchHistoryStore _historyStore = SearchHistoryStore();
  List<String> _history = const [];
  bool _loading = false;
  String? _error;
  int _requestVersion = 0;
  final Set<UnifiedSearchSource> _selectedSources =
      UnifiedSearchSource.values.toSet();

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final history = await _historyStore.load();
    if (!mounted) return;
    setState(() => _history = history);
  }

  Future<void> _rememberQuery(String query) async {
    final history = await _historyStore.add(query);
    if (!mounted) return;
    setState(() => _history = history);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final requestVersion = ++_requestVersion;
    final normalized = UnifiedSearchService.normalizeQuery(value);
    setState(() {
      _query = value;
      _error = null;
      if (normalized.isEmpty ||
          normalized.runes.length < UnifiedSearchService.minQueryLength) {
        _results = const [];
        _loading = false;
      } else {
        _loading = true;
      }
    });

    if (normalized.runes.length < UnifiedSearchService.minQueryLength) return;
    _debounce = Timer(_debounceDuration, () {
      _runSearch(value, requestVersion);
    });
  }

  Future<void> _runSearch(
    String query,
    int requestVersion, {
    bool saveToHistory = false,
  }) async {
    try {
      final results = await UnifiedSearchService.search(
        query,
        sources: Set<UnifiedSearchSource>.from(_selectedSources),
      );
      if (!mounted || requestVersion != _requestVersion) return;
      setState(() {
        _results = results;
        _loading = false;
        _error = null;
      });
      if (saveToHistory) await _rememberQuery(query);
    } catch (_) {
      if (!mounted || requestVersion != _requestVersion) return;
      setState(() {
        _results = const [];
        _loading = false;
        _error = 'تعذّر تحميل بيانات البحث المحلية. حاول مرة أخرى.';
      });
    }
  }

  void _retrySearch() {
    final normalized = UnifiedSearchService.normalizeQuery(_query);
    if (normalized.runes.length < UnifiedSearchService.minQueryLength) return;
    final requestVersion = ++_requestVersion;
    setState(() {
      _loading = true;
      _error = null;
    });
    _runSearch(_query, requestVersion);
  }

  void _submitQuery(String value) {
    final normalized = UnifiedSearchService.normalizeQuery(value);
    if (normalized.runes.length < UnifiedSearchService.minQueryLength) return;
    _debounce?.cancel();
    final requestVersion = ++_requestVersion;
    setState(() {
      _query = value;
      _loading = true;
      _error = null;
    });
    _runSearch(value, requestVersion, saveToHistory: true);
  }

  void _clearQuery() {
    _controller.clear();
    _onQueryChanged('');
  }

  void _toggleSource(UnifiedSearchSource source, bool selected) {
    _requestVersion++;
    setState(() {
      if (selected) {
        _selectedSources.add(source);
      } else {
        _selectedSources.remove(source);
      }
    });
    final normalized = UnifiedSearchService.normalizeQuery(_query);
    if (normalized.runes.length >= UnifiedSearchService.minQueryLength &&
        _selectedSources.isNotEmpty) {
      _retrySearch();
    } else {
      setState(() {
        _results = const [];
        _loading = false;
      });
    }
  }

  void _applySuggestion(String suggestion) {
    _controller.text = suggestion;
    _onQueryChanged(suggestion);
  }

  void _selectHistory(String query) {
    _controller.text = query;
    _submitQuery(query);
  }

  Future<void> _removeHistory(String query) async {
    final history = await _historyStore.remove(query);
    if (!mounted) return;
    setState(() => _history = history);
  }

  Future<void> _clearHistory() async {
    await _historyStore.clear();
    if (!mounted) return;
    setState(() => _history = const []);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      backgroundColor: scheme.surface,
      appBar: AppBar(
        title: const Text('البحث في الفردوس'),
        centerTitle: false,
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          top: false,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      key: const ValueKey('unified-search-field'),
                      controller: _controller,
                      textDirection: TextDirection.rtl,
                      textInputAction: TextInputAction.search,
                      onChanged: _onQueryChanged,
                      onSubmitted: (value) {
                        _submitQuery(value);
                      },
                      decoration: InputDecoration(
                        labelText: 'بحث في الفردوس',
                        hintText: 'ابحث في النصوص والإعدادات والأدوات والألعاب',
                        prefixIcon:
                            Icon(Icons.search_rounded, color: scheme.primary),
                        suffixIcon: _query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'مسح البحث',
                                onPressed: _clearQuery,
                                icon: const Icon(Icons.close_rounded),
                              ),
                        filled: true,
                        fillColor: scheme.surfaceContainerHighest,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(18),
                          borderSide: BorderSide.none,
                        ),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'بحث محلي في المحتوى والإعدادات والأدوات والألعاب الموجودة على الجهاز.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                    const SizedBox(height: 10),
                    Semantics(
                      label: 'تصفية مصادر البحث',
                      child: SizedBox(
                        height: 64,
                        child: SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: UnifiedSearchSource.values.map((source) {
                              final selected =
                                  _selectedSources.contains(source);
                              return Padding(
                                padding:
                                    const EdgeInsetsDirectional.only(end: 8),
                                child: ConstrainedBox(
                                  constraints:
                                      const BoxConstraints(minHeight: 48),
                                  child: FilterChip(
                                    label: Text(source.label),
                                    selected: selected,
                                    materialTapTargetSize:
                                        MaterialTapTargetSize.padded,
                                    onSelected: (value) =>
                                        _toggleSource(source, value),
                                  ),
                                ),
                              );
                            }).toList(growable: false),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(child: _buildResultsBody(context, scheme)),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildResultsBody(BuildContext context, ColorScheme scheme) {
    if (_query.trim().isEmpty) {
      if (_history.isNotEmpty) {
        return _buildHistoryBody(context, scheme);
      }
      return const _SearchMessage(
        key: ValueKey('unified-search-idle'),
        icon: Icons.manage_search_rounded,
        title: 'ابدأ البحث',
        message: 'اكتب حرفين على الأقل للبحث في محتوى وأدوات التطبيق المحلية.',
      );
    }

    final normalized = UnifiedSearchService.normalizeQuery(_query);
    if (normalized.runes.length < UnifiedSearchService.minQueryLength) {
      return const _SearchMessage(
        key: ValueKey('unified-search-short-query'),
        icon: Icons.short_text_rounded,
        title: 'أكمل عبارة البحث',
        message: 'يلزم إدخال حرفين على الأقل لبدء البحث.',
      );
    }

    if (_loading) {
      return Semantics(
        liveRegion: true,
        label: 'جارٍ البحث في مصادر المكتبة المحددة',
        child: const _SearchMessage(
          key: ValueKey('unified-search-loading'),
          icon: Icons.search_rounded,
          title: 'جارٍ البحث في المكتبة…',
          message: 'يتم فحص المحتوى المحلي وترتيب النتائج حسب الصلة.',
          showProgress: true,
        ),
      );
    }

    if (_error != null) {
      return _SearchMessage(
        key: const ValueKey('unified-search-error'),
        icon: Icons.error_outline_rounded,
        title: 'تعذّر إكمال البحث',
        message: _error!,
        actionLabel: 'إعادة المحاولة',
        onAction: _retrySearch,
      );
    }

    if (_results.isEmpty) {
      return Column(
        children: [
          Expanded(
            child: Semantics(
              liveRegion: true,
              label: 'لا توجد نتائج مطابقة في مصادر البحث المحددة',
              child: const _SearchMessage(
                key: ValueKey('unified-search-no-results'),
                icon: Icons.search_off_rounded,
                title: 'لا توجد نتائج مطابقة',
                message:
                    'جرّب كلمة أخرى، عبارة أقصر، أو وسّع مصادر البحث المحددة.',
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
            child: Wrap(
              alignment: WrapAlignment.center,
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final suggestion in const [
                  'الرحمة',
                  'الصلاة',
                  'أذكار الصباح',
                ])
                  OutlinedButton(
                    onPressed: () => _applySuggestion(suggestion),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                    child: Text(suggestion),
                  ),
              ],
            ),
          ),
        ],
      );
    }

    return ListView.separated(
      key: const ValueKey('unified-search-results'),
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
      itemCount: _results.length,
      separatorBuilder: (_, __) => const SizedBox(height: 10),
      itemBuilder: (context, index) {
        final result = _results[index];
        return _SearchResultCard(
          key: ValueKey(result.stableKey),
          result: result,
          query: _query,
          onTap: () => _openResult(result),
        );
      },
    );
  }

  Widget _buildHistoryBody(BuildContext context, ColorScheme scheme) {
    return ListView(
      key: const ValueKey('unified-search-history'),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                'عمليات البحث الأخيرة',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
            TextButton.icon(
              onPressed: _clearHistory,
              icon: const Icon(Icons.delete_sweep_outlined),
              label: const Text('مسح الكل'),
              style: TextButton.styleFrom(minimumSize: const Size(0, 48)),
            ),
          ],
        ),
        const SizedBox(height: 6),
        for (final query in _history)
          Card(
            key: ValueKey('search-history-$query'),
            margin: const EdgeInsets.only(bottom: 8),
            child: ListTile(
              minVerticalPadding: 8,
              leading: Icon(Icons.history_rounded, color: scheme.primary),
              title: Text(query, textDirection: TextDirection.rtl),
              onTap: () => _selectHistory(query),
              trailing: IconButton(
                tooltip: 'حذف البحث $query',
                onPressed: () => _removeHistory(query),
                icon: const Icon(Icons.close_rounded),
              ),
            ),
          ),
      ],
    );
  }

  Future<void> _openResult(UnifiedSearchResult result) async {
    await _rememberQuery(_query);
    if (!mounted) return;
    switch (result.source) {
      case UnifiedSearchSource.quran:
        if (result.surahNumber == null || result.ayahNumber == null) return;
        await Navigator.of(context).push<void>(MaterialPageRoute<void>(
          builder: (_) => QuranReaderScreen(
            initialSurahNumber: result.surahNumber,
            initialHighlightAyah: result.ayahNumber,
          ),
        ));
        return;
      case UnifiedSearchSource.hadith:
        final hadithId = result.hadithId;
        if (hadithId == null) return;
        await Navigator.of(context).push<void>(MaterialPageRoute<void>(
          builder: (_) => SahihHadithScreen(initialHadithId: hadithId),
        ));
        return;
      case UnifiedSearchSource.story:
        final storyId = result.storyId;
        if (storyId == null) return;
        await Navigator.of(context).push<void>(MaterialPageRoute<void>(
          builder: (_) => IslamicStoriesScreen(initialStoryId: storyId),
        ));
        return;
      case UnifiedSearchSource.adhkar:
      case UnifiedSearchSource.book:
        await _confirmSafeSourceOpen(result);
        return;
      case UnifiedSearchSource.settings:
        final sectionId = result.settingsSectionId;
        if (sectionId == null) return;
        await Navigator.of(context).push<void>(MaterialPageRoute<void>(
          builder: (routeContext) => Scaffold(
            appBar: AppBar(
              title: const Text('الإعدادات'),
              leading: IconButton(
                tooltip: 'العودة إلى البحث',
                icon: const Icon(Icons.arrow_back_rounded),
                onPressed: () => Navigator.of(routeContext).pop(),
              ),
            ),
            body: SettingsScreen(
              initialSearchQuery: result.settingsQuery ?? result.title,
              initialSectionId: sectionId,
            ),
          ),
        ));
        return;
      case UnifiedSearchSource.game:
        final gameId = result.gameId;
        if (gameId == null) return;
        await Navigator.of(context).push<void>(MaterialPageRoute<void>(
          builder: (_) => ArenaHubScreen(initialGameId: gameId),
        ));
        return;
      case UnifiedSearchSource.tool:
        await _openTool(result.toolId);
        return;
    }
  }

  Future<void> _openTool(String? toolId) async {
    if (toolId == null) return;
    switch (toolId) {
      case 'home':
        _leaveToMainNavigation(0);
        return;
      case 'journey':
        _leaveToMainNavigation(1);
        return;
      case 'qibla':
        _leaveToMainNavigation(2);
        return;
      case 'calendar':
        _leaveToMainNavigation(3);
        return;
      case 'tasbih':
        _leaveToMainNavigation(4);
        return;
      case 'jannati':
        _leaveToMainNavigation(5);
        return;
      case 'help_me':
        _leaveToMainNavigation(6);
        return;
      case 'more':
        _leaveToMainNavigation(8);
        return;
      case 'library':
        _leaveToMainNavigation(9);
        return;
      case 'saved_items':
        await _pushTool(const SavedItemsScreen());
        return;
      case 'diagnostics':
        await _pushTool(const DiagnosticsScreen());
        return;
      case 'settings':
        _leaveToMainNavigation(7);
        return;
      case 'arena':
        await _pushTool(const ArenaHubScreen());
        return;
      case 'game_journey':
        await _pushTool(const GameJourneyScreen());
        return;
      case 'family_challenge':
        await _pushTool(const FamilyChallengeScreen());
        return;
      case 'events_missions':
        await _pushTool(const EventsMissionsScreen());
        return;
      case 'hasanat_store':
        await _pushTool(const HasanatStoreScreen());
        return;
      case 'prayer_stats':
        await _pushTool(const PrayerStatsScreen());
        return;
      case 'backup':
        await _pushTool(const BackupScreen());
        return;
      case 'privacy':
        await _pushTool(const PrivacyDataScreen());
        return;
      case 'about_me':
        await _pushTool(const AboutMeScreen());
        return;
      case 'millionaire':
        await _pushTool(
            const ArenaHubScreen(initialGameId: 'islamic_millionaire'));
        return;
    }
  }

  Future<void> _pushTool(Widget page) => Navigator.of(context).push<void>(
        MaterialPageRoute<void>(builder: (_) => page),
      );

  void _leaveToMainNavigation(int pageIndex) {
    if (Navigator.of(context).canPop()) Navigator.of(context).pop();
    FirdawsNavBridge.jumpTo(pageIndex);
  }

  Future<void> _confirmSafeSourceOpen(UnifiedSearchResult result) async {
    final isDhikr = result.source == UnifiedSearchSource.adhkar;
    final openSource = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text(result.title),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 340),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(result.location,
                      style: Theme.of(dialogContext).textTheme.labelLarge),
                  const SizedBox(height: 12),
                  if (result.fullText?.isNotEmpty == true)
                    SelectableText(
                      result.fullText!,
                      textDirection: TextDirection.rtl,
                      textAlign: TextAlign.right,
                    )
                  else
                    Text(result.snippet,
                        textDirection: TextDirection.rtl,
                        textAlign: TextAlign.right),
                  const SizedBox(height: 14),
                  Text(
                    isDhikr
                        ? 'تُفتح قائمة الأذكار المصدرية دون تحديد ذكر بعينه؛ لا تتوفر في واجهتها الحالية وصلة اختيار مباشرة.'
                        : 'تُفتح قائمة الكتب المصدرية دون تحديد كتاب أو فصل؛ لا تتوفر في واجهتها الحالية وصلة اختيار مباشرة.',
                    style: Theme.of(dialogContext).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('إغلاق'),
            ),
            FilledButton.icon(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              icon: Icon(isDhikr
                  ? Icons.auto_awesome_rounded
                  : Icons.library_books_rounded),
              label: Text(isDhikr ? 'فتح الأذكار' : 'فتح الكتب'),
            ),
          ],
        ),
      ),
    );
    if (openSource != true || !mounted) return;

    final accent = Theme.of(context).colorScheme.primary;
    if (isDhikr) {
      QuranAzkarSheet.showAzkarReader(context, accent);
      return;
    }

    final settings = context.read<SettingsProvider>();
    await Navigator.of(context).push<void>(MaterialPageRoute<void>(
      builder: (_) => IslamicBooksSheet(
        themeOption: IslamicTheme.getThemeOption(settings.selectedTheme),
        isNightMode: settings.isNightEffective,
      ),
    ));
  }
}

class _SearchResultCard extends StatelessWidget {
  final UnifiedSearchResult result;
  final String query;
  final VoidCallback onTap;

  const _SearchResultCard({
    super.key,
    required this.result,
    required this.query,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 12, 15),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: 7,
                runSpacing: 7,
                children: [
                  _MetadataTag(
                    icon: _sourceIcon(result.source),
                    label: result.source.label,
                    color: scheme.primary,
                  ),
                  _MetadataTag(
                    icon: Icons.place_outlined,
                    label: result.location,
                    color: scheme.secondary,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        children: _highlightSpans(
                          result.title,
                          query,
                          scheme.primary,
                        ),
                      ),
                      textDirection: TextDirection.rtl,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Icon(Icons.arrow_back_rounded,
                      size: 19, color: scheme.onSurfaceVariant),
                ],
              ),
              const SizedBox(height: 7),
              Text.rich(
                TextSpan(
                  children: _highlightSpans(
                    result.snippet,
                    query,
                    scheme.primary,
                  ),
                ),
                maxLines: 4,
                overflow: TextOverflow.ellipsis,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.right,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      height: 1.7,
                      color: scheme.onSurfaceVariant,
                    ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  IconData _sourceIcon(UnifiedSearchSource source) => switch (source) {
        UnifiedSearchSource.quran => Icons.menu_book_outlined,
        UnifiedSearchSource.adhkar => Icons.auto_awesome_outlined,
        UnifiedSearchSource.hadith => Icons.format_quote_rounded,
        UnifiedSearchSource.story => Icons.auto_stories_outlined,
        UnifiedSearchSource.book => Icons.library_books_outlined,
        UnifiedSearchSource.settings => Icons.tune_rounded,
        UnifiedSearchSource.tool => Icons.apps_rounded,
        UnifiedSearchSource.game => Icons.sports_esports_outlined,
      };

  List<TextSpan> _highlightSpans(String text, String rawQuery, Color accent) {
    final query = UnifiedSearchService.normalizeQuery(rawQuery);
    if (query.isEmpty || text.isEmpty) return [TextSpan(text: text)];
    final normalized = StringBuffer();
    final starts = <int>[];
    final ends = <int>[];
    var rawOffset = 0;
    var previousSpace = false;
    for (final rune in text.runes) {
      final rawCharacter = String.fromCharCode(rune);
      final normalizedCharacter = rawCharacter.trim().isEmpty
          ? ' '
          : UnifiedSearchService.normalizeQuery(rawCharacter);
      for (var i = 0; i < normalizedCharacter.length; i++) {
        final unit = normalizedCharacter[i];
        if (unit == ' ' && previousSpace) continue;
        normalized.write(unit);
        starts.add(rawOffset);
        ends.add(rawOffset + rawCharacter.length);
        previousSpace = unit == ' ';
      }
      rawOffset += rawCharacter.length;
    }
    final normalizedText = normalized.toString();
    final matchStart = normalizedText.indexOf(query);
    final matchEnd = matchStart + query.length - 1;
    if (matchStart < 0 || matchEnd >= starts.length) {
      return [TextSpan(text: text)];
    }
    final rawStart = starts[matchStart];
    final rawEnd = ends[matchEnd];
    final spans = <TextSpan>[];
    if (rawStart > 0) spans.add(TextSpan(text: text.substring(0, rawStart)));
    spans.add(TextSpan(
      text: text.substring(rawStart, rawEnd),
      style: TextStyle(
        backgroundColor: accent.withValues(alpha: .18),
        color: accent,
        fontWeight: FontWeight.w700,
      ),
    ));
    if (rawEnd < text.length) spans.add(TextSpan(text: text.substring(rawEnd)));
    return spans;
  }
}

class _MetadataTag extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color color;

  const _MetadataTag({
    required this.icon,
    required this.label,
    required this.color,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(maxWidth: 420),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .09),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: .24)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: color),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textDirection: TextDirection.rtl,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: color,
                    height: 1.25,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}

class _SearchMessage extends StatelessWidget {
  final IconData icon;
  final String title;
  final String message;
  final bool showProgress;
  final String? actionLabel;
  final VoidCallback? onAction;

  const _SearchMessage({
    super.key,
    required this.icon,
    required this.title,
    required this.message,
    this.showProgress = false,
    this.actionLabel,
    this.onAction,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxHeight < 180;
        final verticalPadding = compact ? 8.0 : 28.0;
        final minContentHeight = constraints.hasBoundedHeight
            ? (constraints.maxHeight - verticalPadding * 2)
                .clamp(0.0, double.infinity)
                .toDouble()
            : 0.0;

        return SingleChildScrollView(
          padding: EdgeInsets.symmetric(
            horizontal: 28,
            vertical: verticalPadding,
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: minContentHeight),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 480),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (showProgress)
                      SizedBox.square(
                        dimension: compact ? 24 : 40,
                        child: CircularProgressIndicator(
                          color: scheme.primary,
                          strokeWidth: compact ? 2 : 3,
                        ),
                      )
                    else
                      Icon(
                        icon,
                        size: compact ? 24 : 42,
                        color: scheme.primary,
                      ),
                    SizedBox(height: compact ? 4 : 14),
                    Text(
                      title,
                      textAlign: TextAlign.center,
                      style: (compact
                              ? Theme.of(context).textTheme.titleSmall
                              : Theme.of(context).textTheme.titleMedium)
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (!compact) ...[
                      const SizedBox(height: 7),
                      Text(
                        message,
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: scheme.onSurfaceVariant,
                              height: 1.55,
                            ),
                      ),
                    ],
                    if (actionLabel != null && onAction != null) ...[
                      SizedBox(height: compact ? 8 : 14),
                      OutlinedButton.icon(
                        onPressed: onAction,
                        icon: const Icon(Icons.refresh_rounded),
                        label: Text(actionLabel!),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
