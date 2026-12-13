import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/adhkar_session.dart';
import '../providers/settings_provider.dart';
import '../services/adhkar_session_store.dart';
import '../services/content_sharing_service.dart';
import '../theme/islamic_theme.dart';
import '../widgets/audio_download_manager_sheet.dart';
import '../widgets/calm_ui.dart';
import '../widgets/firdaws_modal_sheet.dart';
import '../widgets/firdaws_share_sheet.dart';
import '../widgets/paradise_ui.dart';
import '../widgets/sacred_reference_widgets.dart';
import 'quran_reader_screen.dart';

class QuranAzkarSheet {
  /// Read-only bridge for features that inspect existing guided-session
  /// records without maintaining a second adhkar catalog.
  static List<String> guidedAdhkarIds(AdhkarSessionPeriod period) =>
      List.unmodifiable(_selectedAdhkar
          .where((item) => period == AdhkarSessionPeriod.morning
              ? item.supportsMorning
              : item.supportsEvening)
          .map((item) => item.id));

  static String guidedAdhkarTitle(
    AdhkarSessionPeriod period,
    int index,
  ) {
    final items = _selectedAdhkar
        .where((item) => period == AdhkarSessionPeriod.morning
            ? item.supportsMorning
            : item.supportsEvening)
        .toList(growable: false);
    if (index < 0 || index >= items.length) return 'ذكر محفوظ';
    return items[index].title;
  }

  static void showQuranReader(
    BuildContext context,
    Color accentColor, {
    int? initialSurahNumber,
  }) {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) =>
            QuranReaderScreen(initialSurahNumber: initialSurahNumber),
      ),
    );
  }

  static Future<void> showAzkarReader(
      BuildContext context, Color accentColor) {
    return showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => const _AzkarReaderSheet(),
    );
  }

  static Widget _buildDhikrCard(
    String title,
    String text,
    String virtue,
    ThemePalette palette, {
    required BuildContext context,
    String? shareKey,
  }) {
    final accentColor = palette.accentColor;
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: CalmCard(
        padding: const EdgeInsets.all(18),
        color: palette.cardColor,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: accentColor.withOpacity(palette.isDark ? .17 : .09),
                    borderRadius: BorderRadius.circular(15),
                    border: Border.all(color: accentColor.withOpacity(.28)),
                  ),
                  child: Icon(Icons.menu_book_rounded,
                      color: accentColor, size: 21),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 3),
                    child: Text(
                      title,
                      softWrap: true,
                      textDirection: TextDirection.rtl,
                      style: TextStyle(
                        color: accentColor,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        height: 1.45,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 17),
              decoration: BoxDecoration(
                color: palette.elevatedCardColor,
                borderRadius: BorderRadius.circular(19),
                border: Border.all(color: palette.dividerColor),
              ),
              child: SelectableText(
                text,
                textDirection: TextDirection.rtl,
                textAlign: TextAlign.right,
                style: TextStyle(
                  color: palette.textPrimary,
                  fontSize: 21,
                  height: 1.95,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(Icons.info_outline_rounded,
                      size: 18, color: accentColor),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    virtue,
                    softWrap: true,
                    textDirection: TextDirection.rtl,
                    style: TextStyle(
                      color: palette.textSecondary,
                      fontSize: 14,
                      height: 1.65,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SacredEvidenceFooter(
              evidenceText: virtue,
              titleForHadith: title,
              hadithVerbatim: text,
              trackInJannati: true,
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              key: shareKey == null ? null : ValueKey('dhikr_share_$shareKey'),
              onPressed: () => showFirdawsShareSheet(
                context,
                FirdawsShareContent(
                  title: title,
                  text: text,
                  reference: virtue,
                ),
              ),
              icon: const Icon(Icons.ios_share_rounded),
              label: const Text('مشاركة الذكر'),
            ),
          ],
        ),
      ),
    );
  }
}

class _AzkarReaderSheet extends StatefulWidget {
  const _AzkarReaderSheet();

  @override
  State<_AzkarReaderSheet> createState() => _AzkarReaderSheetState();
}

