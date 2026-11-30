import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../models/arena_game_models.dart';
import '../providers/family_challenge_provider.dart';
import '../providers/game_journey_provider.dart';
import '../widgets/calm_ui.dart';
import 'arena_game_play_screen.dart';

class GameJourneyScreen extends StatelessWidget {
  const GameJourneyScreen({super.key});

  void _openStage(
    BuildContext context,
    GameJourneyStage stage, {
    ArenaPlayMode mode = ArenaPlayMode.vsVirtualRival,
  }) {
    String? rivalId;
    if (mode == ArenaPlayMode.familyChallenge) {
      try {
        rivalId = context.read<FamilyChallengeProvider>().selectedRivalId;
      } catch (_) {
        // The game screen falls back to its built-in rival if family state is
        // unavailable in a standalone preview or an older test harness.
      }
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ArenaGamePlayScreen(
          game: stage.game,
          initialPlayMode: mode,
          initialFamilyRivalId: rivalId,
        ),
      ),
    );
  }

  Future<void> _copyWeeklyInvite(
      BuildContext context, GameJourneyProvider journey) async {
    final questSummary = GameJourneyProvider.weeklyQuests
        .map((quest) => '• ${quest.title}: ${quest.description}')
        .join('\n');
    final invite = 'تحدّي ألعاب الفردوس لهذا الأسبوع\n'
        '${journey.seasonName} • الأسبوع ${journey.weekKey}\n'
        '$questSummary\n'
        'تحدٍّ اختياري للتعلّم والمرح؛ لا توجد سلسلة أيام ولا ترتيب عام.';
    await Clipboard.setData(ClipboardData(text: invite));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
          content: Text('نُسخت الدعوة. شاركها بنفسك من التطبيق الذي تختاره.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final journey = context.watch<GameJourneyProvider>();
    final family = context.watch<FamilyChallengeProvider>();
    if (!journey.isInitialized) {
      return const CalmPage(
        title: 'رحلة ألعاب الفردوس',
        subtitle: 'تجربة اختيارية من الألعاب الموجودة في التطبيق.',
        child: Center(child: CircularProgressIndicator()),
      );
    }

    final nextStage = journey.nextStage;
    final equipped = journey.emblemIcon(journey.equippedEmblemId);
    final seasonColor = _seasonColor(journey.seasonIndex);

    return CalmPage(
      title: 'رحلة ألعاب الفردوس',
      subtitle:
          'مراحل اختيارية للتعلّم والمرح، من غير نقاط أو منافسة على العبادة.',
      actions: [
        IconButton(
          tooltip: 'نسخ دعوة تحدي الأسبوع',
          onPressed: () => _copyWeeklyInvite(context, journey),
          icon: const Icon(Icons.ios_share_rounded),
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _SeasonHero(
            seasonName: journey.seasonName,
            weekKey: journey.weekKey,
            stageCount: journey.completedJourneyStages,
            totalStages: journey.totalJourneyStages,
            emblemGlyph: equipped.glyph,
            emblemTitle: journey.emblemTitle(journey.equippedEmblemId),
            accent: seasonColor,
          ),
          const SizedBox(height: 22),
          const _SectionHeading(
            title: 'محطات الرحلة',
            subtitle:
                'العب لعبة كل محطة مرة واحدة لفتح التالية. لا يلزم الفوز.',
            icon: Icons.route_rounded,
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < GameJourneyProvider.stages.length; i++) ...[
            _StageCard(
              stage: GameJourneyProvider.stages[i],
              index: i,
              completed: journey.completedStageIds
                  .contains(GameJourneyProvider.stages[i].id),
              unlocked: journey.isStageUnlocked(
                GameJourneyProvider.stages[i],
              ),
              onPlay: () => _openStage(context, GameJourneyProvider.stages[i]),
            ),
            if (i < GameJourneyProvider.stages.length - 1)
              const SizedBox(height: 9),
          ],
          const SizedBox(height: 22),
          const _SectionHeading(
            title: 'تحديات الأسبوع',
            subtitle:
                'تُحسب جولات الألعاب فقط. لا يلزم اللعب كل يوم، ولا تضيع مكافأتك عند الغياب.',
            icon: Icons.calendar_month_rounded,
          ),
          const SizedBox(height: 10),
          for (final quest in GameJourneyProvider.weeklyQuests) ...[
            _WeeklyQuestCard(
              quest: quest,
              progress: journey.questProgress(quest),
              claimed: journey.isQuestClaimed(quest),
              canClaim: journey.canClaimQuest(quest),
              onClaim: () => journey.claimWeeklyQuest(quest.id),
            ),
            const SizedBox(height: 9),
          ],
          _LocalStatsCard(journey: journey),
          const SizedBox(height: 22),
          const _SectionHeading(
            title: 'شاراتك',
            subtitle:
                'مقتنيات شكلية داخل الرحلة فقط؛ اختر الشارة التي تظهر لك.',
            icon: Icons.emoji_events_outlined,
          ),
          const SizedBox(height: 10),
          _EmblemCollection(journey: journey),
          const SizedBox(height: 22),
          _FamilyPlayCard(
            rivalName: family.selectedRival.name,
            onPlay: nextStage == null
                ? () => _openStage(
                      context,
                      GameJourneyProvider.stages.first,
                      mode: ArenaPlayMode.familyChallenge,
                    )
                : () => _openStage(
                      context,
                      nextStage,
                      mode: ArenaPlayMode.familyChallenge,
                    ),
          ),
          const SizedBox(height: 16),
          _PrivacyNote(
            persistenceUnavailable: journey.persistenceUnavailable,
          ),
          const SizedBox(height: 10),
          OutlinedButton.icon(
            onPressed: () => _copyWeeklyInvite(context, journey),
            icon: const Icon(Icons.content_copy_rounded),
            label: const Text('نسخ دعوة الأسبوع لمشاركتها اختيارياً'),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }

  Color _seasonColor(int index) {
    return const [
      Color(0xFF2E7D66),
      Color(0xFF436C91),
      Color(0xFF9A7042),
      Color(0xFF746197),
    ][index];
  }
}

class _SeasonHero extends StatelessWidget {
  final String seasonName;
  final String weekKey;
  final int stageCount;
  final int totalStages;
  final String emblemGlyph;
  final String emblemTitle;
  final Color accent;

  const _SeasonHero({
    required this.seasonName,
    required this.weekKey,
    required this.stageCount,
    required this.totalStages,
    required this.emblemGlyph,
    required this.emblemTitle,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final progress = totalStages == 0 ? 0.0 : stageCount / totalStages;
    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(28),
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [
            accent,
            accent.withValues(alpha: .72),
            theme.colorScheme.surface
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: .55)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _HeroBadge(icon: Icons.auto_awesome_rounded, label: seasonName),
              _HeroBadge(icon: Icons.calendar_today_rounded, label: weekKey),
            ],
          ),
          const SizedBox(height: 18),
          Text(
            'كل محطة تجربة جديدة',
            style: theme.textTheme.headlineSmall?.copyWith(
              color: Colors.white,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'خمسة محركات ألعاب مختلفة. تقدّمك محفوظ على جهازك، والعودة بعد أي استراحة عادية.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: Colors.white.withValues(alpha: .94),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 18),
          Semantics(
            label: 'اكتملت $stageCount من $totalStages محطات',
            child: ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 10,
                backgroundColor: Colors.white.withValues(alpha: .28),
                valueColor: const AlwaysStoppedAnimation<Color>(Colors.white),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                '$stageCount من $totalStages محطات',
                softWrap: true,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '$emblemGlyph  $emblemTitle',
                softWrap: true,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _HeroBadge extends StatelessWidget {
  final IconData icon;
  final String label;
  const _HeroBadge({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: .18),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: Colors.white),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
              ),
            ),
          ],
        ),
      );
}

class _SectionHeading extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  const _SectionHeading({
    required this.title,
    required this.subtitle,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) => Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 3),
                Text(
                  subtitle,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                        height: 1.45,
                      ),
                ),
              ],
            ),
          ),
        ],
      );
}

