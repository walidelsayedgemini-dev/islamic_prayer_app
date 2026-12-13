import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/arena_game_models.dart';
import '../models/arena_games_catalog.dart';
import '../models/events_missions_catalog.dart';
import '../providers/data_saver_provider.dart';
import '../providers/hasanat_provider.dart';
import '../services/arena_library_store.dart';
import '../widgets/calm_ui.dart';
import '../widgets/games/gfx/arena_4k_stage_compositor.dart';
import '../widgets/paradise_ui.dart';
import 'arena_game_play_screen.dart';
import 'events_missions_screen.dart';
import 'family_challenge_screen.dart';
import 'hasanat_store_screen.dart';
import 'millionaire_quiz_screen.dart';

class ArenaHubScreen extends StatefulWidget {
  final ArenaPlayMode initialPlayMode;
  final String? initialFamilyRivalId;
  final String? initialGameId;

  const ArenaHubScreen({
    super.key,
    this.initialPlayMode = ArenaPlayMode.vsVirtualRival,
    this.initialFamilyRivalId,
    this.initialGameId,
  });

  @override
  State<ArenaHubScreen> createState() => _ArenaHubScreenState();
}

class _ArenaHubScreenState extends State<ArenaHubScreen> {
  static const _initialVisibleGameCount = 4;
  final TextEditingController _searchCtrl = TextEditingController();
  String _searchQuery = '';
  String _selectedCategory = 'الكل';
  ArenaEngineType? _selectedEngine;
  bool _showAllGames = false;
  bool _showFavoritesOnly = false;
  bool _initialGameOpened = false;
  late ArenaPlayMode _preferredMode;
  final ArenaLibraryStore _libraryStore = ArenaLibraryStore();
  late final Future<void> _libraryReadyFuture;
  Set<String> _favoriteIds = const {};
  List<String> _recentIds = const [];
  late final List<ArenaEngineType> _featuredEngineTypes = ArenaGamesCatalog
      .featuredGames
      .map((destination) => destination.definition?.engineType)
      .whereType<ArenaEngineType>()
      .toSet()
      .toList(growable: false);

