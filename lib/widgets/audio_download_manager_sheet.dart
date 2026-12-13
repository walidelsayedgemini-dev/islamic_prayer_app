import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/backgrounds_500_catalog.dart';
import '../models/islamic_audio_data.dart';
import '../providers/audio_player_provider.dart';
import '../providers/settings_provider.dart';
import '../services/feature_help_store.dart';
import '../theme/islamic_theme.dart';
import 'firdaws_resilient_image.dart';
import 'firdaws_modal_sheet.dart';
import 'feature_help.dart';

void showAudioDownloadManagerSheet(BuildContext context) {
  showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) => const _AudioDownloadManagerSheet(),
  );
}

class _AudioDownloadManagerSheet extends StatefulWidget {
  const _AudioDownloadManagerSheet();

  @override
  State<_AudioDownloadManagerSheet> createState() =>
      _AudioDownloadManagerSheetState();
}

class _AudioDownloadManagerSheetState
    extends State<_AudioDownloadManagerSheet> {
  String _tab = 'quran';
  String _search = '';
  int _cacheBytes = 0;

  @override
  void initState() {
    super.initState();
    _refreshSize();
  }

  Future<void> _refreshSize() async {
    final player = Provider.of<AudioPlayerProvider>(context, listen: false);
    final bytes = await player.getOfflineCacheBytes();
    if (mounted) setState(() => _cacheBytes = bytes);
  }

  String _formatMb(int bytes) {
    if (bytes <= 0) return '0.0 MB';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  String _formatBytes(int bytes) {
    if (bytes <= 0) return '0 بايت';
    if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} ك.ب';
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
  }

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<SettingsProvider>(context);
    final player = Provider.of<AudioPlayerProvider>(context);
    final themeOpt = IslamicTheme.getThemeOption(settings.selectedTheme);
    final palette = themeOpt.resolve(isNight: settings.isNightEffective);
    final accent = palette.accentColor;

    return FirdawsModalSheet(
      title: 'مركز التحميل بدون إنترنت ⬇️',
      subtitle: player.supportsOfflineDownload
          ? 'إجمالي التخزين الصوتي: ${_formatMb(_cacheBytes)} • يمكنك إعادة المحاولة عند فشل أي ملف.'
          : 'على الويب يتوفر البث المباشر فقط؛ لا يتم إنشاء ملفات صوتية أوفلاين.',
      maxHeightFactor: .9,
      scrollBody: false,
      footer: player.supportsOfflineDownload
          ? _buildFooter(player, palette, accent)
          : null,
      child: Column(
        children: [
          const FeatureHelp(feature: FeatureHelpFeature.audioDownloads),
          if (!player.supportsOfflineDownload)
            Expanded(child: _buildWebOnlyNotice(palette, accent))
          else ...[
            if (player.isBatchDownloading)
              _buildBatchBanner(player, palette, accent),
            _buildTabs(palette, accent),
            if (_tab == 'quran') ...[
              _buildReciters(player, palette, accent),
              const SizedBox(height: 6),
              _buildSearchField(palette, accent),
            ],
            const SizedBox(height: 6),
            Expanded(child: _buildList(player, palette, accent)),
          ],
        ],
      ),
    );
  }

  Widget _buildWebOnlyNotice(ThemePalette palette, Color accent) {
    return Center(
      child: Firdaws4KCardShell(
        backdrop: Background500Catalog.forExtraSection(3),
        isDark: palette.isDark,
        borderColor: accent.withOpacity(.45),
        borderRadius: FirdawsRadius.control,
        borderWidth: 1,
        padding: const EdgeInsets.all(FirdawsSpace.lg),
        imageOpacity: .36,
        child: Text(
          'ميزة تنزيل السور على الهاتف مدعومة داخل تطبيق أندرويد فقط.\n\nعلى الويب استمع بالبث المباشر، وستبقى أزرار التنزيل والحذف غير متاحة حفاظاً على وضوح ما يدعمه التطبيق.',
          textAlign: TextAlign.center,
          style: TextStyle(
            color: palette.textPrimary,
            fontSize: FirdawsType.label,
            height: 1.5,
          ),
        ),
      ),
    );
  }

  Widget _buildBatchBanner(
    AudioPlayerProvider player,
    ThemePalette palette,
    Color accent,
  ) {
    return Firdaws4KCardShell(
      backdrop: Background500Catalog.forExtraSection(4),
      isDark: palette.isDark,
      borderColor: accent,
      borderRadius: FirdawsRadius.control,
      borderWidth: 1.2,
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.all(12),
      imageOpacity: .38,
      child: Column(
        children: [
          Row(
            children: [
              SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(
                  strokeWidth: 2.2,
                  color: accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'جاري تنزيل سورة #${player.batchCurrentSurah ?? ''} (${player.batchCompleted}/${player.batchTotal})',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: FirdawsType.caption,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              TextButton(
                onPressed: player.cancelBatchDownload,
                child: const Text('إيقاف',
                    style: TextStyle(color: Colors.redAccent)),
              ),
            ],
          ),
          const SizedBox(height: 6),
          LinearProgressIndicator(
            value: player.batchTotal > 0
                ? (player.batchCompleted / player.batchTotal).clamp(0.0, 1.0)
                : 0.0,
            color: accent,
            backgroundColor: palette.dividerColor,
          ),
        ],
      ),
    );
  }

  Widget _buildFooter(
    AudioPlayerProvider player,
    ThemePalette palette,
    Color accent,
  ) {
    return Row(
      children: [
        Expanded(
          child: ElevatedButton.icon(
            onPressed: player.isBatchDownloading
                ? null
                : () async {
                    await player.downloadJuz30();
                    if (mounted) await _refreshSize();
                  },
            icon: const Icon(Icons.download_for_offline_rounded, size: 17),
            label: const Text(
              'تحميل جزء عم (٣٧ سورة)',
              style: TextStyle(
                  fontSize: FirdawsType.caption, fontWeight: FontWeight.bold),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: palette.onAccentColor,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ),
        const SizedBox(width: 8),
        OutlinedButton.icon(
          onPressed: _cacheBytes <= 0 || player.isBatchDownloading
              ? null
              : () => _confirmAndClearAll(player, palette),
          icon: const Icon(Icons.delete_sweep_rounded, size: 17),
          label: Text(
            'مسح الكل',
            style: TextStyle(
                color: palette.textSecondary, fontSize: FirdawsType.caption),
          ),
          style: OutlinedButton.styleFrom(
            side: BorderSide(color: palette.dividerColor),
            shape:
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ],
    );
  }

  Future<void> _confirmAndClearAll(
    AudioPlayerProvider player,
    ThemePalette palette,
  ) async {
    final confirmed = await _confirmDelete(
      title: 'مسح كل التنزيلات؟',
      message:
          'سيتم حذف جميع الملفات الصوتية المحفوظة من الجهاز. لا يمكن التراجع عن ذلك.',
      confirmLabel: 'مسح الكل',
    );
    if (!confirmed || !mounted) return;
    await player.clearAllOfflineCache();
    if (mounted) await _refreshSize();
  }

  Future<bool> _confirmDelete({
    required String title,
    required String message,
    required String confirmLabel,
  }) async {
    if (!mounted) return false;
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(confirmLabel),
          ),
        ],
      ),
    );
    return result == true;
  }

  Widget _buildTabs(ThemePalette palette, Color accent) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          _buildTabChip('quran', 'القرآن (١١٤) 📖', palette, accent),
          const SizedBox(width: 6),
          _buildTabChip('ruqyah', 'الرقية (٦) 🛡️', palette, accent),
          const SizedBox(width: 6),
          _buildTabChip('ibtihalat', 'الابتهالات (٦) 🕌', palette, accent),
        ],
      ),
    );
  }

  Widget _buildTabChip(
    String key,
    String label,
    ThemePalette palette,
    Color accent,
  ) {
    final selected = _tab == key;
    return Expanded(
      child: Semantics(
        button: true,
        selected: selected,
        label: label,
        child: GestureDetector(
          onTap: () => setState(() => _tab = key),
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 8),
            decoration: BoxDecoration(
              color: selected ? accent : palette.cardColor,
              borderRadius: BorderRadius.circular(12),
              border:
                  Border.all(color: selected ? accent : palette.dividerColor),
            ),
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: selected ? palette.onAccentColor : palette.textPrimary,
                fontSize: FirdawsType.caption,
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildReciters(
    AudioPlayerProvider player,
    ThemePalette palette,
    Color accent,
  ) {
    return SizedBox(
      height: 36,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: IslamicAudioLibrary.reciters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (_, idx) {
          final reciter = IslamicAudioLibrary.reciters[idx];
          final selected = player.selectedReciter.id == reciter.id;
          return ChoiceChip(
            label: Text(
              reciter.name,
              style: TextStyle(
                fontSize: FirdawsType.caption,
                color: selected ? palette.onAccentColor : palette.textPrimary,
                fontWeight: selected ? FontWeight.bold : FontWeight.normal,
              ),
            ),
            selected: selected,
            selectedColor: accent,
            backgroundColor: palette.cardColor,
            onSelected: (_) => player.selectReciter(reciter),
          );
        },
      ),
    );
  }

  Widget _buildSearchField(ThemePalette palette, Color accent) {
    return TextField(
      style: TextStyle(color: palette.textPrimary, fontSize: FirdawsType.label),
      onChanged: (value) => setState(() => _search = value.trim()),
      decoration: InputDecoration(
        hintText: 'ابحث باسم السورة للتحميل السريع...',
        hintStyle:
            TextStyle(color: palette.textMuted, fontSize: FirdawsType.caption),
        prefixIcon: Icon(Icons.search_rounded, color: accent),
        isDense: true,
        filled: true,
        fillColor: palette.cardColor,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: palette.dividerColor),
        ),
      ),
    );
  }

  Widget _buildList(
    AudioPlayerProvider player,
    ThemePalette palette,
    Color accent,
  ) {
    if (_tab == 'quran') {
      final surahs = IslamicAudioLibrary.allSurahs
          .where((s) => _search.isEmpty || s.nameArabic.contains(_search))
          .toList();
      return ListView.builder(
        padding: const EdgeInsets.only(top: 2, bottom: 24),
        itemCount: surahs.length,
        itemBuilder: (_, idx) {
          final surah = surahs[idx];
          final reciterId = player.selectedReciter.id;
          final key =
              IslamicAudioLibrary.surahCacheKey(reciterId, surah.number);
          final isBundled = IslamicAudioLibrary.getBundledSurahAsset(
                  reciterId, surah.number) !=
              null;
          return _buildTrackCard(
            key: key,
            title: 'سورة ${surah.nameArabic}',
            subtitle: isBundled
                ? 'مدمجة أوفلاين ✅ • ${surah.defaultDuration}'
                : '${surah.versesCount} آية • بث مباشر أو تحميل • ${surah.defaultDuration}',
            backdropIndex: surah.number,
            isBundled: isBundled,
            player: player,
            palette: palette,
            accent: accent,
            onPlay: () => player.playSurah(surah),
            downloadUrl:
                IslamicAudioLibrary.getSurahUrl(reciterId, surah.number),
          );
        },
      );
    }

    if (_tab == 'ruqyah') {
      return ListView.builder(
        padding: const EdgeInsets.only(top: 2, bottom: 24),
        itemCount: IslamicAudioLibrary.allRuqyah.length,
        itemBuilder: (_, idx) {
          final item = IslamicAudioLibrary.allRuqyah[idx];
          return _buildTrackCard(
            key: item.id,
            title: item.title,
            subtitle: '${item.reciter} • ${item.duration}',
            backdropIndex: 10 + (item.id.hashCode.abs() % 30),
            isBundled: item.localAsset != null && item.localAsset!.isNotEmpty,
            player: player,
            palette: palette,
            accent: accent,
            onPlay: () => player.playRuqyah(item),
            downloadUrl: item.streamUrl,
          );
        },
      );
    }

    return ListView.builder(
      padding: const EdgeInsets.only(top: 2, bottom: 24),
      itemCount: IslamicAudioLibrary.allIbtihalat.length,
      itemBuilder: (_, idx) {
        final item = IslamicAudioLibrary.allIbtihalat[idx];
        return _buildTrackCard(
          key: item.id,
          title: item.title,
          subtitle: '${item.reciter} • ${item.duration}',
          backdropIndex: 10 + (item.id.hashCode.abs() % 30),
          isBundled: item.localAsset != null && item.localAsset!.isNotEmpty,
          player: player,
          palette: palette,
          accent: accent,
          onPlay: () => player.playIbtihal(item),
          downloadUrl: item.streamUrl,
        );
      },
    );
  }

  Widget _buildTrackCard({
    required String key,
    required String title,
    required String subtitle,
    required int backdropIndex,
    required bool isBundled,
    required AudioPlayerProvider player,
    required ThemePalette palette,
    required Color accent,
    required VoidCallback onPlay,
    required String downloadUrl,
  }) {
    final downloaded = player.isTrackDownloaded(key);
    final state = player.downloadStateFor(key);
    final isBusy = state?.status == AudioDownloadStatus.queued ||
        state?.status == AudioDownloadStatus.downloading;
    final failed = state?.status == AudioDownloadStatus.failed;
    final hasOfflineFile = isBundled || downloaded;
    final statusText = _statusText(state, subtitle, player);

    return Firdaws4KCardShell(
      backdrop: Background500Catalog.forExtraSection(backdropIndex),
      isDark: palette.isDark,
      borderColor: hasOfflineFile || failed
          ? (failed
              ? Colors.redAccent.withOpacity(.55)
              : accent.withOpacity(.55))
          : palette.dividerColor,
      borderRadius: FirdawsRadius.control,
      borderWidth: 1,
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      imageOpacity: hasOfflineFile ? .36 : .25,
      child: Row(
        children: [
          CircleAvatar(
            radius: 15,
            backgroundColor: accent.withOpacity(.16),
            child: IconButton(
              padding: EdgeInsets.zero,
              iconSize: 19,
              tooltip: 'تشغيل $title',
              icon: Icon(Icons.play_arrow_rounded, color: accent),
              onPressed: onPlay,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: FirdawsType.label,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  statusText,
                  style: TextStyle(
                    color: failed
                        ? Colors.redAccent
                        : (hasOfflineFile ? accent : palette.textSecondary),
                    fontSize: FirdawsType.caption,
                    height: 1.35,
                  ),
                ),
                if (failed && state?.errorMessage != null)
                  Text(
                    state!.errorMessage!,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                        color: Colors.redAccent.withOpacity(.9), fontSize: 11),
                  ),
              ],
            ),
          ),
          if (!isBundled)
            _buildAction(key, downloaded, isBusy, failed, state, player,
                palette, accent, downloadUrl),
        ],
      ),
    );
  }

  String _statusText(
    AudioDownloadState? state,
    String subtitle,
    AudioPlayerProvider player,
  ) {
    if (state == null) return subtitle;
    switch (state.status) {
      case AudioDownloadStatus.queued:
        return 'في قائمة الانتظار • $subtitle';
      case AudioDownloadStatus.downloading:
        final received = _formatBytes(state.receivedBytes);
        if (state.hasKnownSize) {
          return 'جارٍ التحميل ${((state.progress ?? 0) * 100).round()}% • $received من ${_formatBytes(state.totalBytes!)}';
        }
        return 'جارٍ التحميل • الحجم غير معروف • تم استقبال $received';
      case AudioDownloadStatus.complete:
        final size = state.receivedBytes > 0
            ? ' • ${_formatBytes(state.receivedBytes)}'
            : '';
        return 'محمّلة على الجهاز ✅$size';
      case AudioDownloadStatus.failed:
        return 'فشل التحميل • يمكنك المحاولة مرة أخرى';
    }
  }

  Widget _buildAction(
    String key,
    bool downloaded,
    bool isBusy,
    bool failed,
    AudioDownloadState? state,
    AudioPlayerProvider player,
    ThemePalette palette,
    Color accent,
    String url,
  ) {
    if (isBusy) {
      return SizedBox(
        width: 44,
        child: state?.hasKnownSize == true
            ? CircularProgressIndicator(
                value: state!.progress,
                strokeWidth: 2.4,
                color: accent,
              )
            : Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                        strokeWidth: 2.4, color: accent),
                  ),
                  const SizedBox(height: 2),
                  Text('...', style: TextStyle(color: accent, fontSize: 10)),
                ],
              ),
      );
    }

    if (failed) {
      return IconButton(
        tooltip: 'إعادة المحاولة',
        icon: Icon(Icons.refresh_rounded, color: accent),
        onPressed: () async {
          await player.retryDownload(key);
          if (mounted) await _refreshSize();
        },
      );
    }

    if (downloaded) {
      return IconButton(
        tooltip: 'حذف هذا الملف',
        icon: const Icon(Icons.delete_outline_rounded,
            color: Colors.redAccent, size: 20),
        onPressed: () => _confirmAndDelete(key, player),
      );
    }

    return ElevatedButton(
      onPressed: () async {
        await player.downloadTrackForOffline(key, url);
        if (mounted) await _refreshSize();
      },
      style: ElevatedButton.styleFrom(
        backgroundColor: accent.withOpacity(.16),
        foregroundColor: accent,
        elevation: 0,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      child: const Text('تحميل',
          style: TextStyle(
              fontSize: FirdawsType.caption, fontWeight: FontWeight.bold)),
    );
  }

  Future<void> _confirmAndDelete(String key, AudioPlayerProvider player) async {
    final confirmed = await _confirmDelete(
      title: 'حذف الملف؟',
      message:
          'سيتم حذف هذا الملف من الجهاز فقط، ويمكن تحميله مرة أخرى لاحقاً.',
      confirmLabel: 'حذف',
    );
    if (!confirmed || !mounted) return;
    await player.deleteCachedTrack(key);
    if (mounted) await _refreshSize();
  }
}
