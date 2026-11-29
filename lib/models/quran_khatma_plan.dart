/// نوع الهدف لخطة الختمة: مدة محددة أو عدد صفحات يومي.
enum QuranKhatmaTargetType { duration, dailyPages }

/// بيانات ختمة اختيارية محلية منفصلة عن سجل الورد القديم.
///
/// لا تُنشأ إلا بتاريخ بدء صريح، ولا تستورد موضع القراءة أو العلامات السابقة.
class QuranKhatmaPlan {
  static const int totalPages = 604;

  final DateTime startedAt;
  final QuranKhatmaTargetType targetType;
  final int targetValue;
  final Set<int> completedPages;
  final bool isPaused;
  final bool isActive;

  /// Optional local notification preference; no cloud data is involved.
  final bool reminderEnabled;
  final int reminderHour;
  final int reminderMinute;

  QuranKhatmaPlan({
    required this.startedAt,
    required this.targetType,
    required this.targetValue,
    Set<int> completedPages = const <int>{},
    this.isPaused = false,
    this.isActive = true,
    this.reminderEnabled = false,
    this.reminderHour = 20,
    this.reminderMinute = 0,
  })  : assert(targetValue > 0),
        completedPages = Set<int>.unmodifiable(
          completedPages.where((page) => page >= 1 && page <= totalPages),
        );

  bool get isComplete => completedPages.length >= totalPages;
  int get pagesRemaining => totalPages - completedPages.length;
  double get progress => completedPages.length / totalPages;

  int get estimatedDaysRemaining {
    if (targetType == QuranKhatmaTargetType.dailyPages) {
      return (pagesRemaining / targetValue).ceil();
    }
    final today = DateTime.now();
    final startDay = DateTime(startedAt.year, startedAt.month, startedAt.day);
    final todayDay = DateTime(today.year, today.month, today.day);
    final elapsedDays = todayDay.difference(startDay).inDays;
    return (targetValue - elapsedDays).clamp(0, targetValue).toInt();
  }

  /// يعيد نسخة جديدة؛ التسجيل اليدوي فقط هو الذي يستدعي هذه العملية.
  QuranKhatmaPlan recordPage(int page) {
    if (!isActive || isPaused || page < 1 || page > totalPages) return this;
    if (completedPages.contains(page)) return this;
    final updated = <int>{...completedPages, page};
    return copyWith(
      completedPages: updated,
      isActive: updated.length < totalPages,
    );
  }

  QuranKhatmaPlan copyWith({
    DateTime? startedAt,
    QuranKhatmaTargetType? targetType,
    int? targetValue,
    Set<int>? completedPages,
    bool? isPaused,
    bool? isActive,
    bool? reminderEnabled,
    int? reminderHour,
    int? reminderMinute,
  }) {
    return QuranKhatmaPlan(
      startedAt: startedAt ?? this.startedAt,
      targetType: targetType ?? this.targetType,
      targetValue: targetValue ?? this.targetValue,
      completedPages: completedPages ?? this.completedPages,
      isPaused: isPaused ?? this.isPaused,
      isActive: isActive ?? this.isActive,
      reminderEnabled: reminderEnabled ?? this.reminderEnabled,
      reminderHour: reminderHour ?? this.reminderHour,
      reminderMinute: reminderMinute ?? this.reminderMinute,
    );
  }

  Map<String, Object?> toJson() => <String, Object?>{
        'v': 1,
        'startedAt': startedAt.millisecondsSinceEpoch,
        'targetType': targetType.name,
        'targetValue': targetValue,
        'completedPages': completedPages.toList()..sort(),
        'isPaused': isPaused,
        'isActive': isActive,
        'reminderEnabled': reminderEnabled,
        'reminderHour': reminderHour,
        'reminderMinute': reminderMinute,
      };

  static QuranKhatmaPlan? fromJson(Object? raw) {
    if (raw is! Map) return null;
    final startMillis = raw['startedAt'];
    final targetValue = raw['targetValue'];
    final typeName = raw['targetType'];
    if (startMillis is! int || targetValue is! int || targetValue <= 0) {
      return null;
    }
    final type = QuranKhatmaTargetType.values.where(
      (candidate) => candidate.name == typeName,
    );
    if (type.isEmpty) return null;
    final rawPages = raw['completedPages'];
    final pages =
        rawPages is List ? rawPages.whereType<int>().toSet() : <int>{};
    try {
      return QuranKhatmaPlan(
        startedAt: DateTime.fromMillisecondsSinceEpoch(startMillis),
        targetType: type.first,
        targetValue: targetValue,
        completedPages: pages,
        isPaused: raw['isPaused'] == true,
        isActive: raw['isActive'] != false,
        reminderEnabled: raw['reminderEnabled'] == true,
        reminderHour:
            (raw['reminderHour'] is int ? raw['reminderHour'] as int : 20)
                .clamp(0, 23)
                .toInt(),
        reminderMinute:
            (raw['reminderMinute'] is int ? raw['reminderMinute'] as int : 0)
                .clamp(0, 59)
                .toInt(),
      );
    } catch (_) {
      return null;
    }
  }
}
