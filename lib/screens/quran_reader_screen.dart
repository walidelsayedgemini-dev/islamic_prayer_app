import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/islamic_audio_data.dart';
import '../models/quran_khatma_plan.dart';
import '../models/quran_model.dart';
import '../models/quran_reading_preferences.dart';
import '../providers/audio_player_provider.dart';
import '../providers/firdaws_user_provider.dart';
import '../providers/settings_provider.dart';
import '../services/activity_stats_store.dart';
import '../services/content_sharing_service.dart';
import '../services/feature_help_store.dart';
import '../services/notification_service.dart';
import '../services/quran_bookmarks_store.dart';
import '../services/quran_khatma_store.dart';
import '../services/quran_reading_preferences_store.dart';
import '../theme/islamic_theme.dart';
import '../widgets/audio_download_manager_sheet.dart';
import '../widgets/feature_help.dart';
import '../widgets/firdaws_modal_sheet.dart';
import '../widgets/firdaws_share_sheet.dart';
import '../widgets/persistent_audio_player_bar.dart';
import '../widgets/nature_ui.dart';
import '../widgets/paradise_ui.dart';

class QuranReaderScreen extends StatefulWidget {
  final int? initialSurahNumber;
  final int? initialAyahNumber;
  final int? initialHighlightAyah;
  final bool openTafsirOnStart;

  const QuranReaderScreen({
    super.key,
    this.initialSurahNumber,
    this.initialAyahNumber,
    this.initialHighlightAyah,
    this.openTafsirOnStart = false,
  });

  @override
  State<QuranReaderScreen> createState() => _QuranReaderScreenState();
}

class _QuranReaderScreenState extends State<QuranReaderScreen> {
  List<QuranSurah>? _surahs;
  String? _loadError;

  QuranSurah? _activeSurah;
  int? _highlightedAyahNumber;
  String _searchQuery = '';
  String _filterType = 'all'; // all, makki, madani, short
  bool _mushafContinuousMode = true;
  bool _useTraditionalMushafFont = true;
  bool _focusReadingMode = false;
  double _fontSize = QuranReadingPreferences.defaultFontSize;
  double _lineSpacing = QuranReadingPreferences.defaultLineSpacing;

  int? _lastReadSurah;
  int? _lastReadAyah;
  List<QuranBookmark> _bookmarks = [];
  bool _bookmarkSaving = false;
  Future<void> _positionWriteQueue = Future<void>.value();
  int _wirdGoal = 2;
  Set<int> _wirdPagesToday = {};
  QuranKhatmaPlan? _khatmaPlan;
  bool _khatmaLoading = true;
  bool _autoRecordKhatmaOnPositionSave = false;
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _readerScrollController = ScrollController();
  final Map<String, GlobalKey> _readerItemKeys = {};

  GlobalKey _readingItemKey(String id) => _readerItemKeys.putIfAbsent(
        id,
        () => GlobalKey(debugLabel: id),
      );

  @override
  void initState() {
    super.initState();
    _loadPreferences();
    _loadBookmarks();
    _loadWird();
    _loadKhatmaPlan();
    _loadQuranData();
  }

  @override
  void dispose() {
    _searchController.dispose();
    _readerScrollController.dispose();
    super.dispose();
  }

  Future<void> _loadPreferences() async {
    try {
      final readingPreferences = await QuranReadingPreferencesStore.load();
      final prefs = await SharedPreferences.getInstance();
      if (!mounted) return;
      setState(() {
        _fontSize = readingPreferences.fontSize;
        _lineSpacing = readingPreferences.lineSpacing;
        _mushafContinuousMode = prefs.getBool('quran_mushaf_mode') ?? true;
        _useTraditionalMushafFont =
            prefs.getBool('quran_use_amiri_font') ?? true;
        _focusReadingMode = prefs.getBool('quran_focus_reading_mode') ?? false;
        _lastReadSurah = prefs.getInt('quran_last_surah');
        _lastReadAyah = prefs.getInt('quran_last_ayah');
        _autoRecordKhatmaOnPositionSave =
            prefs.getBool(QuranKhatmaStore.autoRecordOnSaveKey) ?? false;
      });
    } catch (_) {}
  }

  Future<void> _loadWird() async {
    final goal = await QuranWirdStore.loadGoal();
    final pages = await QuranWirdStore.loadToday();
    if (!mounted) return;
    setState(() {
      _wirdGoal = goal;
      _wirdPagesToday = pages;
    });
  }

  Future<void> _loadKhatmaPlan() async {
    final plan = await QuranKhatmaStore.load();
    if (!mounted) return;
    setState(() {
      _khatmaPlan = plan;
      _khatmaLoading = false;
    });
    if (plan != null &&
        plan.isActive &&
        !plan.isPaused &&
        plan.reminderEnabled) {
      await NotificationService().scheduleKhatmaReminder(
        hour: plan.reminderHour,
        minute: plan.reminderMinute,
      );
    }
  }

  Future<void> _recordKhatmaPage(int page) async {
    final plan = _khatmaPlan;
    if (plan == null || !plan.isActive || plan.isPaused) return;
    final updated = await QuranKhatmaStore.recordPage(page);
    if (!mounted || updated == null) return;
    setState(() => _khatmaPlan = updated);
    if (!updated.isActive) {
      await NotificationService().cancelKhatmaReminderNotification();
    }
  }

  Future<void> _toggleKhatmaReminder(bool enabled) async {
    final plan = _khatmaPlan;
    if (plan == null || !plan.isActive || (plan.isPaused && enabled)) return;
    final notifications = NotificationService();
    if (!enabled) {
      final result = await notifications.cancelKhatmaReminderNotification();
      final updated = plan.copyWith(reminderEnabled: false);
      await QuranKhatmaStore.save(updated);
      if (!mounted) return;
      setState(() => _khatmaPlan = updated);
      if (result.status == ReminderNotificationScheduleStatus.failed) {
        _showKhatmaReminderMessage('تعذّر إلغاء التذكير؛ جرّب مرة أخرى.');
      }
      return;
    }

    final selectedTime = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(
        hour: plan.reminderHour,
        minute: plan.reminderMinute,
      ),
      helpText: 'اختر وقت التذكير اليومي',
    );
    if (selectedTime == null || !mounted) return;

