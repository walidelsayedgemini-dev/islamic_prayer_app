import 'package:flutter_test/flutter_test.dart';
import 'package:islamic_prayer_app/models/quran_khatma_plan.dart';

void main() {
  final start = DateTime(2026, 11, 29, 12);

  group('QuranKhatmaPlan', () {
    test('starts empty, tracks unique valid pages, and bounds progress to 604',
        () {
      final plan = QuranKhatmaPlan(
        startedAt: start,
        targetType: QuranKhatmaTargetType.dailyPages,
        targetValue: 5,
        completedPages: {0, 1, 604, 605},
      );

      expect(plan.completedPages, {1, 604});
      expect(plan.progress, 2 / 604);
      expect(plan.pagesRemaining, 602);
      expect(plan.recordPage(1).completedPages.length, 2);
      expect(plan.recordPage(2).completedPages, {1, 2, 604});
      expect(plan.recordPage(0).completedPages.length, 2);
      expect(plan.recordPage(605).completedPages.length, 2);
    });

    test('pause and stop prevent page recording', () {
      final plan = QuranKhatmaPlan(
        startedAt: start,
        targetType: QuranKhatmaTargetType.duration,
        targetValue: 60,
      );
      expect(
          plan.copyWith(isPaused: true).recordPage(12).completedPages, isEmpty);
      expect(plan.copyWith(isActive: false).recordPage(12).completedPages,
          isEmpty);
    });

    test('duration target reports days remaining from the start date', () {
      final today = DateTime.now();
      final startDay = DateTime(today.year, today.month, today.day)
          .subtract(const Duration(days: 3));
      final plan = QuranKhatmaPlan(
        startedAt: startDay,
        targetType: QuranKhatmaTargetType.duration,
        targetValue: 5,
      );
      expect(plan.estimatedDaysRemaining, 2);
    });

    test('round-trips a new plan and defaults reminders off', () {
      final plan = QuranKhatmaPlan(
        startedAt: start,
        targetType: QuranKhatmaTargetType.duration,
        targetValue: 45,
      );
      expect(plan.reminderEnabled, isFalse);
      final restored = QuranKhatmaPlan.fromJson(plan.toJson());
      expect(restored, isNotNull);
      expect(restored!.startedAt, start);
      expect(restored.targetType, QuranKhatmaTargetType.duration);
      expect(restored.targetValue, 45);
      expect(restored.completedPages, isEmpty);
      expect(restored.reminderEnabled, isFalse);
      expect(restored.reminderHour, 20);
      expect(restored.reminderMinute, 0);
    });

    test('round-trips enabled reminder time and bounds malformed time fields',
        () {
      final plan = QuranKhatmaPlan(
        startedAt: start,
        targetType: QuranKhatmaTargetType.duration,
        targetValue: 45,
        reminderEnabled: true,
        reminderHour: 6,
        reminderMinute: 35,
      );
      final restored = QuranKhatmaPlan.fromJson(plan.toJson());
      expect(restored?.reminderEnabled, isTrue);
      expect(restored?.reminderHour, 6);
      expect(restored?.reminderMinute, 35);
      final bounded = QuranKhatmaPlan.fromJson({
        ...plan.toJson(),
        'reminderHour': 99,
        'reminderMinute': -5,
      });
      expect(bounded?.reminderHour, 23);
      expect(bounded?.reminderMinute, 0);
    });

    test('rejects malformed plans and estimates daily-page progress', () {
      expect(QuranKhatmaPlan.fromJson(null), isNull);
      expect(QuranKhatmaPlan.fromJson({'startedAt': 'yesterday'}), isNull);
      final plan = QuranKhatmaPlan(
        startedAt: start,
        targetType: QuranKhatmaTargetType.dailyPages,
        targetValue: 10,
        completedPages: Set<int>.from(List<int>.generate(104, (i) => i + 1)),
      );
      expect(plan.estimatedDaysRemaining, 50);
      expect(plan.isComplete, isFalse);
      expect(plan.recordPage(105).estimatedDaysRemaining, 50);
    });

    test('completing all 604 unique pages marks the plan inactive', () {
      final plan = QuranKhatmaPlan(
        startedAt: start,
        targetType: QuranKhatmaTargetType.dailyPages,
        targetValue: 20,
        completedPages: Set<int>.from(List<int>.generate(603, (i) => i + 1)),
      );
      final completed = plan.recordPage(604);
      expect(completed.isComplete, isTrue);
      expect(completed.isActive, isFalse);
      expect(completed.completedPages.length, 604);
    });
  });
}
