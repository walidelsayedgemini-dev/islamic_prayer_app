import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/backgrounds_500_catalog.dart';
import '../models/islamic_audio_data.dart';
import '../providers/audio_player_provider.dart';
import '../screens/quran_reader_screen.dart';
import '../theme/islamic_theme.dart';
import 'audio_download_manager_sheet.dart';
import 'firdaws_modal_sheet.dart';
import 'firdaws_resilient_image.dart';

class PersistentAudioPlayerBar extends StatefulWidget {
  final ThemeOption themeOption;
  final bool isNightMode;
  final VoidCallback onOpenDrawer;

  const PersistentAudioPlayerBar({
    super.key,
    required this.themeOption,
    this.isNightMode = true,
    required this.onOpenDrawer,
  });

  @override
  State<PersistentAudioPlayerBar> createState() =>
      _PersistentAudioPlayerBarState();
}

class _PersistentAudioPlayerBarState extends State<PersistentAudioPlayerBar>
    with SingleTickerProviderStateMixin {
  late AnimationController _waveController;

  @override
  void initState() {
    super.initState();
    _waveController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();
  }

  @override
  void dispose() {
    _waveController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final player = Provider.of<AudioPlayerProvider>(context);
    if (player.currentAudioId == null) return const SizedBox.shrink();

    final palette = widget.themeOption.resolve(isNight: widget.isNightMode);
    final accent = palette.accentColor;
    final backdrop = Background500Catalog.forExtraSection(
      (player.currentSurahNumber ?? 6) + 2,
    );

    return Semantics(
      container: true,
      label: 'مشغل الصوت المصغر: ${player.currentTitle}',
      child: Container(
        margin: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: accent.withOpacity(0.5)),
          boxShadow: [
            BoxShadow(
              color: (palette.isDark ? Colors.black : palette.primaryColor)
                  .withOpacity(palette.isDark ? 0.48 : 0.14),
              blurRadius: 16,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(17),
          child: Stack(
            children: [
              Positioned.fill(
                child: Opacity(
                  opacity: palette.isDark ? 0.25 : 0.16,
                  child: FirdawsResilientImage.entry(backdrop),
                ),
              ),
              Positioned.fill(
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: palette.cardColor.withOpacity(
                      palette.isDark ? 0.9 : 0.92,
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(8, 6, 8, 6),
                child: Row(
                  children: [
                    Semantics(
                      button: true,
                      label: 'العودة إلى الشاشة السابقة',
                      child: InkWell(
                        onTap: widget.onOpenDrawer,
                        borderRadius: BorderRadius.circular(22),
                        child: Container(
                          width: 38,
                          height: 38,
                          decoration: BoxDecoration(
                            color: accent.withOpacity(0.16),
                            shape: BoxShape.circle,
                            border: Border.all(color: accent.withOpacity(0.55)),
                          ),
                          child: Center(
                            child: _buildEqualizer(player.isPlaying, accent),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 9),
                    Expanded(
                      child: Semantics(
                        button: true,
                        label: 'فتح تفاصيل الصوت ${player.currentTitle}',
                        child: InkWell(
                          onTap: () => _showAudioDetails(context),
                          borderRadius: BorderRadius.circular(12),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  player.currentTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: palette.textPrimary,
                                    fontSize: FirdawsType.label,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  player.currentSubTitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: palette.textSecondary,
                                    fontSize: FirdawsType.caption,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: player.isPlaying
                          ? 'إيقاف الصوت مؤقتًا'
                          : 'استئناف الصوت',
                      icon: player.isLoading
                          ? SizedBox(
                              width: 20,
                              height: 20,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.2,
                                color: accent,
                              ),
                            )
                          : Icon(
                              player.isPlaying
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              color: accent,
                              size: 26,
                            ),
                      onPressed: player.isLoading ? null : player.togglePlay,
                    ),
                    IconButton(
                      tooltip: 'فتح تفاصيل الصوت',
                      icon: Icon(Icons.tune_rounded, color: accent, size: 22),
                      onPressed: () => _showAudioDetails(context),
                    ),
                    IconButton(
                      tooltip: 'إيقاف وإغلاق',
                      icon: Icon(
                        Icons.close_rounded,
                        color: palette.textSecondary,
                        size: 21,
                      ),
                      onPressed: player.closePlayer,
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

  Future<void> _showAudioDetails(BuildContext context) async {
    final hostContext = context;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: Consumer<AudioPlayerProvider>(
          builder: (context, player, _) {
            final palette =
                widget.themeOption.resolve(isNight: widget.isNightMode);
            final accent = palette.accentColor;
            return FirdawsModalSheet(
              title: 'تفاصيل الصوت',
              subtitle: player.currentTitle,
              onClose: () => Navigator.of(sheetContext).pop(),
              child: _AudioDetailsBody(
                player: player,
                palette: palette,
                accent: accent,
                hostContext: hostContext,
                onCloseSheet: () => Navigator.of(sheetContext).pop(),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildEqualizer(bool isPlaying, Color color) {
    return AnimatedBuilder(
      animation: _waveController,
      builder: (context, _) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: List.generate(4, (index) {
            final phase = index * (math.pi / 2);
            final height = isPlaying
                ? 6.0 +
                    10.0 *
                        ((math.sin(_waveController.value * math.pi * 2 +
                                    phase) +
                                1.0) /
                            2.0)
                : 5.0;
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 1.2),
              width: 3.0,
              height: height,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(2),
              ),
            );
          }),
        );
      },
    );
  }
}

class _AudioDetailsBody extends StatelessWidget {
  final AudioPlayerProvider player;
  final ThemePalette palette;
  final Color accent;
  final BuildContext hostContext;
  final VoidCallback onCloseSheet;

  const _AudioDetailsBody({
    required this.player,
    required this.palette,
    required this.accent,
    required this.hostContext,
    required this.onCloseSheet,
  });

  @override
  Widget build(BuildContext context) {
    final surahNumber = player.currentSurahNumber;
    final canDownload = surahNumber != null && player.supportsOfflineDownload;
    final isDownloaded =
        surahNumber != null && player.isSurahOfflineReady(surahNumber);
    final cacheKey = surahNumber == null
        ? null
        : IslamicAudioLibrary.surahCacheKey(
            player.selectedReciter.id,
            surahNumber,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (player.errorMessage != null)
          _DetailsMessage(
            message: player.errorMessage!,
            color: Colors.redAccent,
            action: TextButton(
              onPressed: player.togglePlay,
              child: const Text('إعادة'),
            ),
          ),
        _readingControlSurface(
          child: Row(
            children: [
              Text(
                player.formatDuration(player.position),
                style: TextStyle(
                  color: palette.textSecondary,
                  fontSize: FirdawsType.caption,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Expanded(
                child: SliderTheme(
                  data: SliderTheme.of(context).copyWith(
                    trackHeight: 3.5,
                    thumbShape:
                        const RoundSliderThumbShape(enabledThumbRadius: 6),
                    activeTrackColor: accent,
                    inactiveTrackColor: palette.dividerColor,
                    thumbColor: accent,
                  ),
                  child: Slider(
                    value: player.progressRatio,
                    onChanged: player.seekTo,
                  ),
                ),
              ),
              Text(
                player.formatDuration(player.duration),
                style: TextStyle(
                  color: palette.textMuted,
                  fontSize: FirdawsType.caption,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'رجوع 10 ثوانٍ',
              icon: Icon(Icons.replay_10_rounded, color: palette.textSecondary),
              onPressed: player.seekRewind10,
            ),
            const SizedBox(width: 14),
            IconButton.filled(
              tooltip:
                  player.isPlaying ? 'إيقاف الصوت مؤقتًا' : 'استئناف الصوت',
              icon: Icon(
                player.isPlaying
                    ? Icons.pause_rounded
                    : Icons.play_arrow_rounded,
              ),
              onPressed: player.isLoading ? null : player.togglePlay,
            ),
            const SizedBox(width: 14),
            IconButton(
              tooltip: 'تقديم 10 ثوانٍ',
              icon:
                  Icon(Icons.forward_10_rounded, color: palette.textSecondary),
              onPressed: player.seekForward10,
            ),
          ],
        ),
        const SizedBox(height: 8),
        _readingControlSurface(
          child: Row(
            children: [
              Icon(Icons.record_voice_over_rounded, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'القارئ: ${player.selectedReciter.name}',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              PopupMenuButton<ReciterInfo>(
                tooltip: 'تغيير القارئ',
                onSelected: player.selectReciter,
                itemBuilder: (_) => [
                  for (final reciter in IslamicAudioLibrary.reciters)
                    PopupMenuItem(
                      value: reciter,
                      child: Text(reciter.name),
                    ),
                ],
                icon: Icon(Icons.expand_more_rounded, color: accent),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          runSpacing: 8,
          children: [
            OutlinedButton.icon(
              onPressed: player.toggleLoop,
              icon: Icon(
                Icons.repeat_rounded,
                color: player.isLooping ? accent : palette.textSecondary,
              ),
              label: Text(player.isLooping ? 'التكرار مفعّل' : 'تكرار التشغيل'),
            ),
            if (canDownload)
              OutlinedButton.icon(
                onPressed: isDownloaded || cacheKey == null
                    ? null
                    : () => player.downloadTrackForOffline(
                          cacheKey,
                          IslamicAudioLibrary.getSurahUrl(
                            player.selectedReciter.id,
                            surahNumber,
                          ),
                        ),
                icon: const Icon(Icons.download_for_offline_outlined),
                label: Text(isDownloaded ? 'محفوظ دون اتصال' : 'حفظ دون اتصال'),
              ),
            OutlinedButton.icon(
              onPressed: () {
                onCloseSheet();
                Future<void>.microtask(() {
                  if (hostContext.mounted) {
                    showAudioDownloadManagerSheet(hostContext);
                  }
                });
              },
              icon: const Icon(Icons.library_music_outlined),
              label: const Text('مركز التنزيلات'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (surahNumber != null)
          FilledButton.icon(
            onPressed: () {
              onCloseSheet();
              Future<void>.microtask(() {
                if (hostContext.mounted) {
                  Navigator.of(hostContext).push(
                    MaterialPageRoute(
                      builder: (_) => QuranReaderScreen(
                        initialSurahNumber: surahNumber,
                      ),
                    ),
                  );
                }
              });
            },
            icon: const Icon(Icons.auto_stories_rounded),
            label: const Text('قراءة السورة'),
            style: FilledButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: palette.onAccentColor,
            ),
          ),
        const SizedBox(height: 4),
        Text(
          player.isOfflineSource
              ? 'المصدر الحالي متاح بدون إنترنت ✓'
              : 'المصدر الحالي بث مباشر عبر الإنترنت',
          textAlign: TextAlign.center,
          style: TextStyle(color: palette.textSecondary, fontSize: 12),
        ),
      ],
    );
  }

  Widget _readingControlSurface({required Widget child}) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.elevatedCardColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: palette.dividerColor),
      ),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(10, 2, 8, 2),
        child: child,
      ),
    );
  }
}

class _DetailsMessage extends StatelessWidget {
  final String message;
  final Color color;
  final Widget? action;

  const _DetailsMessage({
    required this.message,
    required this.color,
    this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsetsDirectional.fromSTEB(10, 6, 10, 6),
      decoration: BoxDecoration(
        color: color.withOpacity(.12),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: color.withOpacity(.42)),
      ),
      child: Row(
        children: [
          Icon(Icons.error_outline_rounded, color: color, size: 18),
          const SizedBox(width: 6),
          Expanded(
              child:
                  Text(message, maxLines: 3, overflow: TextOverflow.ellipsis)),
          if (action != null) action!,
        ],
      ),
    );
  }
}