    final permissionGranted =
        await notifications.requestKhatmaReminderPermissions();
    if (!permissionGranted) {
      _showKhatmaReminderMessage(
        'لم يتم تفعيل التذكير. اسمح بإشعارات الفردوس من إعدادات الجهاز.',
      );
      return;
    }
    final result = await notifications.scheduleKhatmaReminder(
      hour: selectedTime.hour,
      minute: selectedTime.minute,
    );
    if (result.status != ReminderNotificationScheduleStatus.scheduled) {
      _showKhatmaReminderMessage(
        result.status == ReminderNotificationScheduleStatus.permissionDenied
            ? 'إذن الإشعارات غير متاح؛ راجع إعدادات الجهاز.'
            : 'تعذّر جدولة التذكير على هذا الجهاز.',
      );
      return;
    }
    final updated = plan.copyWith(
      reminderEnabled: true,
      reminderHour: selectedTime.hour,
      reminderMinute: selectedTime.minute,
    );
    await QuranKhatmaStore.save(updated);
    if (!mounted) return;
    setState(() => _khatmaPlan = updated);
    _showKhatmaReminderMessage('تم تفعيل التذكير اليومي الهادئ.');
  }

  void _showKhatmaReminderMessage(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message), duration: const Duration(seconds: 3)),
    );
  }

  Future<void> _setKhatmaAutoRecordOnPositionSave(bool enabled) async {
    if (enabled) {
      final accepted = await showDialog<bool>(
            context: context,
            builder: (dialogContext) => Directionality(
              textDirection: TextDirection.rtl,
              child: AlertDialog(
                title: const Text('تأكيد التسجيل التلقائي'),
                content: const Text(
                  'لن تُحتسب الصفحة عند فتح السورة أو التمرير. ستُسجل صفحة المصحف مرة واحدة فقط عندما تضغط بنفسك على زر حفظ موضع القراءة عند آية. هل تريد تفعيل ذلك؟',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.of(dialogContext).pop(false),
                    child: const Text('إلغاء'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.of(dialogContext).pop(true),
                    child: const Text('تفعيل التسجيل'),
                  ),
                ],
              ),
            ),
          ) ??
          false;
      if (!accepted || !mounted) return;
    }
    await QuranKhatmaStore.setAutoRecordOnSaveEnabled(enabled);
    if (!mounted) return;
    setState(() => _autoRecordKhatmaOnPositionSave = enabled);
  }

  Future<void> _markWirdPage(int page) async {
    final pages = await QuranWirdStore.markPage(page);
    if (!mounted) return;
    setState(() => _wirdPagesToday = pages);
  }

  Future<void> _chooseWirdGoal() async {
    final choice = await showModalBottomSheet<int>(
      context: context,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Padding(
                padding: EdgeInsets.all(16),
                child: Text('اختر وردك اليومي (عدد الصفحات)',
                    style: TextStyle(fontWeight: FontWeight.bold)),
              ),
              for (final g in QuranWirdStore.goalChoices)
                ListTile(
                  title: Text(
                      '$g صفحة يوميًا — ختمة في ${QuranWirdStore.daysToFinish(g)} يومًا'),
                  trailing:
                      g == _wirdGoal ? const Icon(Icons.check_rounded) : null,
                  onTap: () => Navigator.of(context).pop(g),
                ),
            ],
          ),
        ),
      ),
    );
    if (choice == null) return;
    await QuranWirdStore.saveGoal(choice);
    if (!mounted) return;
    setState(() => _wirdGoal = choice);
  }

  Widget _buildWirdCard(Color accent, ThemePalette palette) {
    final done = _wirdPagesToday.length;
    final progress = (done / _wirdGoal).clamp(0.0, 1.0);
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: _readingSurface(
        palette: palette,
        borderColor: accent.withOpacity(.4),
        onTap: _chooseWirdGoal,
        padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 14, 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Icon(Icons.flag_rounded, color: accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  done >= _wirdGoal
                      ? 'أتممت وردك اليوم، تقبّل الله منك'
                      : 'وردي اليوم: ${toArabicIndicDigits(done)} من ${toArabicIndicDigits(_wirdGoal)} صفحة',
                  style: TextStyle(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 15),
                ),
              ),
              Icon(Icons.tune_rounded, color: palette.textSecondary, size: 20),
            ]),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: progress,
                minHeight: 10,
                backgroundColor: accent.withOpacity(.14),
                color: accent,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'بهذا الورد تختم المصحف في ${toArabicIndicDigits(QuranWirdStore.daysToFinish(_wirdGoal))} يومًا. اضغط لتغيير الهدف، ويُحتسب كل ما تحفظ موضعه.',
              style: TextStyle(color: palette.textSecondary, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  Future<(QuranKhatmaTargetType, int)?> _chooseKhatmaTarget(
      QuranKhatmaPlan? current) async {
    var durationSelected =
        current?.targetType == QuranKhatmaTargetType.duration;
    final controller = TextEditingController(
      text: (current?.targetValue ?? (durationSelected ? 30 : 5)).toString(),
    );
    final formKey = GlobalKey<FormState>();
    try {
      return await showDialog<(QuranKhatmaTargetType, int)>(
        context: context,
        builder: (dialogContext) => StatefulBuilder(
          builder: (context, setDialogState) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              title: Text(current == null ? 'خطة ختمة جديدة' : 'تعديل الخطة'),
              content: Form(
                key: formKey,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RadioListTile<bool>(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('مدة للختمة'),
                      value: true,
                      groupValue: durationSelected,
                      onChanged: (value) => setDialogState(
                          () => durationSelected = value ?? true),
                    ),
                    RadioListTile<bool>(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('هدف صفحات يومي'),
                      value: false,
                      groupValue: durationSelected,
                      onChanged: (value) => setDialogState(
                          () => durationSelected = value ?? false),
                    ),
                    TextFormField(
                      controller: controller,
                      keyboardType: TextInputType.number,
                      decoration: InputDecoration(
                        labelText: durationSelected
                            ? 'عدد الأيام (١–٦٠٤)'
                            : 'صفحة يوميًا (١–٦٠٤)',
                      ),
                      validator: (value) {
                        final parsed = int.tryParse(value ?? '');
                        if (parsed == null || parsed < 1 || parsed > 604) {
                          return 'أدخل عددًا من ١ إلى ٦٠٤';
                        }
                        return null;
                      },
                    ),
                    const SizedBox(height: 8),
                    const Text(
                      'تبدأ الخطة من الآن، ولا تُحتسب قراءة سابقة.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('إلغاء'),
                ),
                FilledButton(
                  onPressed: () {
                    if (!(formKey.currentState?.validate() ?? false)) return;
                    final target = int.parse(controller.text.trim());
                    Navigator.of(dialogContext).pop((
                      durationSelected
                          ? QuranKhatmaTargetType.duration
                          : QuranKhatmaTargetType.dailyPages,
                      target,
                    ));
                  },
                  child: Text(current == null ? 'ابدأ الآن' : 'متابعة'),
                ),
              ],
            ),
          ),
        ),
      );
    } finally {
      controller.dispose();
    }
  }

  Future<void> _startOrEditKhatmaPlan({bool edit = false}) async {
    final existing = edit ? _khatmaPlan : null;
    final selection = await _chooseKhatmaTarget(existing);
    if (selection == null || !mounted) return;
    if (edit) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (context) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            title: const Text('تأكيد تعديل الخطة'),
            content: const Text(
                'سيُحدّث الهدف مع الاحتفاظ بتاريخ البدء والصفحات المسجّلة. هل تتابع؟'),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('إلغاء'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: const Text('تأكيد التعديل'),
              ),
            ],
          ),
        ),
      );
      if (confirmed != true || existing == null) return;
      final updated = existing.copyWith(
        targetType: selection.$1,
        targetValue: selection.$2,
      );
      await QuranKhatmaStore.save(updated);
      if (mounted) setState(() => _khatmaPlan = updated);
      await _syncKhatmaReminder(updated);
      return;
    }
    final created = await QuranKhatmaStore.startNew(
      targetType: selection.$1,
      targetValue: selection.$2,
    );
    if (mounted) setState(() => _khatmaPlan = created);
  }

  Future<void> _toggleKhatmaPause() async {
    final plan = _khatmaPlan;
    if (plan == null || !plan.isActive) return;
    final action = plan.isPaused ? 'استئناف' : 'إيقاف مؤقت';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: Text('تأكيد $action الخطة'),
          content: Text('هل تريد $action خطة الختمة الحالية؟'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('تأكيد'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    final updated = plan.copyWith(isPaused: !plan.isPaused);
    await QuranKhatmaStore.save(updated);
    if (mounted) setState(() => _khatmaPlan = updated);
    await _syncKhatmaReminder(updated);
  }

  Future<void> _stopKhatmaPlan() async {
    final plan = _khatmaPlan;
    if (plan == null || !plan.isActive) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('إيقاف خطة الختمة؟'),
          content: const Text(
              'سيُحفظ سجلها محليًا، ولن يُحتسب أي تقدم جديد. يمكنك بدء خطة جديدة لاحقًا من الصفر.'),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('متابعة الخطة'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, true),
              child: const Text('إيقاف الخطة'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    final updated = plan.copyWith(isActive: false, isPaused: false);
    await QuranKhatmaStore.save(updated);
    if (mounted) setState(() => _khatmaPlan = updated);
    await _syncKhatmaReminder(updated);
  }

  Future<void> _syncKhatmaReminder(QuranKhatmaPlan plan) async {
    if (plan.isActive && !plan.isPaused && plan.reminderEnabled) {
      await NotificationService().scheduleKhatmaReminder(
        hour: plan.reminderHour,
        minute: plan.reminderMinute,
      );
    } else {
      await NotificationService().cancelKhatmaReminderNotification();
    }
  }

  Widget _buildKhatmaCard(Color accent, ThemePalette palette) {
    final plan = _khatmaPlan;
    if (_khatmaLoading) {
      return _readingSurface(
        palette: palette,
        child: const Center(child: CircularProgressIndicator()),
      );
    }
    if (plan == null || !plan.isActive) {
      return _readingSurface(
        palette: palette,
        borderColor: accent.withOpacity(.42),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(children: [
              Icon(Icons.auto_stories_rounded, color: accent),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  plan?.isComplete == true
                      ? 'أتممت الختمة، تقبّل الله منك'
                      : 'خطة ختمة اختيارية',
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontWeight: FontWeight.bold,
                    fontSize: 16,
                  ),
                ),
              ),
            ]),
            const SizedBox(height: 8),
            Text(
              'خطة محلية جديدة تبدأ من الصفر؛ لا تُستنتج قراءة سابقة ولا يتغير وردك اليومي.',
              style: TextStyle(color: palette.textSecondary, height: 1.5),
            ),
            const SizedBox(height: 10),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: FilledButton.icon(
                onPressed: () => _startOrEditKhatmaPlan(),
                icon: const Icon(Icons.add_rounded),
                label: const Text('ابدأ خطة ختمة جديدة'),
                style: FilledButton.styleFrom(
                  backgroundColor: accent,
                  foregroundColor: palette.onAccentColor,
                ),
              ),
            ),
          ],
        ),
      );
    }
    final pagesDone = plan.completedPages.length;
    final targetDescription = plan.targetType == QuranKhatmaTargetType.duration
        ? 'المدة: ${toArabicIndicDigits(plan.targetValue)} يومًا'
        : 'الهدف: ${toArabicIndicDigits(plan.targetValue)} صفحة يوميًا';
    final status = plan.isPaused
        ? 'الخطة متوقفة مؤقتًا'
        : 'المتبقي ${toArabicIndicDigits(plan.pagesRemaining)} صفحة';
    return _readingSurface(
      palette: palette,
      borderColor: accent.withOpacity(.55),
      padding: const EdgeInsetsDirectional.fromSTEB(16, 14, 14, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(children: [
            Icon(Icons.auto_stories_rounded, color: accent),
            const SizedBox(width: 10),
            Expanded(
              child: Text('خطة ختمتي',
                  style: TextStyle(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.bold,
                      fontSize: 16)),
            ),
            Text(targetDescription,
                style: TextStyle(color: palette.textSecondary, fontSize: 12)),
          ]),
          const SizedBox(height: 11),
          Text(
            '$status • ${toArabicIndicDigits(pagesDone)} من ${toArabicIndicDigits(QuranKhatmaPlan.totalPages)} صفحة فريدة',
            style: TextStyle(color: palette.textPrimary, fontSize: 13),
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: plan.progress,
              minHeight: 9,
              backgroundColor: accent.withOpacity(.14),
              color: accent,
            ),
          ),
          const SizedBox(height: 7),
          Text(
            'التسجيل يدوي من زر «حفظ الموضع» داخل الصفحة. الأيام المتبقية من المدة المستهدفة: ${toArabicIndicDigits(plan.estimatedDaysRemaining)} يومًا.',
            style: TextStyle(color: palette.textSecondary, fontSize: 12),
          ),
          const SizedBox(height: 8),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: _autoRecordKhatmaOnPositionSave,
            onChanged: _setKhatmaAutoRecordOnPositionSave,
            title: const Text('احتساب الصفحة عند حفظ موضع الآية'),
            subtitle: const Text(
              'اختياري. فتح السورة أو التمرير لا يسجل تقدمًا؛ كل صفحة تُحسب مرة واحدة.',
            ),
          ),
          SwitchListTile.adaptive(
            contentPadding: EdgeInsets.zero,
            dense: true,
            value: !kIsWeb && plan.reminderEnabled,
            onChanged: kIsWeb || (plan.isPaused && !plan.reminderEnabled)
                ? null
                : _toggleKhatmaReminder,
            title: const Text(kIsWeb
                ? 'تذكير الختمة (غير متاح على الويب)'
                : 'تذكير يومي بالختمة'),
            subtitle: Text(
              kIsWeb
                  ? 'التذكير المحلي متاح على Android وiOS فقط.'
                  : plan.isPaused
                      ? 'التذكير موقوف مع الخطة مؤقتًا.'
                      : plan.reminderEnabled
                          ? 'إشعار هادئ يوميًا الساعة ${TimeOfDay(hour: plan.reminderHour, minute: plan.reminderMinute).format(context)}.'
                          : 'اختياري، بإشعار صامت وفي الوقت الذي تختاره.',
            ),
          ),
          if (plan.reminderEnabled && !kIsWeb)
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: TextButton.icon(
                onPressed:
                    plan.isPaused ? null : () => _toggleKhatmaReminder(true),
                icon: const Icon(Icons.schedule_rounded, size: 18),
                label: const Text('تغيير وقت التذكير'),
              ),
            ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              TextButton.icon(
                onPressed: () => _startOrEditKhatmaPlan(edit: true),
                icon: const Icon(Icons.edit_outlined, size: 18),
                label: const Text('تعديل'),
              ),
              TextButton.icon(
                onPressed: _toggleKhatmaPause,
                icon: Icon(plan.isPaused
                    ? Icons.play_arrow_rounded
                    : Icons.pause_rounded),
                label: Text(plan.isPaused ? 'استئناف' : 'إيقاف مؤقت'),
              ),
              TextButton.icon(
                onPressed: _stopKhatmaPlan,
                icon: const Icon(Icons.stop_circle_outlined, size: 18),
                label: const Text('إيقاف الخطة'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Future<void> _loadBookmarks() async {
    final loaded = await QuranBookmarksStore.load();
    if (!mounted) return;
    setState(() => _bookmarks = loaded);
  }

  Future<bool> _persistBookmarks(List<QuranBookmark> updated) async {
    if (_bookmarkSaving) return false;
    setState(() => _bookmarkSaving = true);
    try {
      final snapshot = updated.take(QuranBookmarksStore.maxBookmarks).toList();
      await QuranBookmarksStore.save(snapshot);
      if (!mounted) return false;
      setState(() => _bookmarks = snapshot);
      return true;
    } catch (_) {
      if (mounted) {
        _showKhatmaReminderMessage(
            'تعذّر حفظ العلامات المرجعية. لم تُغيّر قائمتك؛ حاول مرة أخرى.');
      }
      return false;
    } finally {
      if (mounted) setState(() => _bookmarkSaving = false);
    }
  }

  Future<void> _toggleBookmark(QuranSurah surah, QuranAyah ayah) async {
    if (_bookmarkSaving) return;
    final bookmark = QuranBookmark(
      surahNumber: surah.number,
      ayahNumber: ayah.number,
      surahName: surah.cleanName,
      savedAt: DateTime.now(),
    );
    final existed = _bookmarks.any((b) => b.id == bookmark.id);
    final updated = QuranBookmarksStore.toggle(_bookmarks, bookmark);
    final saved = await _persistBookmarks(updated);
    if (!mounted || !saved) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(existed
          ? 'أُزيلت العلامة المرجعية'
          : 'أُضيفت علامة مرجعية: سورة ${surah.cleanName} • الآية ${ayah.number}'),
      duration: const Duration(seconds: 2),
    ));
  }

  void _showBookmarksSheet(List<QuranSurah> allSurahs) {
    final searchController = TextEditingController();
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetContext) => StatefulBuilder(
        builder: (context, setSheetState) {
          final theme = Theme.of(context);
          final query = searchController.text;
          final visibleBookmarks = _bookmarks
              .where((bookmark) => _bookmarkMatchesSearch(bookmark, query))
              .toList();
          return Directionality(
            textDirection: TextDirection.rtl,
            child: SizedBox(
              height: MediaQuery.of(context).size.height * .7,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 12, 8),
                    child: Row(children: [
                      Expanded(
                        child: Text('علاماتي المرجعية',
                            style: theme.textTheme.titleMedium
                                ?.copyWith(fontWeight: FontWeight.bold)),
                      ),
                      IconButton(
                        tooltip: 'إغلاق',
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () => Navigator.of(sheetContext).pop(),
                      ),
                    ]),
                  ),
                  Padding(
                    padding:
                        const EdgeInsetsDirectional.fromSTEB(16, 0, 16, 10),
                    child: TextField(
                      key: const ValueKey('quran_bookmark_search'),
                      controller: searchController,
                      textDirection: TextDirection.rtl,
                      textInputAction: TextInputAction.search,
                      onChanged: (_) => setSheetState(() {}),
                      decoration: InputDecoration(
                        hintText: 'ابحث باسم السورة أو مرجع الآية',
                        prefixIcon: const Icon(Icons.search_rounded),
                        suffixIcon: query.isEmpty
                            ? null
                            : IconButton(
                                tooltip: 'مسح بحث العلامات',
                                icon: const Icon(Icons.clear_rounded),
                                onPressed: () {
                                  searchController.clear();
                                  setSheetState(() {});
                                },
                              ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: _bookmarks.isEmpty
                        ? const Center(
                            child: Padding(
                              padding: EdgeInsets.all(24),
                              child: Text(
                                'لا توجد علامات بعد. اضغط على أيقونة النجمة بجانب أي آية لحفظها هنا.',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          )
                        : visibleBookmarks.isEmpty
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(Icons.search_off_rounded,
                                          size: 38),
                                      const SizedBox(height: 10),
                                      const Text('لا توجد علامات مطابقة'),
                                      const SizedBox(height: 8),
                                      TextButton.icon(
                                        onPressed: () {
                                          searchController.clear();
                                          setSheetState(() {});
                                        },
                                        icon: const Icon(Icons.refresh_rounded),
                                        label: const Text('مسح البحث'),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            : ListView.builder(
                                itemCount: visibleBookmarks.length,
                                itemBuilder: (context, index) {
                                  final b = visibleBookmarks[index];
                                  return ListTile(
                                    leading: const Icon(Icons.star_rounded),
                                    title: Text(
                                        'سورة ${b.surahName} • الآية ${toArabicIndicDigits(b.ayahNumber)}'),
                                    onTap: () {
                                      final idx = (b.surahNumber - 1)
                                          .clamp(0, allSurahs.length - 1);
                                      Navigator.of(sheetContext).pop();
                                      _openSurah(allSurahs[idx],
                                          highlightAyah: b.ayahNumber);
                                    },
                                    trailing: IconButton(
                                      tooltip: 'حذف العلامة',
                                      icon: const Icon(
                                          Icons.delete_outline_rounded),
                                      onPressed: () async {
                                        if (_bookmarkSaving) return;
                                        final updated = _bookmarks
                                            .where((x) => x.id != b.id)
                                            .toList();
                                        final saving =
                                            _persistBookmarks(updated);
                                        setSheetState(() {});
                                        await saving;
                                        if (sheetContext.mounted) {
                                          setSheetState(() {});
                                        }
                                      },
                                    ),
                                  );
                                },
                              ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    ).whenComplete(searchController.dispose);
  }

  Future<void> _saveReadingBookmark(
    int surahNumber,
    int ayahNumber, {
    int? pageToRecord,
    bool recordKhatmaExplicitly = false,
  }) {
    final operation = _positionWriteQueue.then<void>((_) =>
        _persistReadingPosition(surahNumber, ayahNumber,
            pageToRecord: pageToRecord,
            recordKhatmaExplicitly: recordKhatmaExplicitly));
    _positionWriteQueue = operation.then<void>(
      (_) {},
      onError: (Object error, StackTrace stackTrace) {},
    );
    return operation;
  }

  Future<void> _persistReadingPosition(
    int surahNumber,
    int ayahNumber, {
    int? pageToRecord,
    bool recordKhatmaExplicitly = false,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final savedSurah = await prefs.setInt('quran_last_surah', surahNumber);
      final savedAyah = await prefs.setInt('quran_last_ayah', ayahNumber);
      if (!savedSurah || !savedAyah) {
        throw StateError('Reading position could not be saved');
      }
    } catch (_) {
      if (mounted) {
        _showKhatmaReminderMessage('تعذّر حفظ موضع القراءة. حاول مرة أخرى.');
      }
      return;
    }
    if (!mounted) return;
    setState(() {
      _lastReadSurah = surahNumber;
      _lastReadAyah = ayahNumber;
      _highlightedAyahNumber = ayahNumber;
    });
    if (pageToRecord != null) {
      try {
        await _markWirdPage(pageToRecord);
      } catch (_) {
        if (mounted) {
          _showKhatmaReminderMessage(
              'تم حفظ موضع القراءة، لكن تعذّر تحديث ورد اليوم. حاول حفظ الصفحة مرة أخرى.');
        }
        return;
      }
    }
    if (pageToRecord != null &&
        (recordKhatmaExplicitly || _autoRecordKhatmaOnPositionSave)) {
      final plan = _khatmaPlan;
      final canRecord = plan != null && plan.isActive && !plan.isPaused;
      if (canRecord) await _recordKhatmaPage(pageToRecord);
      if (mounted) {
        _showKhatmaReminderMessage(
          canRecord
              ? 'تم حفظ موضع القراءة. الصفحة تُسجل مرة واحدة فقط ضمن خطة الختمة.'
              : 'تم حفظ موضع القراءة. لا يُسجل تقدم الختمة إلا أثناء خطة نشطة.',
        );
      }
    } else if (mounted) {
      _showKhatmaReminderMessage(pageToRecord == null
          ? 'تم حفظ موضع القراءة.'
          : 'تم حفظ موضع القراءة واحتساب الصفحة في ورد اليوم.');
    }
  }

  Future<void> _saveSettingsPrefs() async {
    try {
      await QuranReadingPreferencesStore.save(QuranReadingPreferences(
        fontSize: _fontSize,
        lineSpacing: _lineSpacing,
      ));
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('quran_mushaf_mode', _mushafContinuousMode);
      await prefs.setBool('quran_use_amiri_font', _useTraditionalMushafFont);
    } catch (_) {}
  }

  Future<void> _showReadingSettings() async {
    var draft = QuranReadingPreferences(
      fontSize: _fontSize,
      lineSpacing: _lineSpacing,
    ).validated;
    final sample = _activeSurah?.ayahs.first.text ?? 'نص معاينة القراءة';
    final applied = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) => StatefulBuilder(
        builder: (sheetContext, setSheetState) {
          final settings = Provider.of<SettingsProvider>(sheetContext);
          final palette = IslamicTheme.getThemeOption(settings.selectedTheme)
              .resolve(isNight: settings.isNightEffective);
          final readerFont =
              _useTraditionalMushafFont ? 'Amiri' : settings.selectedFont;
          return Directionality(
            textDirection: TextDirection.rtl,
            child: FirdawsModalSheet(
              key: const ValueKey('quran_reading_settings_sheet'),
              title: 'إعدادات القراءة',
              subtitle: 'معاينة مباشرة لحجم الخط وتباعد السطور',
              maxHeightFactor: .78,
              onClose: () => Navigator.of(sheetContext).pop(false),
              footer: Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      key: const ValueKey('quran_reading_settings_cancel'),
                      onPressed: () => Navigator.of(sheetContext).pop(false),
                      child: const Text('إلغاء'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: FilledButton(
                      key: const ValueKey('quran_reading_settings_apply'),
                      onPressed: () => Navigator.of(sheetContext).pop(true),
                      child: const Text('تطبيق'),
                    ),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _readingSurface(
                    palette: palette,
                    borderColor: palette.accentColor.withOpacity(.42),
                    child: SelectableText(
                      '$sample ﴿١﴾',
                      key: const ValueKey('quran_reading_settings_preview'),
                      textAlign: TextAlign.right,
                      textDirection: TextDirection.rtl,
                      style: TextStyle(
                        fontFamily: readerFont,
                        color: palette.textPrimary,
                        fontSize: draft.fontSize,
                        height: draft.lineSpacing,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'حجم الخط: ${draft.fontSize.toStringAsFixed(0)}',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Slider(
                    key: const ValueKey('quran_reading_font_slider'),
                    min: QuranReadingPreferences.minFontSize,
                    max: QuranReadingPreferences.maxFontSize,
                    divisions: 20,
                    value: draft.fontSize,
                    label: draft.fontSize.toStringAsFixed(0),
                    onChanged: (value) => setSheetState(() {
                      draft = draft.copyWith(fontSize: value).validated;
                    }),
                  ),
                  Text(
                    'تباعد السطور: ${draft.lineSpacing.toStringAsFixed(2)}',
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  Slider(
                    key: const ValueKey('quran_reading_spacing_slider'),
                    min: QuranReadingPreferences.minLineSpacing,
                    max: QuranReadingPreferences.maxLineSpacing,
                    divisions: 24,
                    value: draft.lineSpacing,
                    label: draft.lineSpacing.toStringAsFixed(2),
                    onChanged: (value) => setSheetState(() {
                      draft = draft.copyWith(lineSpacing: value).validated;
                    }),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (applied != true || !mounted) return;
    final validated = draft.validated;
    setState(() {
      _fontSize = validated.fontSize;
      _lineSpacing = validated.lineSpacing;
    });
    await _saveSettingsPrefs();
  }

  FirdawsShareContent _ayahShareContent(QuranSurah surah, QuranAyah ayah) {
    return FirdawsShareContent.forQuranAyah(
      surah: surah,
      ayah: ayah,
    );
  }

  Future<void> _copyAyah(QuranSurah surah, QuranAyah ayah) async {
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final palette = IslamicTheme.getThemeOption(settings.selectedTheme)
        .resolve(isNight: settings.isNightEffective);
    final copied = await ContentSharingService.copy(
      _ayahShareContent(surah, ayah),
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      backgroundColor: palette.cardColor,
      content: Text(
        copied
            ? 'تم نسخ الآية والمرجع الكامل ✓'
            : 'تعذّر نسخ الآية؛ حاول مرة أخرى.',
        style: TextStyle(color: palette.textPrimary),
      ),
      duration: const Duration(seconds: 2),
    ));
  }

  void _shareAyah(QuranSurah surah, QuranAyah ayah) {
    showFirdawsShareSheet(context, _ayahShareContent(surah, ayah));
  }

  void _listenToSurah(QuranSurah surah) {
    final player = Provider.of<AudioPlayerProvider>(context, listen: false);
    if (player.currentSurahNumber == surah.number) {
      player.togglePlay();
    } else {
      player.playSurahByNumber(surah.number);
    }
  }

  void _showAyahQuickActions(QuranSurah surah, QuranAyah ayah) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetContext) {
        void dispatch(VoidCallback action) {
          Navigator.of(sheetContext).pop();
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) action();
          });
        }

        return Directionality(
          textDirection: TextDirection.rtl,
          child: FirdawsModalSheet(
            key: const ValueKey('quran_ayah_quick_actions'),
            title: 'خيارات الآية',
            subtitle:
                'سورة ${surah.cleanName} • الآية ${toArabicIndicDigits(ayah.number)}',
            maxHeightFactor: .66,
            onClose: () => Navigator.of(sheetContext).pop(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                OutlinedButton.icon(
                  key: const ValueKey('quran_quick_share'),
                  onPressed: () => dispatch(() => _shareAyah(surah, ayah)),
                  icon: const Icon(Icons.ios_share_rounded),
                  label: const Text('مشاركة الآية'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('quran_quick_copy'),
                  onPressed: () => dispatch(() => _copyAyah(surah, ayah)),
                  icon: const Icon(Icons.copy_rounded),
                  label: const Text('نسخ الآية'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('quran_quick_save_position'),
                  onPressed: () => dispatch(() => _saveReadingBookmark(
                        surah.number,
                        ayah.number,
                        pageToRecord: ayah.page,
                      )),
                  icon: const Icon(Icons.bookmark_add_outlined),
                  label: const Text('حفظ موضع القراءة'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('quran_quick_tafsir'),
                  onPressed: () =>
                      dispatch(() => _showAyahTafsirModal(surah, ayah)),
                  icon: const Icon(Icons.menu_book_outlined),
                  label: const Text('فتح التفسير'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('quran_quick_listen'),
                  onPressed: () => dispatch(() => _listenToSurah(surah)),
                  icon: const Icon(Icons.play_circle_outline_rounded),
                  label: const Text('استماع'),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _setFocusReadingMode(bool enabled) async {
    if (!mounted) return;
    setState(() => _focusReadingMode = enabled);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool('quran_focus_reading_mode', enabled);
    } catch (_) {}
  }

  String _normalizeBookmarkSearch(String input) {
    final normalized = normalizeArabicForSearch(input);
    return normalized.replaceAllMapped(
      RegExp(r'[٠-٩۰-۹]'),
      (match) {
        const arabic = '٠١٢٣٤٥٦٧٨٩';
        const persian = '۰۱۲۳۴۵۶۷۸۹';
        final value = match.group(0)!;
        final arabicIndex = arabic.indexOf(value);
        if (arabicIndex >= 0) return '$arabicIndex';
        return '${persian.indexOf(value)}';
      },
    );
  }

  String _bookmarkSearchText(String input) => _normalizeBookmarkSearch(input)
      .replaceAll(RegExp(r'[\s:،,؛;./\\\-]+'), ' ')
      .trim();

  bool _bookmarkMatchesSearch(QuranBookmark bookmark, String query) {
    final normalizedQuery = _bookmarkSearchText(query);
    if (normalizedQuery.isEmpty) return true;
    final surah = _normalizeBookmarkSearch(bookmark.surahName);
    final ayah = bookmark.ayahNumber.toString();
    final number = bookmark.surahNumber.toString();
    final candidates = [
      surah,
      'سورة $surah',
      '$surah $ayah',
      'سورة $surah $ayah',
      '$surah $number $ayah',
      '$number $ayah',
      'آية $ayah',
    ].map(_bookmarkSearchText);
    return candidates.any((candidate) => candidate.contains(normalizedQuery));
  }

  Future<void> _loadQuranData() async {
    try {
      final surahs = await QuranRepository.loadCompleteQuran();
      if (!mounted) return;
      QuranSurah? initial;
      if (widget.initialSurahNumber != null) {
        final idx =
            (widget.initialSurahNumber! - 1).clamp(0, surahs.length - 1);
        initial = surahs[idx];
      }
      setState(() {
        _surahs = surahs;
        _activeSurah = initial;
        _highlightedAyahNumber =
            widget.initialAyahNumber ?? widget.initialHighlightAyah;
      });
      final initialAyah =
          widget.initialAyahNumber ?? widget.initialHighlightAyah;
      if (initial != null && initialAyah != null) {
        final startSurah = initial;
        final targetAyah = initialAyah.clamp(1, startSurah.ayahs.length);
        WidgetsBinding.instance.addPostFrameCallback((_) async {
          await _scrollToAyah(startSurah, targetAyah);
          if (widget.openTafsirOnStart &&
              widget.initialHighlightAyah != null &&
              mounted) {
            final ayahObj = startSurah.ayahs[targetAyah - 1];
            _showAyahTafsirModal(startSurah, ayahObj);
          }
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = 'تعذر تحميل بيانات المصحف الشريف: $e';
      });
    }
  }

  List<List<QuranAyah>> _groupPagesForSurah(QuranSurah surah) {
    final pages = <List<QuranAyah>>[];
    for (final ayah in surah.ayahs) {
      if (pages.isEmpty || pages.last.first.page != ayah.page) {
        pages.add([ayah]);
      } else {
        pages.last.add(ayah);
      }
    }
    return pages;
  }

  bool _isActiveReadingBox(RenderObject? box) {
    if (box is! RenderBox || !box.attached || !box.hasSize) return false;
    RenderObject? node = box;
    while (node != null) {
      final data = node.parentData;
      if (data is SliverMultiBoxAdaptorParentData && data.keptAlive) {
        return false;
      }
      node = node.parent;
    }
    return true;
  }

  Future<void> _scrollToAyah(QuranSurah surah, int targetAyah) async {
    if (!mounted) return;
    final pageMode = _mushafContinuousMode;
    final clamped = targetAyah.clamp(1, surah.ayahs.length);
    final ayahObj = surah.ayahs[clamped - 1];
    final targetKey = pageMode
        ? _readingItemKey('page_${surah.number}_${ayahObj.page}')
        : _readingItemKey('ayah_${surah.number}_$clamped');

    if (targetKey.currentContext != null) {
      await Scrollable.ensureVisible(
        targetKey.currentContext!,
        alignment: 0.14,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
      return;
    }

    if (!_readerScrollController.hasClients) return;
    final pages = _groupPagesForSurah(surah);
    int targetItemIndex = clamped;
    if (pageMode) {
      final pIdx = pages.indexWhere((pg) => pg.any((a) => a.number == clamped));
      targetItemIndex = (pIdx < 0 ? 0 : pIdx) + 1;
    }
    final approxExtent = pageMode ? 310.0 : 180.0;
    double nextOffset = targetItemIndex * approxExtent;
    double lowerOffset = 0;
    double? upperOffset;
    // Verse/page heights vary with the text and accessibility settings. Refine
    // the jump from mounted items rather than relying on one fixed estimate.
    // This is bounded and never saves a position or records reading progress.
    for (var attempt = 0; attempt < 16; attempt++) {
      if (!mounted ||
          !_readerScrollController.hasClients ||
          _activeSurah?.number != surah.number ||
          pageMode != _mushafContinuousMode) {
        return;
      }
      final position = _readerScrollController.position;
      _readerScrollController.jumpTo(
        nextOffset.clamp(0.0, position.maxScrollExtent).toDouble(),
      );
      await Future<void>.delayed(const Duration(milliseconds: 60));
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted ||
          !_readerScrollController.hasClients ||
          _activeSurah?.number != surah.number ||
          pageMode != _mushafContinuousMode) {
        return;
      }
      final targetContext = targetKey.currentContext;
      if (targetContext != null &&
          targetContext.mounted &&
          _isActiveReadingBox(targetContext.findRenderObject())) {
        await Scrollable.ensureVisible(
          targetContext,
          alignment: 0.14,
          duration: const Duration(milliseconds: 320),
          curve: Curves.easeOutCubic,
        );
        return;
      }

      final current = _readerScrollController.position;
      final storageContext = current.context.storageContext;
      if (!storageContext.mounted) return;
      final viewport = storageContext.findRenderObject();
      final viewportTop =
          viewport is RenderBox ? viewport.localToGlobal(Offset.zero).dy : 0.0;
      int? nearestIndex;
      double nearestTop = 0;
      double totalHeight = 0;
      var measuredCount = 0;
      final itemCount = pageMode ? pages.length : surah.ayahs.length;
      for (var index = 1; index <= itemCount; index++) {
        final key = pageMode
            ? _readingItemKey(
                'page_${surah.number}_${pages[index - 1].first.page}')
            : _readingItemKey('ayah_${surah.number}_$index');
        final box = key.currentContext?.findRenderObject();
        if (box is! RenderBox || !_isActiveReadingBox(box)) continue;
        totalHeight += box.size.height;
        measuredCount++;
        if (nearestIndex == null ||
            (index - targetItemIndex).abs() <
                (nearestIndex - targetItemIndex).abs()) {
          nearestIndex = index;
          nearestTop =
              current.pixels + box.localToGlobal(Offset.zero).dy - viewportTop;
        }
      }
      if (nearestIndex == null || measuredCount == 0) return;
      if (nearestIndex < targetItemIndex) {
        lowerOffset = current.pixels;
      } else {
        upperOffset = current.pixels;
      }
      final measuredExtent = totalHeight / measuredCount;
      final estimate =
          nearestTop + (targetItemIndex - nearestIndex) * measuredExtent;
      final lower = lowerOffset.clamp(0.0, current.maxScrollExtent).toDouble();
      final upper = (upperOffset ?? current.maxScrollExtent)
          .clamp(lower, current.maxScrollExtent)
          .toDouble();
      nextOffset = estimate.clamp(lower, upper).toDouble();
      if ((nextOffset - current.pixels).abs() < 1) {
        nextOffset = nearestIndex < targetItemIndex
            ? (current.pixels + current.viewportDimension * .8)
                .clamp(0.0, current.maxScrollExtent)
                .toDouble()
            : (current.pixels - current.viewportDimension * .8)
                .clamp(0.0, current.maxScrollExtent)
                .toDouble();
      }
    }
  }

  void _openSurah(QuranSurah surah, {int? highlightAyah}) {
    setState(() {
      _activeSurah = surah;
      _highlightedAyahNumber = highlightAyah;
    });
    try {
      Provider.of<FirdawsUserProvider>(context, listen: false)
          .recordSurahRead(surah.number);
    } catch (_) {}
    if (highlightAyah != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _scrollToAyah(surah, highlightAyah);
      });
    } else if (_readerScrollController.hasClients) {
      _readerScrollController.jumpTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final settings = Provider.of<SettingsProvider>(context);
    final player = Provider.of<AudioPlayerProvider>(context);
    final palette = IslamicTheme.getThemeOption(settings.selectedTheme)
        .resolve(isNight: settings.isNightEffective);

    return Scaffold(
      backgroundColor: palette.scaffoldColor,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(palette, settings, player),
            Expanded(
                child: _buildBodyContent(
                    palette, settings, player, palette.accentColor)),
            if (!(_focusReadingMode && _activeSurah != null))
              PersistentAudioPlayerBar(
                themeOption:
                    IslamicTheme.getThemeOption(settings.selectedTheme),
                isNightMode: settings.isNightEffective,
                onOpenDrawer: () => Navigator.of(context).pop(),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(
    ThemePalette palette,
    SettingsProvider settings,
    AudioPlayerProvider player,
  ) {
    final inSurahView = _activeSurah != null;
    final accent = palette.accentColor;
    if (inSurahView && _focusReadingMode) {
      return Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: palette.cardColor,
          border: Border(bottom: BorderSide(color: palette.dividerColor)),
        ),
        padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 8, 4),
        child: Row(
          children: [
            IconButton(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              tooltip: 'العودة إلى فهرس السور',
              icon: Icon(Icons.arrow_back_rounded, color: accent),
              onPressed: () {
                _setFocusReadingMode(false);
                setState(() => _activeSurah = null);
              },
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'سورة ${_activeSurah!.cleanName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'وضع التركيز • ${_activeSurah!.isMakki ? 'مكية' : 'مدنية'} • ${toArabicIndicDigits(_activeSurah!.versesCount)} آية',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style:
                        TextStyle(color: palette.textSecondary, fontSize: 12),
                  ),
                ],
              ),
            ),
            if (player.currentAudioId != null && !player.isLoading)
              IconButton(
                constraints: const BoxConstraints(minWidth: 40, minHeight: 40),
                tooltip: player.isPlaying
                    ? 'إيقاف التلاوة مؤقتًا'
                    : 'استئناف التلاوة',
                icon: Icon(
                  player.isPlaying
                      ? Icons.pause_rounded
                      : Icons.play_arrow_rounded,
                  color: accent,
                  size: 21,
                ),
                onPressed: player.togglePlay,
              ),
            IconButton(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              tooltip: 'الخروج من وضع التركيز',
              icon: Icon(Icons.fullscreen_exit_rounded, color: accent),
              onPressed: () => _setFocusReadingMode(false),
            ),
          ],
        ),
      );
    }
    final title =
        inSurahView ? 'سورة ${_activeSurah!.cleanName}' : 'المصحف الشريف';
    final subtitle = inSurahView
        ? '${_activeSurah!.isMakki ? 'مكية' : 'مدنية'} • ${toArabicIndicDigits(_activeSurah!.versesCount)} آية'
        : 'قراءة القرآن الكريم';

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: palette.cardColor,
        border: Border(bottom: BorderSide(color: palette.dividerColor)),
      ),
      padding: const EdgeInsetsDirectional.fromSTEB(8, 4, 12, 4),
      child: Row(
        children: [
          IconButton(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            tooltip: inSurahView ? 'العودة إلى فهرس السور' : 'رجوع',
            icon: Icon(
              inSurahView ? Icons.menu_book_rounded : Icons.arrow_back_rounded,
              color: accent,
            ),
            onPressed: () {
              if (inSurahView) {
                setState(() => _activeSurah = null);
              } else {
                Navigator.of(context).pop();
              }
            },
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.textPrimary,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: palette.textSecondary, fontSize: 12),
                ),
              ],
            ),
          ),
          if (inSurahView) ...[
            IconButton(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              tooltip:
                  _mushafContinuousMode ? 'عرض آية بآية' : 'عرض صفحات المصحف',
              icon: Icon(
                _mushafContinuousMode
                    ? Icons.view_agenda_outlined
                    : Icons.auto_stories_rounded,
                color: accent,
              ),
              onPressed: () {
                setState(() => _mushafContinuousMode = !_mushafContinuousMode);
                _saveSettingsPrefs();
              },
            ),
            IconButton(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              tooltip: 'استماع لتلاوة السورة',
              icon: Icon(
                player.currentSurahNumber == _activeSurah!.number &&
                        player.isPlaying
                    ? Icons.pause_circle_filled_rounded
                    : Icons.play_circle_fill_rounded,
                color: accent,
                size: 27,
              ),
              onPressed: () {
                if (player.currentSurahNumber == _activeSurah!.number) {
                  player.togglePlay();
                } else {
                  player.playSurahByNumber(_activeSurah!.number);
                }
              },
            ),
          ] else ...[
            IconButton(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              tooltip: 'إدارة التنزيلات الصوتية',
              icon: Icon(Icons.download_for_offline_outlined, color: accent),
              onPressed: () => showAudioDownloadManagerSheet(context),
            ),
            IconButton(
              constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
              tooltip: 'إغلاق المصحف',
              icon: Icon(Icons.close_rounded, color: palette.textSecondary),
              onPressed: () => Navigator.of(context).pop(),
            ),
          ],
        ],
      ),
    );
  }

  Widget _readingSurface({
    required Widget child,
    required ThemePalette palette,
    EdgeInsetsGeometry padding = const EdgeInsets.all(16),
    EdgeInsetsGeometry margin = const EdgeInsets.only(bottom: 12),
    VoidCallback? onTap,
    VoidCallback? onLongPress,
    Key? key,
    double radius = 20,
    Color? borderColor,
  }) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(color: borderColor ?? palette.dividerColor),
    );
    return Container(
      key: key,
      margin: margin,
      decoration: BoxDecoration(
        color: palette.cardColor,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(color: borderColor ?? palette.dividerColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        color: palette.cardColor,
        shape: shape,
        child: InkWell(
          onTap: onTap,
          onLongPress: onLongPress,
          customBorder: shape,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }

  Widget _buildBodyContent(
    ThemePalette palette,
    SettingsProvider settings,
    AudioPlayerProvider player,
    Color accent,
  ) {
    if (_loadError != null) {
      return SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: _readingSurface(
              palette: palette,
              margin: const EdgeInsets.symmetric(vertical: 32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.cloud_off_rounded, color: accent, size: 42),
                  const SizedBox(height: 14),
                  Text(
                    'تعذّر فتح المصحف',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 19,
                        fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _loadError!,
                    textAlign: TextAlign.center,
                    softWrap: true,
                    style: TextStyle(color: palette.textSecondary, height: 1.5),
                  ),
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _loadQuranData,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('إعادة المحاولة'),
                    style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: palette.onAccentColor),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    if (_surahs == null) {
      return Center(
        child: _readingSurface(
          palette: palette,
          margin: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              CircularProgressIndicator(color: accent),
              const SizedBox(height: 16),
              Text(
                'جارٍ تحميل بيانات المصحف…',
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.textPrimary, fontSize: 15),
              ),
            ],
          ),
        ),
      );
    }

    if (_activeSurah != null) {
      return _buildSurahReaderView(_activeSurah!, palette, settings, player);
    }
    return _buildSurahIndexView(_surahs!, palette, player);
  }

  Widget _buildSurahIndexView(
    List<QuranSurah> allSurahs,
    ThemePalette palette,
    AudioPlayerProvider player,
  ) {
    final accent = palette.accentColor;
    final normQuery = normalizeArabicForSearch(_searchQuery);
    final settings = Provider.of<SettingsProvider>(context, listen: false);
    final filteredSurahs = allSurahs.where((s) {
      if (_filterType == 'makki' && !s.isMakki) return false;
      if (_filterType == 'madani' && s.isMakki) return false;
      if (_filterType == 'short' && s.number < 78) return false;
      if (normQuery.isEmpty) return true;
      return s.normalizedName.contains(normQuery) ||
          s.number.toString() == _searchQuery.trim();
    }).toList();
    final ayahHits = normQuery.length >= 2
        ? QuranRepository.searchInsideAyahs(allSurahs, _searchQuery, limit: 25)
        : const <QuranSearchHit>[];
    final lastSurahObj = (_lastReadSurah != null &&
            _lastReadSurah! >= 1 &&
            _lastReadSurah! <= allSurahs.length)
        ? allSurahs[_lastReadSurah! - 1]
        : null;
    final totalAyahs =
        allSurahs.fold<int>(0, (sum, surah) => sum + surah.ayahs.length);

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 28),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1040),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ParadiseHero(
                  title: 'المصحف الشريف',
                  subtitle:
                      'ابحث عن سورة أو آية، ثم تابع القراءة أو استمع إلى التلاوة.',
                  imageAsset:
                      FirdawsParadiseRegistry.imageFor(settings.selectedTheme),
                  minHeight: 218,
                  footer: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _indexMetric(
                          '${toArabicIndicDigits(allSurahs.length)} سورة',
                          Icons.menu_book_outlined),
                      _indexMetric('${toArabicIndicDigits(totalAyahs)} آية',
                          Icons.format_align_right_rounded),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                if (lastSurahObj != null && _searchQuery.isEmpty)
                  _readingSurface(
                    palette: palette,
                    borderColor: accent.withOpacity(.65),
                    onTap: () =>
                        _openSurah(lastSurahObj, highlightAyah: _lastReadAyah),
                    padding:
                        const EdgeInsetsDirectional.fromSTEB(16, 15, 14, 15),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                color: accent.withOpacity(.12),
                                borderRadius: BorderRadius.circular(16),
                              ),
                              child:
                                  Icon(Icons.bookmark_rounded, color: accent),
                            ),
                            const SizedBox(width: 13),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text('موضع القراءة المحفوظ',
                                      style: TextStyle(
                                          color: palette.textSecondary,
                                          fontSize: 12)),
                                  const SizedBox(height: 3),
                                  Text(
                                    'سورة ${lastSurahObj.cleanName} • الآية ${toArabicIndicDigits(_lastReadAyah ?? 1)}',
                                    softWrap: true,
                                    style: TextStyle(
                                        color: palette.textPrimary,
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: FilledButton.icon(
                            onPressed: () => _openSurah(lastSurahObj,
                                highlightAyah: _lastReadAyah),
                            icon:
                                const Icon(Icons.play_arrow_rounded, size: 18),
                            label: const Text('متابعة القراءة'),
                            style: FilledButton.styleFrom(
                              backgroundColor: accent,
                              foregroundColor: palette.onAccentColor,
                              minimumSize: const Size(44, 44),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                _readingSurface(
                  palette: palette,
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Icon(Icons.record_voice_over_rounded,
                              color: accent, size: 21),
                          const SizedBox(width: 9),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('القارئ',
                                    style: TextStyle(
                                        color: palette.textPrimary,
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold)),
                                Text('اختر التلاوة الصوتية',
                                    style: TextStyle(
                                        color: palette.textSecondary,
                                        fontSize: 12)),
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        padding: const EdgeInsetsDirectional.only(
                            start: 12, end: 10),
                        decoration: BoxDecoration(
                          color: palette.elevatedCardColor,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: palette.dividerColor),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<ReciterInfo>(
                            value: player.selectedReciter,
                            isExpanded: true,
                            dropdownColor: palette.cardColor,
                            icon:
                                Icon(Icons.expand_more_rounded, color: accent),
                            items: IslamicAudioLibrary.reciters
                                .map((r) => DropdownMenuItem(
                                      value: r,
                                      child: Text(r.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                              color: palette.textPrimary,
                                              fontSize: 14)),
                                    ))
                                .toList(),
                            onChanged: (r) {
                              if (r != null) player.selectReciter(r);
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                _buildKhatmaCard(accent, palette),
                _buildWirdCard(accent, palette),
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: TextButton.icon(
                    onPressed: () => _showBookmarksSheet(allSurahs),
                    icon: Icon(Icons.star_rounded, color: accent),
                    label: Text(
                        'علاماتي المرجعية (${toArabicIndicDigits(_bookmarks.length)})',
                        style: TextStyle(color: accent)),
                    style:
                        TextButton.styleFrom(minimumSize: const Size(44, 44)),
                  ),
                ),
                _readingSurface(
                  palette: palette,
                  margin: const EdgeInsets.only(bottom: 14),
                  padding: const EdgeInsetsDirectional.fromSTEB(14, 5, 8, 5),
                  child: TextField(
                    controller: _searchController,
                    style: TextStyle(color: palette.textPrimary, fontSize: 15),
                    onChanged: (val) => setState(() => _searchQuery = val),
                    decoration: InputDecoration(
                      hintText: 'ابحث باسم السورة أو رقمها أو بكلمة من آية',
                      hintStyle:
                          TextStyle(color: palette.textSecondary, fontSize: 13),
                      prefixIcon: Icon(Icons.search_rounded, color: accent),
                      suffixIcon: _searchQuery.isNotEmpty
                          ? IconButton(
                              tooltip: 'مسح البحث',
                              icon: Icon(Icons.clear_rounded,
                                  color: palette.textSecondary),
                              onPressed: () {
                                _searchController.clear();
                                setState(() => _searchQuery = '');
                              },
                            )
                          : null,
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(vertical: 14),
                    ),
                  ),
                ),
                Padding(
                  padding:
                      const EdgeInsetsDirectional.only(start: 2, bottom: 8),
                  child: Text('تصفية السور',
                      style: TextStyle(
                          color: palette.textPrimary,
                          fontSize: 15,
                          fontWeight: FontWeight.bold)),
                ),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _buildFilterChip(
                        'all',
                        'الكل (${toArabicIndicDigits(allSurahs.length)})',
                        palette),
                    _buildFilterChip('makki', 'مكية', palette),
                    _buildFilterChip('madani', 'مدنية', palette),
                    _buildFilterChip('short', 'جزء عمّ', palette),
                  ],
                ),
                const SizedBox(height: 14),
                if (ayahHits.isNotEmpty) ...[
                  _indexSectionHeading('نتائج الآيات',
                      '${toArabicIndicDigits(ayahHits.length)} نتيجة', palette),
                  ...ayahHits.map((hit) => _readingSurface(
                        palette: palette,
                        onTap: () => _openSurah(hit.surah,
                            highlightAyah: hit.ayah.number),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SelectableText(
                              '${hit.ayah.text} ﴿${toArabicIndicDigits(hit.ayah.number)}﴾',
                              textDirection: TextDirection.rtl,
                              style: TextStyle(
                                  fontFamily: 'Amiri',
                                  color: palette.textPrimary,
                                  fontSize: 19,
                                  height: 1.8),
                            ),
                            const SizedBox(height: 8),
                            Text(
                                'سورة ${hit.surah.cleanName} • الآية ${toArabicIndicDigits(hit.ayah.number)} • الجزء ${toArabicIndicDigits(hit.ayah.juz)}',
                                softWrap: true,
                                style: TextStyle(
                                    color: accent,
                                    fontWeight: FontWeight.w600,
                                    fontSize: 12)),
                          ],
                        ),
                      )),
                ],
                _indexSectionHeading(
                    'فهرس السور',
                    '${toArabicIndicDigits(filteredSurahs.length)} سورة',
                    palette),
                if (filteredSurahs.isEmpty)
                  _readingSurface(
                    palette: palette,
                    child: Column(
                      children: [
                        Icon(Icons.manage_search_rounded,
                            size: 36, color: accent),
                        const SizedBox(height: 10),
                        Text('لا توجد نتائج مطابقة',
                            style: TextStyle(
                                color: palette.textPrimary,
                                fontWeight: FontWeight.bold,
                                fontSize: 16)),
                        const SizedBox(height: 5),
                        Text('جرّب كلمة أخرى أو غيّر نوع السورة.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                                color: palette.textSecondary, height: 1.4)),
                      ],
                    ),
                  ),
                ...filteredSurahs.map(
                    (surah) => _buildSurahIndexTile(surah, palette, player)),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _indexMetric(String label, IconData icon) => Container(
        constraints: const BoxConstraints(minHeight: 38),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(.14),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: Colors.white.withOpacity(.32)),
        ),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Icon(icon, size: 16, color: const Color(0xFFE8D6A7)),
          const SizedBox(width: 7),
          Text(label,
              style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w600,
                  fontSize: 13)),
        ]),
      );

  Widget _indexSectionHeading(
          String title, String count, ThemePalette palette) =>
      Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(2, 12, 2, 10),
        child: Row(children: [
          Expanded(
              child: Text(title,
                  softWrap: true,
                  style: TextStyle(
                      color: palette.textPrimary,
                      fontSize: 18,
                      fontWeight: FontWeight.bold))),
          const SizedBox(width: 8),
          Text(count,
              style: TextStyle(color: palette.textSecondary, fontSize: 12)),
        ]),
      );

  Widget _buildSurahIndexTile(
      QuranSurah surah, ThemePalette palette, AudioPlayerProvider player) {
    final accent = palette.accentColor;
    final isPlayingThis =
        player.currentSurahNumber == surah.number && player.isPlaying;
    final isOffline = player.isSurahOfflineReady(surah.number);
    return _readingSurface(
      palette: palette,
      padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 8, 12),
      onTap: () => _openSurah(surah),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            decoration: BoxDecoration(
              color: accent.withOpacity(.10),
              borderRadius: BorderRadius.circular(15),
              border: Border.all(color: accent.withOpacity(.45)),
            ),
            child: Center(
                child: Text(toArabicIndicDigits(surah.number),
                    style: TextStyle(
                        color: accent,
                        fontSize: 14,
                        fontWeight: FontWeight.bold))),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('سورة ${surah.cleanName}',
                    softWrap: true,
                    style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 16,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 4),
                Wrap(
                    spacing: 6,
                    runSpacing: 3,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(surah.isMakki ? 'مكية' : 'مدنية',
                          style: TextStyle(
                              color: palette.textSecondary, fontSize: 12)),
                      Text('•', style: TextStyle(color: palette.textMuted)),
                      Text('${toArabicIndicDigits(surah.versesCount)} آية',
                          style: TextStyle(
                              color: palette.textSecondary, fontSize: 12)),
                      if (isOffline)
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 7, vertical: 2),
                          decoration: BoxDecoration(
                              color: const Color(0xFFE7F3EA),
                              borderRadius: BorderRadius.circular(8)),
                          child: const Text('متاحة دون اتصال',
                              style: TextStyle(
                                  color: Color(0xFF23643F),
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600)),
                        ),
                    ]),
              ],
            ),
          ),
          IconButton(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            tooltip: isPlayingThis ? 'إيقاف التلاوة' : 'تشغيل التلاوة',
            icon: Icon(
                isPlayingThis
                    ? Icons.pause_circle_filled_rounded
                    : Icons.play_circle_outline_rounded,
                color: accent,
                size: 27),
            onPressed: () {
              if (player.currentSurahNumber == surah.number) {
                player.togglePlay();
              } else {
                player.playSurahByNumber(surah.number);
              }
            },
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChip(String key, String label, ThemePalette palette) {
    final accent = palette.accentColor;
    final isSel = _filterType == key;
    return Padding(
      padding: const EdgeInsets.only(left: 8),
      child: ChoiceChip(
        label: Text(
          label,
          style: TextStyle(
            color: isSel ? palette.onAccentColor : palette.textPrimary,
            fontWeight: isSel ? FontWeight.bold : FontWeight.normal,
            fontSize: 12,
          ),
        ),
        selected: isSel,
        selectedColor: accent,
        backgroundColor: palette.cardColor.withOpacity(0.85),
        side: BorderSide(color: isSel ? accent : palette.dividerColor),
        onSelected: (_) => setState(() => _filterType = key),
      ),
    );
  }

  Widget _buildSurahReaderView(
    QuranSurah surah,
    ThemePalette palette,
    SettingsProvider settings,
    AudioPlayerProvider player,
  ) {
    final readerFont =
        _useTraditionalMushafFont ? 'Amiri' : settings.selectedFont;
    final allSurahs = _surahs!;
    final prevSurah = surah.number > 1 ? allSurahs[surah.number - 2] : null;
    final nextSurah =
        surah.number < allSurahs.length ? allSurahs[surah.number] : null;
    final pages = _groupPagesForSurah(surah);
    final accent = palette.accentColor;

    return Column(
      children: [
        if (!_focusReadingMode)
          const FeatureHelp(feature: FeatureHelpFeature.quranReader),
        if (!_focusReadingMode)
          _readingSurface(
            palette: palette,
            margin: const EdgeInsets.fromLTRB(14, 12, 14, 2),
            padding: const EdgeInsetsDirectional.fromSTEB(14, 12, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('أدوات القراءة',
                    style: TextStyle(
                        color: palette.textPrimary,
                        fontSize: 15,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 9),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    OutlinedButton.icon(
                      onPressed: () => _setFocusReadingMode(true),
                      icon: const Icon(Icons.fullscreen_rounded, size: 18),
                      label: const Text('وضع التركيز'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: accent,
                        side: BorderSide(color: accent.withOpacity(.55)),
                        minimumSize: const Size(44, 44),
                      ),
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('quran_reading_settings_button'),
                      onPressed: _showReadingSettings,
                      icon: const Icon(Icons.tune_rounded, size: 18),
                      label: const Text('إعدادات القراءة'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: accent,
                        side: BorderSide(color: accent.withOpacity(.55)),
                        minimumSize: const Size(44, 44),
                      ),
                    ),
                    OutlinedButton.icon(
                      onPressed: () {
                        setState(() =>
                            _mushafContinuousMode = !_mushafContinuousMode);
                        _saveSettingsPrefs();
                      },
                      icon: Icon(
                          _mushafContinuousMode
                              ? Icons.view_agenda_outlined
                              : Icons.auto_stories_rounded,
                          size: 18),
                      label: Text(_mushafContinuousMode
                          ? 'عرض آية بآية'
                          : 'عرض صفحات المصحف'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: accent,
                        side: BorderSide(color: accent.withOpacity(.55)),
                        minimumSize: const Size(44, 44),
                      ),
                    ),
                    Container(
                      constraints: const BoxConstraints(minHeight: 44),
                      padding:
                          const EdgeInsetsDirectional.only(start: 8, end: 4),
                      decoration: BoxDecoration(
                        color: palette.elevatedCardColor,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: palette.dividerColor),
                      ),
                      child: Wrap(
                        alignment: WrapAlignment.center,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 2,
                        runSpacing: 2,
                        children: [
                          Text('حجم الخط',
                              style: TextStyle(
                                  color: palette.textSecondary, fontSize: 13)),
                          IconButton(
                            tooltip: 'تصغير الخط',
                            constraints: const BoxConstraints(
                                minWidth: 40, minHeight: 40),
                            icon: Icon(Icons.remove_rounded, color: accent),
                            onPressed: () {
                              setState(() => _fontSize =
                                  (_fontSize - 2).clamp(16.0, 36.0));
                              _saveSettingsPrefs();
                            },
                          ),
                          Text('${_fontSize.toInt()}',
                              style: TextStyle(
                                  color: palette.textPrimary,
                                  fontWeight: FontWeight.bold)),
                          IconButton(
                            tooltip: 'تكبير الخط',
                            constraints: const BoxConstraints(
                                minWidth: 40, minHeight: 40),
                            icon: Icon(Icons.add_rounded, color: accent),
                            onPressed: () {
                              setState(() => _fontSize =
                                  (_fontSize + 2).clamp(16.0, 36.0));
                              _saveSettingsPrefs();
                            },
                          ),
                        ],
                      ),
                    ),
                    ChoiceChip(
                      label: Text(_useTraditionalMushafFont
                          ? 'خط المصحف'
                          : 'خط التطبيق'),
                      selected: _useTraditionalMushafFont,
                      selectedColor: accent,
                      backgroundColor: palette.elevatedCardColor,
                      labelStyle: TextStyle(
                        color: _useTraditionalMushafFont
                            ? palette.onAccentColor
                            : palette.textPrimary,
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                      ),
                      onSelected: (val) {
                        setState(() => _useTraditionalMushafFont = val);
                        _saveSettingsPrefs();
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        Expanded(
          child: ListView.builder(
            controller: _readerScrollController,
            physics: const BouncingScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            itemCount:
                2 + (_mushafContinuousMode ? pages.length : surah.ayahs.length),
            itemBuilder: (context, idx) {
              if (idx == 0) {
                return _buildSurahOpeningBanner(
                    surah, palette, readerFont, player);
              }
              final bodyLength =
                  _mushafContinuousMode ? pages.length : surah.ayahs.length;
              if (idx == bodyLength + 1) {
                return _buildSurahBottomNav(prevSurah, nextSurah, palette);
              }
              if (_mushafContinuousMode) {
                return _buildMushafPageBlock(
                    surah, pages[idx - 1], palette, readerFont);
              }
              return _buildSingleAyahCard(
                  surah, surah.ayahs[idx - 1], palette, readerFont);
            },
          ),
        ),
      ],
    );
  }

  Widget _buildSurahOpeningBanner(
    QuranSurah surah,
    ThemePalette palette,
    String readerFont,
    AudioPlayerProvider player,
  ) {
    final accent = palette.accentColor;
    final cacheKey = IslamicAudioLibrary.surahCacheKey(
        player.selectedReciter.id, surah.number);
    final isOffline = player.isSurahOfflineReady(surah.number);
    final progress = player.downloadProgressFor(cacheKey);
    final isPlayingThis =
        player.currentSurahNumber == surah.number && player.isPlaying;
    final settings = Provider.of<SettingsProvider>(context, listen: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        NatureSceneryStrip(
          assetPath: FirdawsParadiseRegistry.imageFor(settings.selectedTheme),
          height: 142,
          caption:
              'الجزء ${toArabicIndicDigits(surah.startingJuz)} • الصفحة ${toArabicIndicDigits(surah.startingPage)}',
        ),
        const SizedBox(height: 12),
        _readingSurface(
          palette: palette,
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                surah.ornateName,
                textAlign: TextAlign.center,
                softWrap: true,
                style: TextStyle(
                    fontFamily: readerFont,
                    color: palette.textPrimary,
                    fontSize: 28,
                    fontWeight: FontWeight.bold,
                    height: 1.4),
              ),
              const SizedBox(height: 6),
              Text(
                '${surah.isMakki ? 'سورة مكية' : 'سورة مدنية'} • ${toArabicIndicDigits(surah.versesCount)} آية • الجزء ${toArabicIndicDigits(surah.startingJuz)}',
                textAlign: TextAlign.center,
                softWrap: true,
                style: TextStyle(
                    color: palette.textSecondary, fontSize: 13, height: 1.4),
              ),
              const SizedBox(height: 15),
              if (!_focusReadingMode)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: () {
                        if (player.currentSurahNumber == surah.number) {
                          player.togglePlay();
                        } else {
                          player.playSurahByNumber(surah.number);
                        }
                      },
                      icon: Icon(isPlayingThis
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded),
                      label: Text(
                          isPlayingThis
                              ? 'إيقاف التلاوة'
                              : 'استماع • ${player.selectedReciter.name}',
                          softWrap: true),
                      style: FilledButton.styleFrom(
                        backgroundColor: accent,
                        foregroundColor: palette.onAccentColor,
                        minimumSize: const Size(44, 44),
                      ),
                    ),
                    if (player.supportsOfflineDownload && !isOffline)
                      OutlinedButton.icon(
                        onPressed: progress != null
                            ? null
                            : () async {
                                final ok = await player.downloadTrackForOffline(
                                  cacheKey,
                                  IslamicAudioLibrary.getSurahUrl(
                                      player.selectedReciter.id, surah.number),
                                );
                                if (ok && mounted) {
                                  ScaffoldMessenger.of(context)
                                      .showSnackBar(SnackBar(
                                    backgroundColor: palette.cardColor,
                                    content: Text(
                                        'تم حفظ سورة ${surah.cleanName} للاستماع بدون إنترنت ✓',
                                        style: TextStyle(
                                            color: palette.textPrimary)),
                                  ));
                                }
                              },
                        icon: progress != null
                            ? SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                    value: progress,
                                    strokeWidth: 2,
                                    color: accent))
                            : Icon(Icons.download_for_offline_outlined,
                                color: accent),
                        label: Text(progress != null
                            ? 'جارٍ التحميل ${(progress * 100).toInt()}%'
                            : 'تحميل للاستماع دون اتصال'),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: accent,
                          side: BorderSide(color: accent.withOpacity(.55)),
                          minimumSize: const Size(44, 44),
                        ),
                      ),
                    if (isOffline)
                      Chip(
                        avatar: Icon(Icons.offline_pin_rounded,
                            color: accent, size: 18),
                        label: const Text('محفوظة دون اتصال'),
                        backgroundColor: palette.elevatedCardColor,
                        side: BorderSide(color: palette.dividerColor),
                      ),
                  ],
                ),
            ],
          ),
        ),
        if (surah.hasOpeningBasmalah)
          _readingSurface(
            palette: palette,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
            child: Text(
              'بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ',
              textAlign: TextAlign.center,
              textDirection: TextDirection.rtl,
              style: TextStyle(
                  fontFamily: readerFont,
                  color: palette.textPrimary,
                  fontSize: (_fontSize + 2).clamp(20.0, 38.0),
                  fontWeight: FontWeight.bold,
                  height: 1.8),
            ),
          )
        else if (surah.number == 9)
          _readingSurface(
            palette: palette,
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 18),
            child: Text(
              'أَعُوذُ بِٱللَّهِ مِنَ ٱلشَّيْطَٰنِ ٱلرَّجِيمِ',
              textAlign: TextAlign.center,
              textDirection: TextDirection.rtl,
              style: TextStyle(
                  fontFamily: readerFont,
                  color: palette.textPrimary,
                  fontSize: 18,
                  height: 1.8),
            ),
          ),
      ],
    );
  }

  Widget _buildMushafPageBlock(
    QuranSurah surah,
    List<QuranAyah> pageAyahs,
    ThemePalette palette,
    String readerFont,
  ) {
    final accent = palette.accentColor;
    final pageNum = pageAyahs.first.page;
    final juzNum = pageAyahs.first.juz;
    final firstAyahNum = pageAyahs.first.number;
    final lastAyahNum = pageAyahs.last.number;

    return _readingSurface(
      key: _readingItemKey('page_${surah.number}_$pageNum'),
      palette: palette,
      padding: const EdgeInsets.fromLTRB(20, 17, 20, 18),
      borderColor: accent.withOpacity(.34),
      onLongPress: () => _showAyahQuickActions(surah, pageAyahs.first),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              Text(
                  'الجزء ${toArabicIndicDigits(juzNum)} • الصفحة ${toArabicIndicDigits(pageNum)}',
                  style: TextStyle(
                      color: accent,
                      fontSize: 13,
                      fontWeight: FontWeight.bold)),
              if (!_focusReadingMode) ...[
                TextButton.icon(
                  onPressed: () => _showAyahTafsirModal(surah, pageAyahs.first),
                  icon: Icon(Icons.menu_book_outlined, size: 18, color: accent),
                  label: Text('التفسير', style: TextStyle(color: accent)),
                  style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                ),
                TextButton.icon(
                  onPressed: () => _saveReadingBookmark(
                    surah.number,
                    firstAyahNum,
                    pageToRecord: pageNum,
                    recordKhatmaExplicitly: true,
                  ),
                  icon: Icon(Icons.bookmark_add_outlined,
                      size: 18, color: accent),
                  label: Text('حفظ الموضع', style: TextStyle(color: accent)),
                  style: TextButton.styleFrom(minimumSize: const Size(44, 44)),
                ),
              ],
            ],
          ),
          Divider(color: palette.dividerColor, height: 20),
          _MushafInteractivePageText(
            pageAyahs: pageAyahs,
            highlightedAyahNumber: _highlightedAyahNumber,
            fontSize: _fontSize,
            lineSpacing: (_lineSpacing + .10)
                .clamp(
                  QuranReadingPreferences.minLineSpacing,
                  QuranReadingPreferences.maxLineSpacing + .10,
                )
                .toDouble(),
            readerFont: readerFont,
            palette: palette,
            onTapAyah: (ayah) => _showAyahTafsirModal(surah, ayah),
          ),
          const SizedBox(height: 13),
          Text(
            'الآيات ${toArabicIndicDigits(firstAyahNum)}–${toArabicIndicDigits(lastAyahNum)} • اضغط على الآية لفتح التفسير',
            textAlign: TextAlign.center,
            softWrap: true,
            style: TextStyle(
                color: palette.textSecondary, fontSize: 12, height: 1.4),
          ),
        ],
      ),
    );
  }

  Widget _buildSingleAyahCard(
    QuranSurah surah,
    QuranAyah ayah,
    ThemePalette palette,
    String readerFont,
  ) {
    final accent = palette.accentColor;
    final isBookmarked =
        _lastReadSurah == surah.number && _lastReadAyah == ayah.number;
    final isHighlighted = _highlightedAyahNumber == ayah.number;

    return _readingSurface(
      key: _readingItemKey('ayah_${surah.number}_${ayah.number}'),
      palette: palette,
      onTap: () => _showAyahTafsirModal(surah, ayah),
      onLongPress: () => _showAyahQuickActions(surah, ayah),
      borderColor: (isHighlighted || isBookmarked)
          ? accent.withOpacity(.72)
          : palette.dividerColor,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 6,
            runSpacing: 4,
            children: [
              Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 5),
                      decoration: BoxDecoration(
                          color: accent.withOpacity(.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: accent.withOpacity(.35))),
                      child: Text('الآية ${toArabicIndicDigits(ayah.number)}',
                          style: TextStyle(
                              color: accent,
                              fontWeight: FontWeight.bold,
                              fontSize: 12)),
                    ),
                    Text(
                        'ج ${toArabicIndicDigits(ayah.juz)} • ص ${toArabicIndicDigits(ayah.page)}',
                        style: TextStyle(
                            color: palette.textSecondary, fontSize: 12)),
                  ]),
              if (!_focusReadingMode)
                Wrap(spacing: 0, children: [
                  IconButton(
                    tooltip: 'فتح التفسير',
                    constraints:
                        const BoxConstraints(minWidth: 44, minHeight: 44),
                    icon: Icon(Icons.menu_book_outlined, color: accent),
                    onPressed: () => _showAyahTafsirModal(surah, ayah),
                  ),
                  IconButton(
                    tooltip: _bookmarks.any(
                            (b) => b.id == '${surah.number}:${ayah.number}')
                        ? 'إزالة العلامة المرجعية'
                        : 'إضافة علامة مرجعية',
                    constraints:
                        const BoxConstraints(minWidth: 44, minHeight: 44),
                    icon: Icon(
                        _bookmarks.any(
                                (b) => b.id == '${surah.number}:${ayah.number}')
                            ? Icons.star_rounded
                            : Icons.star_border_rounded,
                        color: _bookmarks.any(
                                (b) => b.id == '${surah.number}:${ayah.number}')
                            ? accent
                            : palette.textSecondary),
                    onPressed: _bookmarkSaving
                        ? null
                        : () => _toggleBookmark(surah, ayah),
                  ),
                  IconButton(
                    tooltip: 'حفظ موضع القراءة عند هذه الآية',
                    constraints:
                        const BoxConstraints(minWidth: 44, minHeight: 44),
                    icon: Icon(
                        isBookmarked
                            ? Icons.bookmark_rounded
                            : Icons.bookmark_border_rounded,
                        color: isBookmarked ? accent : palette.textSecondary),
                    onPressed: () => _saveReadingBookmark(
                      surah.number,
                      ayah.number,
                      pageToRecord: ayah.page,
                    ),
                  ),
                  IconButton(
                    tooltip: 'نسخ الآية',
                    constraints:
                        const BoxConstraints(minWidth: 44, minHeight: 44),
                    icon:
                        Icon(Icons.copy_rounded, color: palette.textSecondary),
                    onPressed: () {
                      _copyAyah(surah, ayah);
                    },
                  ),
                ]),
            ],
          ),
          const SizedBox(height: 8),
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onLongPress: () => _showAyahQuickActions(surah, ayah),
            child: IgnorePointer(
              child: SelectableText(
                '${ayah.text} ﴿${toArabicIndicDigits(ayah.number)}﴾',
                textAlign: TextAlign.right,
                textDirection: TextDirection.rtl,
                style: TextStyle(
                  fontFamily: readerFont,
                  color: palette.textPrimary,
                  fontSize: _fontSize,
                  height: _lineSpacing,
                  backgroundColor:
                      isHighlighted ? accent.withOpacity(.08) : null,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showAyahTafsirModal(QuranSurah surah, QuranAyah initialAyah) {
    setState(() => _highlightedAyahNumber = initialAyah.number);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (ctx) {
        QuranAyah activeAyah = initialAyah;
        TafsirEdition activeEdition = TafsirEdition.muyassar;

        return Directionality(
          textDirection: TextDirection.rtl,
          child: StatefulBuilder(
            builder: (ctx, setSheetState) {
              final settings = Provider.of<SettingsProvider>(ctx);
              final themeOpt =
                  IslamicTheme.getThemeOption(settings.selectedTheme);
              final palette =
                  themeOpt.resolve(isNight: settings.isNightEffective);
              final accent = palette.accentColor;
              String? loadedTafsir;

              return FirdawsModalSheet(
                title: 'تفسير سورة ${surah.cleanName}',
                subtitle:
                    'الآية ${toArabicIndicDigits(activeAyah.number)} • الجزء ${toArabicIndicDigits(activeAyah.juz)} • الصفحة ${toArabicIndicDigits(activeAyah.page)}',
                onClose: () => Navigator.of(ctx).pop(),
                footer: SafeArea(
                  top: false,
                  child: FilledButton.icon(
                    onPressed: () {
                      final copyText = loadedTafsir ??
                          'التفسير الميسر غير متوفر حالياً لهذه الآية.';
                      Clipboard.setData(ClipboardData(
                        text:
                            '﴿${activeAyah.text}﴾ [${surah.cleanName}: ${activeAyah.number}]\n\n${activeEdition.title}:\n$copyText',
                      ));
                      ScaffoldMessenger.of(ctx).showSnackBar(
                        SnackBar(
                          backgroundColor: palette.cardColor,
                          content: Text(
                            'تم نسخ الآية والتفسير ✓',
                            style: TextStyle(color: palette.textPrimary),
                          ),
                        ),
                      );
                    },
                    icon: const Icon(Icons.copy_rounded),
                    label: const Text('نسخ الآية والتفسير'),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: activeAyah.number <= 1
                                ? null
                                : () {
                                    final prev =
                                        surah.ayahs[activeAyah.number - 2];
                                    setSheetState(() => activeAyah = prev);
                                    setState(() =>
                                        _highlightedAyahNumber = prev.number);
                                  },
                            icon:
                                const Icon(Icons.arrow_back_rounded, size: 18),
                            label: const Text('الآية السابقة'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: activeAyah.number >= surah.ayahs.length
                                ? null
                                : () {
                                    final next = surah.ayahs[activeAyah.number];
                                    setSheetState(() => activeAyah = next);
                                    setState(() =>
                                        _highlightedAyahNumber = next.number);
                                  },
                            icon: const Icon(Icons.arrow_forward_rounded,
                                size: 18),
                            label: const Text('الآية التالية'),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 48,
                      child: ListView(
                        scrollDirection: Axis.horizontal,
                        padding: const EdgeInsets.symmetric(horizontal: 2),
                        children: [
                          for (final ed in TafsirEdition.values)
                            Padding(
                              padding: const EdgeInsetsDirectional.only(end: 7),
                              child: ChoiceChip(
                                label: Text('${ed.title} • ${ed.badge}'),
                                selected: activeEdition == ed,
                                selectedColor: accent,
                                backgroundColor: palette.cardColor,
                                labelStyle: TextStyle(
                                  color: activeEdition == ed
                                      ? palette.onAccentColor
                                      : palette.textPrimary,
                                  fontWeight: activeEdition == ed
                                      ? FontWeight.bold
                                      : FontWeight.normal,
                                ),
                                onSelected: (_) =>
                                    setSheetState(() => activeEdition = ed),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Divider(color: palette.dividerColor, height: 18),
                    _readingSurface(
                      palette: palette,
                      borderColor: accent.withOpacity(.42),
                      child: SelectableText(
                        '${activeAyah.text} ﴿${toArabicIndicDigits(activeAyah.number)}﴾',
                        textAlign: TextAlign.center,
                        textDirection: TextDirection.rtl,
                        style: TextStyle(
                          fontFamily: _useTraditionalMushafFont
                              ? 'Amiri'
                              : settings.selectedFont,
                          fontSize: 23,
                          height: 1.9,
                          color: palette.textPrimary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(height: 2),
                    FutureBuilder<String>(
                      future: TafsirRepository.getTafsir(
                        surah: surah.number,
                        ayah: activeAyah.number,
                        edition: activeEdition,
                      ),
                      builder: (_, snap) {
                        if (snap.connectionState == ConnectionState.waiting) {
                          return _readingSurface(
                            palette: palette,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CircularProgressIndicator(color: accent),
                                const SizedBox(height: 12),
                                Text(
                                  'جارٍ تحميل التفسير…',
                                  textAlign: TextAlign.center,
                                  style:
                                      TextStyle(color: palette.textSecondary),
                                ),
                              ],
                            ),
                          );
                        }
                        if (snap.hasError) {
                          return _readingSurface(
                            palette: palette,
                            child: Text(
                              'تعذّر تحميل التفسير لهذه الآية.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: palette.textSecondary,
                                height: 1.5,
                              ),
                            ),
                          );
                        }
                        final text = snap.data ??
                            'التفسير الميسر غير متوفر حالياً لهذه الآية.';
                        loadedTafsir = text;
                        return _readingSurface(
                          palette: palette,
                          borderColor: palette.dividerColor,
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      activeEdition.title,
                                      softWrap: true,
                                      style: TextStyle(
                                        color: accent,
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  IconButton(
                                    tooltip: 'نسخ الآية والتفسير',
                                    constraints: const BoxConstraints(
                                      minWidth: 44,
                                      minHeight: 44,
                                    ),
                                    icon: Icon(
                                      Icons.copy_rounded,
                                      color: palette.textSecondary,
                                    ),
                                    onPressed: () {
                                      Clipboard.setData(ClipboardData(
                                        text:
                                            '﴿${activeAyah.text}﴾ [${surah.cleanName}: ${activeAyah.number}]\n\n${activeEdition.title}:\n$text',
                                      ));
                                      ScaffoldMessenger.of(ctx).showSnackBar(
                                        SnackBar(
                                          backgroundColor: palette.cardColor,
                                          content: Text(
                                            'تم نسخ الآية والتفسير ✓',
                                            style: TextStyle(
                                                color: palette.textPrimary),
                                          ),
                                        ),
                                      );
                                    },
                                  ),
                                ],
                              ),
                              const SizedBox(height: 8),
                              SelectableText(
                                text,
                                textDirection: TextDirection.rtl,
                                style: TextStyle(
                                  color: palette.textPrimary,
                                  fontSize: 16,
                                  height: 1.8,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ],
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildSurahBottomNav(
    QuranSurah? prevSurah,
    QuranSurah? nextSurah,
    ThemePalette palette,
  ) {
    final accent = palette.accentColor;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (prevSurah != null)
            OutlinedButton.icon(
              onPressed: () => _openSurah(prevSurah),
              icon: Icon(Icons.arrow_back_rounded, color: accent),
              label: Text('السورة السابقة: ${prevSurah.cleanName}',
                  softWrap: true, style: TextStyle(color: palette.textPrimary)),
              style: OutlinedButton.styleFrom(
                backgroundColor: palette.cardColor,
                side: BorderSide(color: accent.withOpacity(.5)),
                padding:
                    const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                minimumSize: const Size(44, 48),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
          if (prevSurah != null && nextSurah != null) const SizedBox(height: 8),
          if (nextSurah != null)
            FilledButton.icon(
              onPressed: () => _openSurah(nextSurah),
              icon: const Icon(Icons.arrow_forward_rounded),
              label: Text('السورة التالية: ${nextSurah.cleanName}',
                  softWrap: true),
              style: FilledButton.styleFrom(
                backgroundColor: accent,
                foregroundColor: palette.onAccentColor,
                padding:
                    const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
                minimumSize: const Size(44, 48),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14)),
              ),
            ),
        ],
      ),
    );
  }
}

class _MushafInteractivePageText extends StatefulWidget {
  final List<QuranAyah> pageAyahs;
  final int? highlightedAyahNumber;
  final double fontSize;
  final double lineSpacing;
  final String readerFont;
  final ThemePalette palette;
  final ValueChanged<QuranAyah> onTapAyah;

  const _MushafInteractivePageText({
    required this.pageAyahs,
    required this.highlightedAyahNumber,
    required this.fontSize,
    required this.lineSpacing,
    required this.readerFont,
    required this.palette,
    required this.onTapAyah,
  });

  @override
  State<_MushafInteractivePageText> createState() =>
      _MushafInteractivePageTextState();
}

class _MushafInteractivePageTextState
    extends State<_MushafInteractivePageText> {
  final List<TapGestureRecognizer> _recognizers = [];

  void _rebuildRecognizers() {
    for (final r in _recognizers) {
      r.dispose();
    }
    _recognizers.clear();
    for (final ayah in widget.pageAyahs) {
      _recognizers.add(
        TapGestureRecognizer()..onTap = () => widget.onTapAyah(ayah),
      );
    }
  }

  @override
  void initState() {
    super.initState();
    _rebuildRecognizers();
  }

  @override
  void didUpdateWidget(covariant _MushafInteractivePageText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.pageAyahs != widget.pageAyahs) {
      _rebuildRecognizers();
    }
  }

  @override
  void dispose() {
    for (final r in _recognizers) {
      r.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.palette.accentColor;
    return SelectableText.rich(
      TextSpan(
        children: [
          for (int i = 0; i < widget.pageAyahs.length; i++) ...[
            TextSpan(
              text: '${widget.pageAyahs[i].text} ',
              recognizer: i < _recognizers.length ? _recognizers[i] : null,
              style: TextStyle(
                fontFamily: widget.readerFont,
                fontSize: widget.fontSize,
                height: widget.lineSpacing,
                color:
                    widget.highlightedAyahNumber == widget.pageAyahs[i].number
                        ? accent
                        : widget.palette.textPrimary,
                backgroundColor:
                    widget.highlightedAyahNumber == widget.pageAyahs[i].number
                        ? accent.withOpacity(0.16)
                        : null,
              ),
            ),
            TextSpan(
              text: '﴿${toArabicIndicDigits(widget.pageAyahs[i].number)}﴾ ',
              recognizer: i < _recognizers.length ? _recognizers[i] : null,
              style: TextStyle(
                fontFamily: widget.readerFont,
                fontSize: (widget.fontSize * 0.86).clamp(14.0, 30.0),
                fontWeight: FontWeight.bold,
                color: accent,
              ),
            ),
          ],
        ],
      ),
      textAlign: TextAlign.justify,
      textDirection: TextDirection.rtl,
    );
  }
}