class _AzkarReaderSheetState extends State<_AzkarReaderSheet> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  bool _guidedMode = false;
  AdhkarSessionPeriod _guidedPeriod = AdhkarSessionPeriod.morning;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _restoreLastSelectedPeriod();
  }

  Future<void> _restoreLastSelectedPeriod() async {
    final items = _selectedAdhkar
        .where((item) => item.supportsMorning || item.supportsEvening)
        .toList(growable: false);
    final saved = await AdhkarSessionStore.load(
      validIds: items.map((item) => item.id),
      itemCount: items.length,
    );
    if (!mounted || saved == null || _guidedMode) return;
    setState(() => _guidedPeriod = saved.period);
  }

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<SettingsProvider>(context);
    final palette = IslamicTheme.resolvePalette(
      settings.selectedTheme,
      isNight: settings.isNightEffective,
    );
    final scene = FirdawsParadiseRegistry.imageFor(settings.selectedTheme);
    final media = MediaQuery.of(context);
    final compact = media.size.width < 420;
    final gutter = compact ? 16.0 : 26.0;
    final query = _searchQuery.trim();
    final visibleAdhkar = _selectedAdhkar.where((item) {
      if (query.isEmpty) return true;
      return item.title.contains(query) ||
          item.text.contains(query) ||
          item.virtue.contains(query);
    }).toList();
    final sessionItems = _selectedAdhkar
        .where((item) => _guidedPeriod == AdhkarSessionPeriod.morning
            ? item.supportsMorning
            : item.supportsEvening)
        .toList(growable: false);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: FirdawsModalSheet(
        title: 'مكتبة الأذكار',
        subtitle: 'مختارات للقراءة مع إحالاتها المتاحة',
        scrollBody: false,
        maxHeightFactor: .9,
        onClose: () => Navigator.of(context).pop(),
        child: LayoutBuilder(
          builder: (context, constraints) => SizedBox(
            width: double.infinity,
            height: constraints.hasBoundedHeight ? constraints.maxHeight : null,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  fit: FlexFit.loose,
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Padding(
                          padding: EdgeInsets.symmetric(horizontal: gutter),
                          child: ParadiseHero(
                            title: 'أذكار الصباح والمساء',
                            subtitle:
                                '«مثل الذي يذكر ربه والذي لا يذكر ربه مثل الحي والميت»',
                            imageAsset: scene,
                            minHeight: compact ? 116 : 132,
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 6),
                          child: OutlinedButton.icon(
                            onPressed: () =>
                                showAudioDownloadManagerSheet(context),
                            icon: Icon(Icons.download_for_offline_rounded,
                                color: palette.accentColor, size: 19),
                            label: const Text('إدارة التنزيلات الصوتية',
                                softWrap: true),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: palette.textPrimary,
                              side: BorderSide(
                                  color: palette.accentColor.withOpacity(.52)),
                              minimumSize: const Size(44, 44),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(17),
                              ),
                            ),
                          ),
                        ),
                        Padding(
                          padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 6),
                          child: _SessionPeriodPicker(
                            selected: _guidedPeriod,
                            accent: palette.accentColor,
                            textColor: palette.textPrimary,
                            onSelected: (period) => setState(() {
                              _guidedPeriod = period;
                              _guidedMode = true;
                            }),
                          ),
                        ),
                        if (_guidedMode)
                          Padding(
                            padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 6),
                            child: Align(
                              alignment: Alignment.centerRight,
                              child: TextButton.icon(
                                onPressed: () =>
                                    setState(() => _guidedMode = false),
                                icon: const Icon(Icons.library_books_outlined),
                                label: const Text('العودة إلى المكتبة'),
                              ),
                            ),
                          ),
                        if (!_guidedMode)
                          Padding(
                            padding: EdgeInsets.fromLTRB(gutter, 0, gutter, 6),
                            child: TextField(
                              controller: _searchController,
                              onChanged: (value) =>
                                  setState(() => _searchQuery = value),
                              textDirection: TextDirection.rtl,
                              style: TextStyle(color: palette.textPrimary),
                              decoration: InputDecoration(
                                hintText: 'ابحث في عنوان الذكر أو نصه',
                                prefixIcon: Icon(Icons.search_rounded,
                                    color: palette.accentColor),
                                suffixIcon: _searchQuery.isEmpty
                                    ? null
                                    : IconButton(
                                        tooltip: 'مسح البحث',
                                        onPressed: () {
                                          _searchController.clear();
                                          setState(() => _searchQuery = '');
                                        },
                                        icon: Icon(Icons.close_rounded,
                                            color: palette.textMuted),
                                      ),
                                filled: true,
                                fillColor: palette.cardColor,
                                contentPadding: const EdgeInsets.symmetric(
                                    horizontal: 16, vertical: 13),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(17),
                                  borderSide:
                                      BorderSide(color: palette.dividerColor),
                                ),
                                enabledBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(17),
                                  borderSide:
                                      BorderSide(color: palette.dividerColor),
                                ),
                                focusedBorder: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(17),
                                  borderSide: BorderSide(
                                      color: palette.accentColor, width: 1.5),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                Expanded(
                  child: _guidedMode
                      ? _GuidedAdhkarSession(
                          key: ValueKey(_guidedPeriod),
                          period: _guidedPeriod,
                          items: sessionItems,
                          palette: palette,
                        )
                      : SingleChildScrollView(
                          keyboardDismissBehavior:
                              ScrollViewKeyboardDismissBehavior.onDrag,
                          padding: EdgeInsets.fromLTRB(gutter, 8, gutter, 28),
                          child: ParadiseSection(
                            title: 'النصوص المختارة',
                            action: Text(
                              '${visibleAdhkar.length} من ${_selectedAdhkar.length}',
                              textAlign: TextAlign.start,
                              style: Theme.of(context)
                                  .textTheme
                                  .labelLarge
                                  ?.copyWith(color: palette.textSecondary),
                            ),
                            child: visibleAdhkar.isEmpty
                                ? Column(
                                    children: [
                                      const CalmEmptyState(
                                        icon: Icons.search_off_rounded,
                                        title: 'لم تظهر نتائج مطابقة',
                                        subtitle:
                                            'جرّب عبارة أقصر للعثور على الذكر الذي تبحث عنه.',
                                      ),
                                      TextButton.icon(
                                        onPressed: () {
                                          _searchController.clear();
                                          setState(() => _searchQuery = '');
                                        },
                                        icon: const Icon(Icons.refresh_rounded),
                                        label: const Text('عرض كل الأذكار'),
                                      ),
                                    ],
                                  )
                                : Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      for (final item in visibleAdhkar) ...[
                                        QuranAzkarSheet._buildDhikrCard(
                                          item.title,
                                          item.text,
                                          item.virtue,
                                          palette,
                                          context: context,
                                          shareKey: item.id,
                                        ),
                                        _DhikrCounter(
                                          storageKey: item.title,
                                          accent: palette.accentColor,
                                          textColor: palette.textPrimary,
                                        ),
                                        const SizedBox(height: 10),
                                      ],
                                    ],
                                  ),
                          ),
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

class _SessionPeriodPicker extends StatelessWidget {
  final AdhkarSessionPeriod selected;
  final Color accent;
  final Color textColor;
  final ValueChanged<AdhkarSessionPeriod> onSelected;

  const _SessionPeriodPicker({
    required this.selected,
    required this.accent,
    required this.textColor,
    required this.onSelected,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: _periodButton(
            context,
            AdhkarSessionPeriod.morning,
            Icons.wb_sunny_outlined,
          ),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: _periodButton(
            context,
            AdhkarSessionPeriod.evening,
            Icons.nights_stay_outlined,
          ),
        ),
      ],
    );
  }

  Widget _periodButton(
    BuildContext context,
    AdhkarSessionPeriod period,
    IconData icon,
  ) {
    final isSelected = selected == period;
    return isSelected
        ? FilledButton.icon(
            key: ValueKey('adhkar_session_${period.storageValue}'),
            onPressed: () => onSelected(period),
            icon: Icon(icon),
            label: Text(period.arabicLabel),
            style: FilledButton.styleFrom(
              backgroundColor: accent,
              foregroundColor: Theme.of(context).colorScheme.onPrimary,
              minimumSize: const Size(44, 46),
            ),
          )
        : OutlinedButton.icon(
            key: ValueKey('adhkar_session_${period.storageValue}'),
            onPressed: () => onSelected(period),
            icon: Icon(icon),
            label: Text(period.arabicLabel),
            style: OutlinedButton.styleFrom(
              foregroundColor: textColor,
              side: BorderSide(color: accent.withOpacity(.48)),
              minimumSize: const Size(44, 46),
            ),
          );
  }
}

