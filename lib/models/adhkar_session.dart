/// فترة الجلسة الموجهة، وهي اختيار عرض لا يغيّر حكم الذكر أو عدده.
enum AdhkarSessionPeriod {
  morning,
  evening,
}

extension AdhkarSessionPeriodLabel on AdhkarSessionPeriod {
  String get storageValue =>
      this == AdhkarSessionPeriod.morning ? 'morning' : 'evening';

  String get arabicLabel =>
      this == AdhkarSessionPeriod.morning ? 'أذكار الصباح' : 'أذكار المساء';
}

AdhkarSessionPeriod? parseAdhkarSessionPeriod(String? value) {
  switch (value) {
    case 'morning':
      return AdhkarSessionPeriod.morning;
    case 'evening':
      return AdhkarSessionPeriod.evening;
    default:
      return null;
  }
}

/// حالة جلسة واحدة محفوظة محليًا.
///
/// [itemIndex] موضع القراءة، و[counts] عدادات شخصية لكل معرّف ثابت. لا
/// تُستعمل العدادات لإثبات سنة أو فضيلة؛ فالعدد الموثّق يبقى في بيانات الذكر.
class AdhkarSessionState {
  final AdhkarSessionPeriod period;
  final int itemIndex;
  final Map<String, int> counts;
  final bool completed;

  const AdhkarSessionState({
    required this.period,
    required this.itemIndex,
    this.counts = const <String, int>{},
    this.completed = false,
  });

  AdhkarSessionState copyWith({
    AdhkarSessionPeriod? period,
    int? itemIndex,
    Map<String, int>? counts,
    bool? completed,
  }) {
    return AdhkarSessionState(
      period: period ?? this.period,
      itemIndex: itemIndex ?? this.itemIndex,
      counts: counts ?? this.counts,
      completed: completed ?? this.completed,
    );
  }
}