  @override
  void initState() {
    super.initState();
    _preferredMode = widget.initialPlayMode;
    _libraryReadyFuture = _loadLibrary();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _openInitialGame();
    });
  }

  Future<void> _openInitialGame() async {
    final gameId = widget.initialGameId;
    if (gameId == null || _initialGameOpened) return;
    await _libraryReadyFuture;
    if (!mounted || _initialGameOpened) return;
    ArenaFeaturedGame? destination;
    for (final candidate in ArenaGamesCatalog.featuredGames) {
      if (candidate.id == gameId) {
        destination = candidate;
        break;
      }
    }
    if (destination == null) {
      for (final game in ArenaGamesCatalog.allGames) {
        if (game.id == gameId) {
          destination = ArenaFeaturedGame.fromDefinition(game);
          break;
        }
      }
    }
    if (destination == null) return;
    _initialGameOpened = true;
    _openFeaturedGame(destination);
  }

  Future<void> _loadLibrary() async {
    await _libraryStore.init(
      validIds:
          ArenaGamesCatalog.featuredGames.map((destination) => destination.id),
    );
    if (!mounted) return;
    setState(() {
      _favoriteIds = _libraryStore.favoriteIds;
      _recentIds = _libraryStore.recentIds;
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  String _normalizeDigits(String value) => value
      .replaceAll('٠', '0')
      .replaceAll('١', '1')
      .replaceAll('٢', '2')
      .replaceAll('٣', '3')
      .replaceAll('٤', '4')
      .replaceAll('٥', '5')
      .replaceAll('٦', '6')
      .replaceAll('٧', '7')
      .replaceAll('٨', '8')
      .replaceAll('٩', '9');

  List<ArenaFeaturedGame> get _filteredGames {
    final q = _normalizeDigits(_searchQuery.trim());
    return ArenaGamesCatalog.featuredGames.where((destination) {
      final game = destination.definition;
      if (_selectedCategory != 'الكل' &&
          destination.category != _selectedCategory) {
        return false;
      }
      if (_showFavoritesOnly && !_favoriteIds.contains(destination.id)) {
        return false;
      }
      if (_selectedEngine != null && game?.engineType != _selectedEngine) {
        return false;
      }
      if (q.isEmpty) return true;
      return destination.title.contains(q) ||
          destination.story.contains(q) ||
          destination.category.contains(q) ||
          (game != null &&
              (game.villain.name.contains(q) || '${game.number}' == q));
    }).toList();
  }

  List<ArenaFeaturedGame> get _visibleGames {
    final games = _filteredGames;
    if (_hasActiveFilters || _showAllGames) return games;
    return games.take(_initialVisibleGameCount).toList(growable: false);
  }

  void _openGame(ArenaGameDefinition game) {
    unawaited(_recordRecent(game.id));
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => ArenaGamePlayScreen(
          game: game,
          initialPlayMode: _preferredMode,
          initialFamilyRivalId: widget.initialFamilyRivalId,
        ),
      ),
    );
  }

  void _openRandomGame() {
    final games = _filteredGames.isEmpty
        ? ArenaGamesCatalog.featuredGames
        : _filteredGames;
    _openFeaturedGame(games[math.Random().nextInt(games.length)]);
  }

  void _openFeaturedGame(ArenaFeaturedGame destination) {
    final game = destination.definition;
    if (game != null) {
      _openGame(game);
    } else {
      unawaited(_recordRecent(destination.id));
      _openScreen(const MillionaireQuizScreen());
    }
  }

  void _openScreen(Widget screen) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => screen),
    );
  }

  void _clearFilters() {
    setState(() {
      _searchQuery = '';
      _searchCtrl.clear();
      _selectedCategory = 'الكل';
      _selectedEngine = null;
      _showFavoritesOnly = false;
      _showAllGames = true;
    });
  }

  Future<void> _recordRecent(String id) async {
    await _libraryReadyFuture;
    final recentIds = await _libraryStore.recordRecent(id);
    if (!mounted) return;
    setState(() => _recentIds = recentIds);
  }

  Future<void> _toggleFavorite(String id) async {
    await _libraryReadyFuture;
    if (!mounted) return;
    await _libraryStore.toggleFavorite(id);
    if (!mounted) return;
    setState(() => _favoriteIds = _libraryStore.favoriteIds);
  }

  List<ArenaFeaturedGame> get _recentGames => [
        for (final id in _recentIds)
          ...ArenaGamesCatalog.featuredGames.where((game) => game.id == id),
      ];

  List<ArenaFeaturedGame> get _favoriteGames => ArenaGamesCatalog.featuredGames
      .where((destination) => _favoriteIds.contains(destination.id))
      .toList(growable: false);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final filteredGames = _filteredGames;
    final games = _visibleGames;
    final categories = [
      'الكل',
      ...ArenaGamesCatalog.featuredGames.map((game) => game.category).toSet(),
    ];
    HasanatProvider? hasanat;
    try {
      hasanat = Provider.of<HasanatProvider>(context);
    } catch (_) {
      // The hub remains usable in contexts where the optional provider is absent.
    }

    return CalmPage(
      title: 'صالة التحدّي',
      scroll: false,
      actions: [
        IconButton(
          tooltip: 'رجوع',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back_rounded),
        ),
      ],
      child: CustomScrollView(
        key: const ValueKey('arena-hub-scroll-view'),
        slivers: [
          SliverToBoxAdapter(
            child: ParadiseHero(
              title: 'اختر بوابتك إلى التحدّي',
              subtitle:
                  'تصفّح الألعاب المختارة، حدّد طريقتك، ثم ابدأ التجربة التي تناسبك.',
              imageAsset: Arena4KStageAssets.backdropForGame(
                ArenaGamesCatalog.byId('game_06'),
              ),
              minHeight: 260,
              footer: Wrap(
                spacing: 12,
                runSpacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: _openRandomGame,
                    icon: const Icon(Icons.play_arrow_rounded),
                    label: const Text('ابدأ لعبة عشوائية'),
                    style: FilledButton.styleFrom(
                      backgroundColor: const Color(0xFFF3E7C7),
                      foregroundColor: const Color(0xFF18382D),
                      minimumSize: const Size(48, 48),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 13,
                      ),
                    ),
                  ),
                  _HeroFact(
                    icon: Icons.sports_esports_outlined,
                    label:
                        '${ArenaGamesCatalog.featuredGames.length} ألعاب مختارة',
                  ),
                  _HeroFact(
                    icon: Icons.view_module_outlined,
                    label: '${_featuredEngineTypes.length} محركات مختارة',
                  ),
                ],
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 22)),
          SliverToBoxAdapter(child: _buildOverview(context)),
          const SliverToBoxAdapter(child: SizedBox(height: 26)),
          SliverToBoxAdapter(child: _buildQuickLinks(context)),
          if (hasanat?.activeEvent != null) ...[
            const SliverToBoxAdapter(child: SizedBox(height: 25)),
            SliverToBoxAdapter(
              child: _buildActiveEvent(context, hasanat!.activeEvent!),
            ),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 26)),
          SliverToBoxAdapter(child: _buildModePicker(context)),
          const SliverToBoxAdapter(child: SizedBox(height: 26)),
          SliverToBoxAdapter(
              child: _buildSearchAndFilters(context, categories)),
          if (_recentGames.isNotEmpty) ...[
            const SliverToBoxAdapter(child: SizedBox(height: 20)),
            SliverToBoxAdapter(child: _buildRecentSection(context)),
          ],
          const SliverToBoxAdapter(child: SizedBox(height: 24)),
          SliverToBoxAdapter(
            child: ParadiseSection(
              title:
                  _showFavoritesOnly ? 'الألعاب المفضلة' : 'الألعاب المختارة',
              action: TextButton.icon(
                onPressed: _openRandomGame,
                icon: const Icon(Icons.shuffle_rounded, size: 19),
                label: const Text('جرّب عشوائيًا'),
                style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _ResultCount(count: games.length),
                  if (!_hasActiveFilters &&
                      ArenaGamesCatalog.featuredGames.length >
                          _initialVisibleGameCount)
                    TextButton.icon(
                      key: const ValueKey('arena-games-expansion-toggle'),
                      onPressed: () =>
                          setState(() => _showAllGames = !_showAllGames),
                      icon: Icon(
                        _showAllGames
                            ? Icons.expand_less_rounded
                            : Icons.expand_more_rounded,
                        size: 19,
                      ),
                      label: Text(
                        _showAllGames
                            ? 'إخفاء بقية المختارات'
                            : 'عرض بقية المختارات (${filteredGames.length - games.length})',
                      ),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(44, 44),
                      ),
                    ),
                  if (_hasActiveFilters)
                    TextButton.icon(
                      onPressed: _clearFilters,
                      icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                      label: const Text('إظهار التجارب الست المختارة'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(44, 44),
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SliverToBoxAdapter(child: SizedBox(height: 14)),
          if (games.isEmpty)
            SliverToBoxAdapter(child: _buildEmptyResults(context))
          else
            _buildGameRowsSliver(games),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.only(top: 18),
              child: Text(
                'نقاط التقدم داخل التطبيق مخصّصة للعب فقط، ولا تمثل أجراً أو استحقاقاً دينياً.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildGameRowsSliver(List<ArenaFeaturedGame> games) {
    return SliverLayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.crossAxisExtent;
        final columns = width >= 920 ? 3 : (width >= 600 ? 2 : 1);
        const gap = 16.0;
        final rowCount = (games.length + columns - 1) ~/ columns;
        return SliverList.builder(
          itemCount: rowCount,
          itemBuilder: (context, rowIndex) {
            final firstGameIndex = rowIndex * columns;
            final rowGames = games
                .skip(firstGameIndex)
                .take(columns)
                .toList(growable: false);
            return Padding(
              key: ValueKey('arena-game-row-$rowIndex'),
              padding: EdgeInsets.only(
                bottom: rowIndex == rowCount - 1 ? 0 : gap,
              ),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (var column = 0; column < columns; column++) ...[
                      if (column > 0) const SizedBox(width: gap),
                      Expanded(
                        child: column < rowGames.length
                            ? _buildFeaturedGameCard(context, rowGames[column])
                            : const SizedBox.shrink(),
                      ),
                    ],
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  bool get _hasActiveFilters =>
      _searchQuery.trim().isNotEmpty ||
      _selectedCategory != 'الكل' ||
      _selectedEngine != null ||
      _showFavoritesOnly;

  Widget _buildRecentSection(BuildContext context) {
    final recentGames = _recentGames;
    return ParadiseSection(
      title: 'آخر الألعاب',
      child: LayoutBuilder(
        builder: (context, constraints) {
          final columns = constraints.maxWidth >= 860
              ? 3
              : (constraints.maxWidth >= 560 ? 2 : 1);
          const gap = 12.0;
          final tileWidth =
              (constraints.maxWidth - gap * (columns - 1)) / columns;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final destination in recentGames)
                SizedBox(
                  width: tileWidth,
                  child: _buildRecentGameCard(context, destination),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildRecentGameCard(
    BuildContext context,
    ArenaFeaturedGame destination,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(18),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openFeaturedGame(destination),
        child: Container(
          constraints: const BoxConstraints(minHeight: 86),
          padding: const EdgeInsetsDirectional.fromSTEB(12, 11, 8, 11),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            border: Border.all(color: scheme.outlineVariant.withOpacity(.76)),
          ),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  destination.definition?.engineType.icon ??
                      Icons.quiz_outlined,
                  color: scheme.onPrimaryContainer,
                  size: 21,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      destination.title,
                      softWrap: true,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      destination.category,
                      softWrap: true,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                key: ValueKey('arena-recent-favorite-${destination.id}'),
                tooltip: _favoriteIds.contains(destination.id)
                    ? 'إزالة من المفضلة'
                    : 'إضافة إلى المفضلة',
                onPressed: () => _toggleFavorite(destination.id),
                icon: Icon(
                  _favoriteIds.contains(destination.id)
                      ? Icons.favorite_rounded
                      : Icons.favorite_border_rounded,
                  color: _favoriteIds.contains(destination.id)
                      ? scheme.error
                      : scheme.primary,
                ),
              ),
              Icon(Icons.arrow_back_ios_new_rounded,
                  size: 15, color: scheme.primary),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOverview(BuildContext context) {
    final modes = _modeLabels;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final columns = width >= 740 ? 3 : 2;
        const gap = 12.0;
        final tileWidth = (width - gap * (columns - 1)) / columns;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            SizedBox(
              width: tileWidth,
              child: ParadiseMetric(
                value: '${ArenaGamesCatalog.featuredGames.length}',
                label: 'تجارب مختارة في الصالة',
                icon: Icons.sports_esports_outlined,
              ),
            ),
            SizedBox(
              width: tileWidth,
              child: ParadiseMetric(
                value: '${_featuredEngineTypes.length}',
                label: 'محركات في الألعاب المختارة',
                icon: Icons.hub_outlined,
              ),
            ),
            SizedBox(
              width: tileWidth,
              child: ParadiseMetric(
                value: modes[_preferredMode] ?? 'اختر ما يناسبك',
                label: 'طريقة المشاركة',
                icon: Icons.people_alt_outlined,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildQuickLinks(BuildContext context) {
    final links = <_ArenaQuickLink>[
      _ArenaQuickLink(
        icon: Icons.quiz_outlined,
        label: 'مسابقة المليونير',
        onTap: () => _openScreen(const MillionaireQuizScreen()),
      ),
      _ArenaQuickLink(
        icon: Icons.people_outline_rounded,
        label: 'تحدي العائلة',
        onTap: () => _openScreen(const FamilyChallengeScreen()),
      ),
      _ArenaQuickLink(
        icon: Icons.storefront_outlined,
        label: 'متجر السكنات',
        onTap: () => _openScreen(const HasanatStoreScreen()),
      ),
      _ArenaQuickLink(
        icon: Icons.event_available_outlined,
        label: 'المهام والأحداث',
        onTap: () => _openScreen(const EventsMissionsScreen()),
      ),
    ];

    return ParadiseSection(
      title: 'مسارات أخرى في الصالة',
      child: LayoutBuilder(
        builder: (context, constraints) {
          const gap = 12.0;
          final columns = constraints.maxWidth >= 900 ? 4 : 2;
          final itemWidth =
              (constraints.maxWidth - gap * (columns - 1)) / columns;
          return Wrap(
            spacing: gap,
            runSpacing: gap,
            children: [
              for (final link in links)
                SizedBox(
                  width: itemWidth,
                  child: _QuickPortalCard(link: link),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildActiveEvent(BuildContext context, UnlockableGameEvent event) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(24),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openScreen(const EventsMissionsScreen()),
        child: Container(
          padding: const EdgeInsets.all(18),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: event.primaryColor.withOpacity(.48)),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 480;
              final icon = Container(
                width: 54,
                height: 54,
                decoration: BoxDecoration(
                  color: event.primaryColor.withOpacity(.12),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Icon(event.icon, color: event.primaryColor, size: 27),
              );
              final detail = Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'حدث متاح الآن',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: event.primaryColor,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      event.title,
                      softWrap: true,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.3,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      event.ruleDescription,
                      softWrap: true,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              );
              if (compact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [icon, const SizedBox(width: 13), detail],
                    ),
                    const SizedBox(height: 10),
                    const Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: Icon(Icons.arrow_back_rounded),
                    ),
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  icon,
                  const SizedBox(width: 15),
                  detail,
                  const SizedBox(width: 14),
                  const Icon(Icons.arrow_back_rounded),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildModePicker(BuildContext context) {
    final modes = <(ArenaPlayMode, String, String, IconData)>[
      (
        ArenaPlayMode.vsVirtualRival,
        'منافس افتراضي',
        'العب في مواجهة خصم من النظام.',
        Icons.smart_toy_outlined,
      ),
      (
        ArenaPlayMode.dualPlayerLocal,
        'لاعبان على الجهاز',
        'تشارك الجولة على الجهاز نفسه.',
        Icons.people_alt_outlined,
      ),
      (
        ArenaPlayMode.familyChallenge,
        'تحدي العائلة',
        'ادخل بنمط التحدي العائلي.',
        Icons.family_restroom_outlined,
      ),
    ];
    return ParadiseSection(
      title: 'كيف تفضّل اللعب؟',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'سيُطبّق اختيارك عند فتح أي لعبة من الصالة.',
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                  height: 1.5,
                ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 840
                  ? 3
                  : (constraints.maxWidth >= 560 ? 2 : 1);
              const gap = 12.0;
              final cardWidth =
                  (constraints.maxWidth - gap * (columns - 1)) / columns;
              return Wrap(
                spacing: gap,
                runSpacing: gap,
                children: [
                  for (final (mode, label, description, icon) in modes)
                    SizedBox(
                      width: cardWidth,
                      child: _ModeCard(
                        icon: icon,
                        title: label,
                        description: description,
                        selected: _preferredMode == mode,
                        onTap: () => setState(() => _preferredMode = mode),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Map<ArenaPlayMode, String> get _modeLabels => const {
        ArenaPlayMode.vsVirtualRival: 'منافس افتراضي',
        ArenaPlayMode.dualPlayerLocal: 'لاعبان على الجهاز',
        ArenaPlayMode.familyChallenge: 'تحدي العائلة',
      };

  Widget _buildSearchAndFilters(
    BuildContext context,
    List<String> categories,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return ParadiseSection(
      title: 'ابحث وحدد وجهتك',
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: scheme.outlineVariant.withOpacity(.78)),
          boxShadow: [
            BoxShadow(
              color: scheme.primary.withOpacity(.025),
              blurRadius: 13,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _searchCtrl,
              onChanged: (value) => setState(() => _searchQuery = value),
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'اسم التجربة أو قصتها أو الفئة أو رقم اللعبة',
                prefixIcon: const Icon(Icons.search_rounded),
                suffixIcon: _searchQuery.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'مسح البحث',
                        onPressed: () => setState(() {
                          _searchQuery = '';
                          _searchCtrl.clear();
                        }),
                        icon: const Icon(Icons.close_rounded),
                      ),
                isDense: true,
                filled: true,
                fillColor: scheme.surfaceContainerHighest,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(17),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsetsDirectional.fromSTEB(
                  16,
                  14,
                  16,
                  14,
                ),
              ),
            ),
            const SizedBox(height: 18),
            _FilterShelf(
              title: 'الفئة',
              description: 'استكشف الألعاب المختارة حسب نوع التجربة.',
              children: [
                for (final category in categories)
                  ParadiseChip(
                    label: category,
                    icon: category == 'الكل' ? Icons.apps_rounded : null,
                    selected: _selectedCategory == category,
                    onTap: () => setState(() => _selectedCategory = category),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            _FilterShelf(
              title: 'محرك اللعب',
              description: 'تصفّح محركات الألعاب المختارة.',
              children: [
                ParadiseChip(
                  label: 'كل المحركات',
                  icon: Icons.hub_outlined,
                  selected: _selectedEngine == null,
                  onTap: () => setState(() => _selectedEngine = null),
                ),
                for (final engine in _featuredEngineTypes)
                  ParadiseChip(
                    label: engine.arabicLabel,
                    icon: engine.icon,
                    selected: _selectedEngine == engine,
                    onTap: () => setState(() {
                      _selectedEngine =
                          _selectedEngine == engine ? null : engine;
                    }),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            _FilterShelf(
              title: 'مكتبتك',
              description: 'احتفظ بتجاربك المحببة وارجع إلى آخر ما فتحت.',
              children: [
                ParadiseChip(
                  label: 'كل الألعاب',
                  icon: Icons.apps_rounded,
                  selected: !_showFavoritesOnly,
                  onTap: () => setState(() => _showFavoritesOnly = false),
                ),
                ParadiseChip(
                  label: 'المفضلة (${_favoriteGames.length})',
                  icon: Icons.favorite_border_rounded,
                  selected: _showFavoritesOnly,
                  onTap: () => setState(() {
                    _showFavoritesOnly = true;
                    _showAllGames = true;
                  }),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyResults(BuildContext context) {
    final theme = Theme.of(context);
    final favoritesEmpty = _showFavoritesOnly && _favoriteGames.isEmpty;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 28),
      decoration: BoxDecoration(
        color: theme.colorScheme.surface,
        borderRadius: BorderRadius.circular(26),
        border: Border.all(color: theme.colorScheme.outlineVariant),
      ),
      child: Column(
        children: [
          CalmEmptyState(
            icon: favoritesEmpty
                ? Icons.favorite_border_rounded
                : Icons.travel_explore_rounded,
            title: favoritesEmpty
                ? 'لم تضف ألعابًا إلى المفضلة بعد'
                : 'لم نعثر على لعبة بهذا الوصف',
            subtitle: favoritesEmpty
                ? 'اضغط رمز القلب على أي بطاقة لتظهر هنا وتبقى محفوظة على جهازك.'
                : 'جرّب اسمًا آخر أو أعد ضبط الفئة ومحرك اللعب.',
          ),
          const SizedBox(height: 6),
          FilledButton.icon(
            onPressed: _clearFilters,
            icon: const Icon(Icons.restart_alt_rounded),
            label: Text(
              favoritesEmpty ? 'عرض كل الألعاب' : 'عرض التجارب الست المختارة',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFeaturedGameCard(
    BuildContext context,
    ArenaFeaturedGame destination,
  ) {
    final game = destination.definition;
    if (game != null) {
      return _buildGameCard(context, game, destination.id);
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final radius = BorderRadius.circular(20);
    return Material(
      color: scheme.surface,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openFeaturedGame(destination),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: scheme.outlineVariant.withOpacity(.76)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 1.82,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: AlignmentDirectional.topStart,
                          end: AlignmentDirectional.bottomEnd,
                          colors: [
                            Color(0xFF713F12),
                            Color(0xFFB7791F),
                            Color(0xFF18382D),
                          ],
                        ),
                      ),
                    ),
                    Center(
                      child: Icon(
                        Icons.quiz_outlined,
                        size: 62,
                        color: Colors.white.withOpacity(.9),
                      ),
                    ),
                    const PositionedDirectional(
                      top: 11,
                      start: 11,
                      child: _GameTag(
                        label: 'المليونير الإسلامي',
                        foreground: Color(0xFF17382D),
                        background: Color(0xFFF6EACD),
                        icon: Icons.workspace_premium_outlined,
                      ),
                    ),
                    _buildFavoriteButton(context, destination.id),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 15, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _GameTag(
                      label: destination.category,
                      foreground: scheme.onPrimaryContainer,
                      background: scheme.primaryContainer,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      destination.title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      destination.story,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () => _openFeaturedGame(destination),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('ابدأ مسابقة المليونير'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(44, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildGameCard(
    BuildContext context,
    ArenaGameDefinition game,
    String destinationId,
  ) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final coverAsset = Arena4KStageAssets.backdropForGame(game);
    final radius = BorderRadius.circular(20);
    return Material(
      color: scheme.surface,
      borderRadius: radius,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openGame(game),
        child: Container(
          decoration: BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: scheme.outlineVariant.withOpacity(.76)),
            boxShadow: [
              BoxShadow(
                color: scheme.primary.withOpacity(.03),
                blurRadius: 13,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 1.82,
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _buildSceneImage(context, coverAsset, game),
                    const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0x48061916),
                            Colors.transparent,
                            Color(0x99061916),
                          ],
                          stops: [0, .48, 1],
                        ),
                      ),
                    ),
                    PositionedDirectional(
                      top: 11,
                      start: 11,
                      child: _GameTag(
                        label: 'اللعبة ${game.number}',
                        foreground: const Color(0xFF17382D),
                        background: const Color(0xFFF6EACD),
                        icon: Icons.flag_outlined,
                      ),
                    ),
                    _buildFavoriteButton(context, destinationId),
                    PositionedDirectional(
                      bottom: 12,
                      start: 13,
                      end: 13,
                      child: Text(
                        'عالم الجولة',
                        textAlign: TextAlign.start,
                        style: theme.textTheme.labelLarge?.copyWith(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          shadows: const [
                            Shadow(color: Colors.black87, blurRadius: 8),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(16, 15, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 7,
                      runSpacing: 7,
                      children: [
                        _GameTag(
                          label: game.category,
                          foreground: scheme.onPrimaryContainer,
                          background: scheme.primaryContainer,
                        ),
                        _GameTag(
                          label: game.engineType.arabicLabel,
                          icon: game.engineType.icon,
                          foreground: scheme.onSurfaceVariant,
                          background: scheme.surfaceContainerHighest,
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      game.title,
                      softWrap: true,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                        height: 1.25,
                        color: scheme.onSurface,
                      ),
                    ),
                    const SizedBox(height: 7),
                    Text(
                      game.story,
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                      softWrap: true,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.5,
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton.icon(
                        onPressed: () => _openGame(game),
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: const Text('ابدأ هذه اللعبة'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size(44, 48),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 12,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFavoriteButton(BuildContext context, String destinationId) {
    final scheme = Theme.of(context).colorScheme;
    final selected = _favoriteIds.contains(destinationId);
    return PositionedDirectional(
      top: 7,
      end: 7,
      child: Material(
        color: scheme.surface.withOpacity(.92),
        shape: const CircleBorder(),
        child: IconButton(
          key: ValueKey('arena-favorite-$destinationId'),
          tooltip: selected ? 'إزالة من المفضلة' : 'إضافة إلى المفضلة',
          onPressed: () => _toggleFavorite(destinationId),
          icon: Icon(
            selected ? Icons.favorite_rounded : Icons.favorite_border_rounded,
            color: selected ? scheme.error : scheme.primary,
          ),
        ),
      ),
    );
  }

  Widget _buildSceneImage(
    BuildContext context,
    String path,
    ArenaGameDefinition game,
  ) {
    final scheme = Theme.of(context).colorScheme;
    final gradientFallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [
            game.themeGradient.first,
            game.themeGradient.last,
            scheme.primary,
          ],
        ),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.landscape_outlined, color: scheme.onPrimary, size: 30),
            const SizedBox(height: 5),
            Text(
              'مشهد ${game.title}',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: scheme.onPrimary,
                    fontWeight: FontWeight.w600,
                  ),
            ),
          ],
        ),
      ),
    );
    final fallback = Image.asset(
      Arena4KStageAssets.fallbackForGame(game),
      fit: BoxFit.cover,
      cacheWidth: 1000,
      errorBuilder: (_, __, ___) => gradientFallback,
    );
    final image = path.startsWith('/manus-storage/') &&
            !DataSaverProvider.isEnabledFor(context)
        ? Image.network(
            path,
            fit: BoxFit.cover,
            cacheWidth: 1000,
            errorBuilder: (_, __, ___) => fallback,
            loadingBuilder: (_, child, progress) => progress == null
                ? child
                : Stack(
                    fit: StackFit.expand,
                    children: [
                      fallback,
                      const Align(
                        alignment: Alignment.bottomCenter,
                        child: LinearProgressIndicator(minHeight: 2),
                      ),
                    ],
                  ),
          )
        : Image.asset(
            path,
            fit: BoxFit.cover,
            cacheWidth: 1000,
            errorBuilder: (_, __, ___) => fallback,
          );
    return Semantics(
      image: true,
      label: 'مشهد لعبة ${game.title}',
      child: ExcludeSemantics(child: image),
    );
  }
}

class _ArenaQuickLink {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _ArenaQuickLink({
    required this.icon,
    required this.label,
    required this.onTap,
  });
}

class _QuickPortalCard extends StatelessWidget {
  final _ArenaQuickLink link;

  const _QuickPortalCard({required this.link});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      color: scheme.surface,
      borderRadius: BorderRadius.circular(20),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: link.onTap,
        child: Container(
          constraints: const BoxConstraints(minHeight: 104),
          padding: const EdgeInsets.all(15),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: scheme.outlineVariant.withOpacity(.76)),
          ),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 200;
              final badge = Container(
                width: 46,
                height: 46,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: scheme.outlineVariant.withOpacity(.7),
                  ),
                ),
                child: Icon(link.icon, color: scheme.onPrimaryContainer),
              );
              final label = Text(
                link.label,
                softWrap: true,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  height: 1.35,
                ),
              );
              final arrow = Icon(
                Icons.arrow_forward_ios_rounded,
                size: 15,
                color: scheme.primary,
              );
              if (compact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        badge,
                        const Spacer(),
                        arrow,
                      ],
                    ),
                    const SizedBox(height: 12),
                    label,
                  ],
                );
              }
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  badge,
                  const SizedBox(width: 12),
                  Expanded(child: label),
                  const SizedBox(width: 5),
                  arrow,
                ],
              );
            },
          ),
        ),
      ),
    );
  }
}

class _HeroFact extends StatelessWidget {
  final IconData icon;
  final String label;

  const _HeroFact({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Colors.white.withOpacity(.38)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: const Color(0xFFE8D6A7), size: 18),
          const SizedBox(width: 7),
          Text(
            label,
            softWrap: true,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
          ),
        ],
      ),
    );
  }
}

class _ModeCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String description;
  final bool selected;
  final VoidCallback onTap;

  const _ModeCard({
    required this.icon,
    required this.title,
    required this.description,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final outline = selected ? scheme.primary : scheme.outlineVariant;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? scheme.primaryContainer : scheme.surface,
        borderRadius: BorderRadius.circular(20),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 112),
            padding: const EdgeInsets.all(15),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: selected
                    ? scheme.primary.withOpacity(.46)
                    : outline.withOpacity(.8),
                width: selected ? 1.5 : 1,
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: selected
                        ? scheme.primary
                        : scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Icon(
                    icon,
                    color: selected ? scheme.onPrimary : scheme.primary,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              softWrap: true,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                height: 1.3,
                              ),
                            ),
                          ),
                          if (selected) ...[
                            const SizedBox(width: 6),
                            Icon(Icons.check_circle_rounded,
                                size: 19, color: scheme.primary),
                          ],
                        ],
                      ),
                      const SizedBox(height: 5),
                      Text(
                        description,
                        softWrap: true,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FilterShelf extends StatelessWidget {
  final String title;
  final String description;
  final List<Widget> children;

  const _FilterShelf({
    required this.title,
    required this.description,
    required this.children,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          title,
          softWrap: true,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          description,
          softWrap: true,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
            height: 1.4,
          ),
        ),
        const SizedBox(height: 10),
        Wrap(spacing: 8, runSpacing: 8, children: children),
      ],
    );
  }
}

class _ResultCount extends StatelessWidget {
  final int count;

  const _ResultCount({required this.count});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      constraints: const BoxConstraints(minHeight: 42),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: scheme.outlineVariant.withOpacity(.72)),
      ),
      child: Text(
        '$count من ${ArenaGamesCatalog.featuredGames.length} تجارب مختارة',
        softWrap: true,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: scheme.onPrimaryContainer,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

class _GameTag extends StatelessWidget {
  final String label;
  final Color foreground;
  final Color background;
  final IconData? icon;

  const _GameTag({
    required this.label,
    required this.foreground,
    required this.background,
    this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      constraints: const BoxConstraints(minHeight: 30),
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: foreground.withOpacity(.12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 15, color: foreground),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              softWrap: true,
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: foreground,
                    fontWeight: FontWeight.w700,
                    height: 1.25,
                  ),
            ),
          ),
        ],
      ),
    );
  }
}