class _GuidedAdhkarSession extends StatefulWidget {
  final AdhkarSessionPeriod period;
  final List<_SelectedDhikr> items;
  final ThemePalette palette;

  const _GuidedAdhkarSession({
    super.key,
    required this.period,
    required this.items,
    required this.palette,
  });

  @override
  State<_GuidedAdhkarSession> createState() => _GuidedAdhkarSessionState();
}

class _GuidedAdhkarSessionState extends State<_GuidedAdhkarSession> {
  AdhkarSessionState? _state;
  bool _loading = true;
  bool _saving = false;
  String? _saveError;

  List<String> get _ids => widget.items.map((item) => item.id).toList();

  @override
  void initState() {
    super.initState();
    _restore();
  }

  Future<void> _restore() async {
    final saved = await AdhkarSessionStore.load(
      validIds: _ids,
      itemCount: widget.items.length,
      period: widget.period,
    );
    if (!mounted) return;
    setState(() {
      _state = saved ?? AdhkarSessionState(period: widget.period, itemIndex: 0);
      _loading = false;
    });
  }

  Future<void> _save(AdhkarSessionState next) async {
    setState(() {
      _saving = true;
      _saveError = null;
    });
    final saved = await AdhkarSessionStore.save(
      next,
      validIds: _ids,
      itemCount: widget.items.length,
    );
    if (!mounted) return;
    setState(() {
      _saving = false;
      if (saved) {
        _state = next;
      } else {
        _saveError = 'تعذر حفظ موضع الجلسة؛ لم يُعرض نجاح غير مؤكد.';
      }
    });
  }