class _StageCard extends StatelessWidget {
  final GameJourneyStage stage;
  final int index;
  final bool completed;
  final bool unlocked;
  final VoidCallback onPlay;

  const _StageCard({
    required this.stage,
    required this.index,
    required this.completed,
    required this.unlocked,
    required this.onPlay,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final game = stage.game;
    final available = completed || unlocked;
    return Semantics(
      container: true,
      label:
          'المحطة ${index + 1}: ${stage.title}. ${completed ? 'مكتملة' : available ? 'متاحة' : 'مقفلة'}',
      child: Card(
        elevation: 0,
        color: scheme.surface.withValues(alpha: available ? .93 : .65),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(
            color: completed
                ? scheme.primary.withValues(alpha: .62)
                : scheme.outlineVariant.withValues(alpha: .72),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(15),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: completed
                      ? scheme.primaryContainer
                      : scheme.surfaceContainerHighest,
                ),
                child: Text(
                  completed
                      ? '✓'
                      : available
                          ? '${index + 1}'
                          : '•',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color:
                        completed ? scheme.onPrimaryContainer : scheme.primary,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(stage.title,
                        style: theme.textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text(stage.guidance,
                        style:
                            theme.textTheme.bodySmall?.copyWith(height: 1.45)),
                    const SizedBox(height: 7),
                    Wrap(
                      spacing: 7,
                      runSpacing: 5,
                      children: [
                        _SmallTag(
                            icon: game.engineType.icon,
                            label: game.engineType.arabicLabel),
                        _SmallTag(
                            icon: Icons.sports_esports_outlined,
                            label: game.title),
                      ],
                    ),
                    if (available) ...[
                      const SizedBox(height: 10),
                      FilledButton.tonalIcon(
                        onPressed: onPlay,
                        icon: Icon(completed
                            ? Icons.replay_rounded
                            : Icons.play_arrow_rounded),
                        label:
                            Text(completed ? 'العبها مرة أخرى' : 'ابدأ المحطة'),
                      ),
                    ] else ...[
                      const SizedBox(height: 8),
                      Text(
                        'تُفتح بعد إكمال المحطة السابقة',
                        style: theme.textTheme.labelSmall
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SmallTag extends StatelessWidget {
  final IconData icon;
  final String label;
  const _SmallTag({required this.icon, required this.label});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: Theme.of(context)
              .colorScheme
              .secondaryContainer
              .withValues(alpha: .7),
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14),
            const SizedBox(width: 4),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
          ],
        ),
      );
}

class _WeeklyQuestCard extends StatelessWidget {
  final GameJourneyQuest quest;
  final int progress;
  final bool claimed;
  final bool canClaim;
  final Future<bool> Function() onClaim;

  const _WeeklyQuestCard({
    required this.quest,
    required this.progress,
    required this.claimed,
    required this.canClaim,
    required this.onClaim,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final value = (progress / quest.target).clamp(0.0, 1.0);
    return Card(
      elevation: 0,
      color: theme.colorScheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: theme.colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.flag_outlined, color: theme.colorScheme.primary),
                const SizedBox(width: 9),
                Expanded(
                  child: Text(quest.title,
                      style: theme.textTheme.titleSmall
                          ?.copyWith(fontWeight: FontWeight.w800)),
                ),
                Text('$progress / ${quest.target}',
                    style: theme.textTheme.labelLarge),
              ],
            ),
            const SizedBox(height: 5),
            Text(quest.description,
                style: theme.textTheme.bodySmall?.copyWith(height: 1.4)),
            const SizedBox(height: 11),
            Semantics(
              label: 'تقدم ${quest.title}: ${(value * 100).round()} بالمئة',
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(value: value, minHeight: 7),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'المكافأة: ${quest.emblemName}',
                    style: theme.textTheme.labelMedium
                        ?.copyWith(color: theme.colorScheme.primary),
                  ),
                ),
                if (claimed)
                  const Chip(
                      label: Text('تم الفتح'),
                      avatar: Icon(Icons.check_circle_outline, size: 18))
                else if (canClaim)
                  FilledButton.tonal(
                    onPressed: () => onClaim(),
                    child: const Text('افتح الشارة'),
                  )
                else
                  const Icon(Icons.lock_outline_rounded, size: 19),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _LocalStatsCard extends StatelessWidget {
  final GameJourneyProvider journey;
  const _LocalStatsCard({required this.journey});

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        color: Theme.of(context).colorScheme.surfaceContainerLow,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              const Icon(Icons.insights_rounded),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'هذا الأسبوع: ${journey.weeklyCompletedRounds} جولات، ${journey.weeklyDifferentGames} ألعاب، ${journey.weeklyDifferentEngines} محركات مختلفة.',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(height: 1.4),
                ),
              ),
            ],
          ),
        ),
      );
}