  Future<void> _increment() async {
    final state = _state;
    if (state == null || _saving) return;
    final item = widget.items[state.itemIndex];
    final current = state.counts[item.id] ?? 0;
    if (current >= AdhkarSessionStore.maxCounter) return;
    final counts = Map<String, int>.of(state.counts)..[item.id] = current + 1;
    await _save(state.copyWith(counts: counts, completed: false));
  }

  Future<void> _move(int delta) async {
    final state = _state;
    if (state == null || _saving) return;
    final nextIndex = state.itemIndex + delta;
    if (nextIndex < 0 || nextIndex >= widget.items.length) return;
    await _save(state.copyWith(itemIndex: nextIndex, completed: false));
  }

  Future<void> _complete() async {
    final state = _state;
    if (state == null || _saving) return;
    await _save(state.copyWith(completed: true));
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const Center(child: CircularProgressIndicator());
    if (_state == null || widget.items.isEmpty) {
      return const Center(child: Text('لا تتوفر أذكار موثقة لهذه الفترة بعد.'));
    }
    final state = _state!;
    final item = widget.items[state.itemIndex];
    final count = state.counts[item.id] ?? 0;
    final target = item.verifiedRepetitions;
    final progress = (state.itemIndex + 1) / widget.items.length;
    final countAction = FilledButton.icon(
      key: const ValueKey('adhkar_session_count'),
      onPressed: _saving ? null : _increment,
      icon: const Icon(Icons.touch_app_rounded),
      label: Text(target == null
          ? 'تسجيل قراءة شخصية • $count'
          : 'تسجيل قراءة • $count'),
      style: FilledButton.styleFrom(
        backgroundColor: widget.palette.accentColor,
        minimumSize: const Size(44, 50),
      ),
    );

    return LayoutBuilder(builder: (context, constraints) {
      final pinAction =
          constraints.hasBoundedHeight && constraints.maxHeight >= 100;
      final body = SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.period.arabicLabel,
              textAlign: TextAlign.right,
              style: TextStyle(
                color: widget.palette.accentColor,
                fontSize: 18,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                Expanded(
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 7,
                    color: widget.palette.accentColor,
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  'الذكر ${state.itemIndex + 1} من ${widget.items.length}',
                  style: TextStyle(color: widget.palette.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 12),
            QuranAzkarSheet._buildDhikrCard(
              item.title,
              item.text,
              item.virtue,
              widget.palette,
              context: context,
              shareKey: item.id,
            ),
            Text(
              target == null
                  ? 'عداد شخصي للمتابعة فقط؛ لا يمثل عددًا مسنونًا.'
                  : 'العدد الموثّق في بيانات المكتبة: $target',
              textAlign: TextAlign.right,
              style: TextStyle(
                color: widget.palette.textSecondary,
                fontSize: 13,
                height: 1.5,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              '$count',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: widget.palette.accentColor,
                fontSize: 42,
                fontWeight: FontWeight.w800,
              ),
            ),
            if (!pinAction) countAction,
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    key: const ValueKey('adhkar_session_previous'),
                    onPressed: _saving || state.itemIndex == 0
                        ? null
                        : () => _move(-1),
                    icon: const Icon(Icons.chevron_right_rounded),
                    label: const Text('السابق'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    key: const ValueKey('adhkar_session_next'),
                    onPressed:
                        _saving || state.itemIndex == widget.items.length - 1
                            ? null
                            : () => _move(1),
                    icon: const Icon(Icons.chevron_left_rounded),
                    label: const Text('التالي'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              key: const ValueKey('adhkar_session_complete'),
              onPressed: _saving ? null : _complete,
              icon: Icon(state.completed
                  ? Icons.check_circle_rounded
                  : Icons.task_alt_rounded),
              label: Text(state.completed
                  ? 'تمت القراءة'
                  : 'تحديد الجلسة: تمت القراءة'),
            ),
            if (_saveError != null) ...[
              const SizedBox(height: 8),
              Text(
                _saveError!,
                textAlign: TextAlign.center,
                style: TextStyle(color: widget.palette.textSecondary),
              ),
            ],
          ],
        ),
      );
      // With a keyboard consuming almost all available height, allow the
      // complete session to scroll instead of overflowing a fixed footer.
      if (!pinAction) return body;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(child: body),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: countAction,
          ),
        ],
      );
    });
  }
}

class _SelectedDhikr {
  final String id;
  final String title;
  final String text;
  final String virtue;
  final bool supportsMorning;
  final bool supportsEvening;
  final int? verifiedRepetitions;

  const _SelectedDhikr(
    this.id,
    this.title,
    this.text,
    this.virtue, {
    this.supportsMorning = false,
    this.supportsEvening = false,
    this.verifiedRepetitions,
  });
}

const List<_SelectedDhikr> _selectedAdhkar = [
  _SelectedDhikr(
    'sleep',
    '😴 ذكر النوم',
    'بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا.',
    'كان النبي ﷺ يقولها إذا أراد أن ينام (صحيح البخاري 6324).',
  ),
  _SelectedDhikr(
    'wake',
    '🌤️ ذكر الاستيقاظ',
    'الْحَمْدُ لِلَّهِ الَّذِي أَحْيَانَا بَعْدَ مَا أَمَاتَنَا وَإِلَيْهِ النُّشُورُ.',
    'كان النبي ﷺ يقولها إذا استيقظ من نومه (صحيح البخاري 6312).',
  ),
  _SelectedDhikr(
    'morning_evening_ownership',
    '🌅 أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ',
    'أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ، وَالْحَمْدُ لِلَّهِ، لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَى كُلِّ شَيْءٍ قَدِيرٌ.',
    'يُقال مرة واحدة كل صباح ومساء لحفظ الملك لله والاعتراف بتوحيده (صحيح مسلم).',
    supportsMorning: true,
    supportsEvening: true,
    verifiedRepetitions: 1,
  ),
  _SelectedDhikr(
    'sayyid_al_istighfar',
    '💎 سيد الاستغفار',
    'اللَّهُمَّ أَنْتَ رَبِّي لَا إِلَهَ إِلَّا أَنْتَ، خَلَقْتَنِي وَأَنَا عَبْدُكَ، وَأَنَا عَلَى عَهْدِكَ وَوَعْدِكَ مَا اسْتَطَعْتُ، أَعُوذُ بِكَ مِنْ شَرِّ مَا صَنَعْتُ، أَبُوءُ لَكَ بِنِعْمَتِكَ عَلَيَّ، وَأَبُوءُ لَكَ بِذَنْبِي فَاغْفِرْ لِي فَإِنَّهُ لَا يَغْفِرُ الذُّنُوبَ إِلَّا أَنْتَ.',
    'من قالها موقناً بها فمات من يومه أو ليلته دخل الجنة — صحيح البخاري (6306).',
    supportsMorning: true,
    supportsEvening: true,
  ),
  _SelectedDhikr(
    'bismillah_alladhi_la_yadurr',
    '🛡️ بِسْمِ اللَّهِ الَّذِي لَا يَضُرُّ مَعَ اسْمِهِ شَيْءٍ (3 مرات)',
    'بِسْمِ اللَّهِ الَّذِي لَا يَضُرُّ مَعَ اسْمِهِ شَيْءٌ فِي الْأَرْضِ وَلَا فِي السَّمَاءِ وَهُوَ السَّمِيعُ الْعَلِيمُ.',
    'من قالها ثلاثاً إذا أصبح وثلاثاً إذا أمسى لم يضره شيء أبداً (حديث صحيح).',
    supportsMorning: true,
    supportsEvening: true,
    verifiedRepetitions: 3,
  ),
  _SelectedDhikr(
    'raditu_billahi_rabban',
    '✨ رَضِيتُ بِاللَّهِ رَبًّا (3 مرات)',
    'رَضِيتُ بِاللَّهِ رَبًّا، وَبِالْإِسْلَامِ دِينًا، وَبِمُحَمَّدٍ ﷺ نَبِيًّا وَرَسُولًا.',
    'كان حقاً على الله تعالى أن يرضيه يوم القيامة (حديث حسن).',
    supportsMorning: true,
    supportsEvening: true,
    verifiedRepetitions: 3,
  ),
];