class _EmblemCollection extends StatelessWidget {
  final GameJourneyProvider journey;
  const _EmblemCollection({required this.journey});

  @override
  Widget build(BuildContext context) {
    final ids = journey.unlockedEmblemIds.toList()..sort();
    return Card(
      elevation: 0,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final id in ids)
              ChoiceChip(
                avatar: Text(journey.emblemIcon(id).glyph),
                label: Text(journey.emblemTitle(id)),
                selected: journey.equippedEmblemId == id,
                onSelected: (_) => journey.equipEmblem(id),
              ),
          ],
        ),
      ),
    );
  }
}

class _FamilyPlayCard extends StatelessWidget {
  final String rivalName;
  final VoidCallback onPlay;
  const _FamilyPlayCard({required this.rivalName, required this.onPlay});

  @override
  Widget build(BuildContext context) => Card(
        elevation: 0,
        color: Theme.of(context)
            .colorScheme
            .primaryContainer
            .withValues(alpha: .55),
        child: Padding(
          padding: const EdgeInsets.all(17),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'الصحبة اختيارية',
                style: Theme.of(context)
                    .textTheme
                    .titleMedium
                    ?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 5),
              Text(
                'تحدٍّ عائلي محلي ضد $rivalName، أو شارك الدعوة بنفسك. لا يوجد لعب مباشر أو ترتيب عام.',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(height: 1.45),
              ),
              const SizedBox(height: 10),
              FilledButton.icon(
                onPressed: onPlay,
                icon: const Icon(Icons.people_alt_outlined),
                label: const Text('ابدأ تحدياً عائلياً اختيارياً'),
              ),
            ],
          ),
        ),
      );
}

class _PrivacyNote extends StatelessWidget {
  final bool persistenceUnavailable;
  const _PrivacyNote({required this.persistenceUnavailable});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surfaceContainerLow,
          borderRadius: BorderRadius.circular(18),
          border:
              Border.all(color: Theme.of(context).colorScheme.outlineVariant),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(persistenceUnavailable
                ? Icons.warning_amber_rounded
                : Icons.lock_outline_rounded),
            const SizedBox(width: 9),
            Expanded(
              child: Text(
                persistenceUnavailable
                    ? 'تعذّر الوصول الآمن إلى حفظ الرحلة. تقدم الجلسة الحالية قد لا يُحفظ على الجهاز؛ لن تُرسل بياناتك إلى خادم ولن تُشارك تلقائياً.'
                    : 'تقدم الرحلة والإحصاءات تُحفظ محلياً على هذا الجهاز. لا تُرسل إلى خادم ولا تُشارك تلقائياً. زر نسخ الدعوة ينقل نصاً عاماً إلى الحافظة فقط بعد اختيارك، من دون اسمك أو سجلّك.',
                style: Theme.of(context)
                    .textTheme
                    .bodySmall
                    ?.copyWith(height: 1.5),
              ),
            ),
          ],
        ),
      );
}