/// عدّاد يومي لكل ذكر: يُحفظ العدد ويُصفَّر تلقائيًا مع بداية كل يوم.
class _DhikrCounter extends StatefulWidget {
  final String storageKey;
  final Color accent;
  final Color textColor;
  const _DhikrCounter({
    required this.storageKey,
    required this.accent,
    required this.textColor,
  });

  @override
  State<_DhikrCounter> createState() => _DhikrCounterState();
}

class _DhikrCounterState extends State<_DhikrCounter> {
  int _count = 0;

  String get _todayKey {
    final n = DateTime.now();
    return '${n.year}-${n.month}-${n.day}';
  }

  String get _prefsKey => 'azkar_counter_${widget.storageKey.hashCode}';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final saved = prefs.getString(_prefsKey);
      if (saved != null && saved.startsWith('$_todayKey|')) {
        final value = int.tryParse(saved.split('|').last) ?? 0;
        if (mounted) setState(() => _count = value);
      }
    } catch (_) {}
  }

  Future<void> _set(int value) async {
    setState(() => _count = value);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_prefsKey, '$_todayKey|$value');
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            onPressed: () => _set(_count + 1),
            icon: const Icon(Icons.touch_app_rounded),
            label: Text('عدّ  •  $_count'),
            style: FilledButton.styleFrom(
              backgroundColor: widget.accent,
              minimumSize: const Size(44, 48),
            ),
          ),
        ),
        const SizedBox(width: 8),
        IconButton(
          tooltip: 'تصفير العدّاد',
          onPressed: _count == 0 ? null : () => _set(0),
          icon: Icon(Icons.restart_alt_rounded, color: widget.textColor),
        ),
      ],
    );
  }
}
