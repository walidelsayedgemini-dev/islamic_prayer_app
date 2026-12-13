import 'tasbih_challenge.dart';

class TasbihResetSnapshot {
  const TasbihResetSnapshot({
    required this.counter,
    required this.activeChallengeId,
    required this.activeChallengeProgress,
    this.target,
    this.selectedDhikrIndex,
    this.activeChallengeTarget,
    this.activeChallengeSignature,
  });

  static const int maxPersistedCount = 1000000000;
  static const int maxTarget = 100000;
  static const int maxDhikrIndex = 999;

  final int counter;
  final String? activeChallengeId;
  final int activeChallengeProgress;
  final int? target;
  final int? selectedDhikrIndex;
  final int? activeChallengeTarget;
  final String? activeChallengeSignature;

  Map<String, dynamic> toJson() => {
        'counter': counter,
        'activeChallengeId': activeChallengeId,
        'activeChallengeProgress': activeChallengeProgress,
        if (target != null) 'target': target,
        if (selectedDhikrIndex != null)
          'selectedDhikrIndex': selectedDhikrIndex,
        if (activeChallengeTarget != null)
          'activeChallengeTarget': activeChallengeTarget,
        if (activeChallengeSignature != null)
          'activeChallengeSignature': activeChallengeSignature,
      };

  static TasbihResetSnapshot? fromJson(
    Map<String, dynamic> json, {
    int? currentCounter,
    String? currentActiveChallengeId,
    int? currentActiveChallengeProgress,
    int? currentTarget,
    int? currentSelectedDhikrIndex,
    int? currentActiveChallengeTarget,
    String? currentActiveChallengeSignature,
    Iterable<String> knownChallengeIds = const <String>[],
  }) {
    final counter = _strictInt(json['counter'], maxPersistedCount);
    final progress =
        _strictInt(json['activeChallengeProgress'], maxPersistedCount);
    if (counter == null || progress == null) return null;

    final rawId = json['activeChallengeId'];
    if (rawId != null && (rawId is! String || rawId.isEmpty)) return null;
    final activeChallengeId = rawId as String?;

    final knownIds = <String>{
      ...TasbihChallengesCatalog.builtIn.map((challenge) => challenge.id),
      ...knownChallengeIds,
    };
    if (activeChallengeId != null && !knownIds.contains(activeChallengeId)) {
      return null;
    }

    final target = _optionalStrictInt(json['target'], maxTarget);
    final selectedDhikrIndex =
        _optionalStrictInt(json['selectedDhikrIndex'], maxDhikrIndex);
    final activeChallengeTarget =
        _optionalStrictInt(json['activeChallengeTarget'], maxTarget);
    final rawSignature = json['activeChallengeSignature'];
    if (rawSignature != null &&
        (rawSignature is! String || rawSignature.isEmpty)) {
      return null;
    }
    final activeChallengeSignature = rawSignature as String?;
    if ((json.containsKey('target') && target == null) ||
        (json.containsKey('selectedDhikrIndex') &&
            selectedDhikrIndex == null) ||
        (json.containsKey('activeChallengeTarget') &&
            activeChallengeTarget == null) ||
        (json.containsKey('activeChallengeSignature') &&
            activeChallengeSignature == null)) {
      return null;
    }
    if (activeChallengeId == null && progress != 0) return null;
    if (activeChallengeId != null && counter != progress) return null;

    final hasCurrentContext = currentCounter != null ||
        currentActiveChallengeId != null ||
        currentActiveChallengeProgress != null ||
        currentTarget != null ||
        currentSelectedDhikrIndex != null ||
        currentActiveChallengeTarget != null ||
        currentActiveChallengeSignature != null;
    if (hasCurrentContext) {
      if (currentCounter != 0 ||
          currentActiveChallengeId != activeChallengeId ||
          currentActiveChallengeProgress != 0) {
        return null;
      }
      if (currentTarget != null && target != currentTarget) return null;
      if (currentSelectedDhikrIndex != null &&
          selectedDhikrIndex != currentSelectedDhikrIndex) {
        return null;
      }
      if (currentActiveChallengeId != null &&
          currentActiveChallengeTarget != null &&
          activeChallengeTarget != currentActiveChallengeTarget) {
        return null;
      }
      if (currentActiveChallengeId != null &&
          activeChallengeSignature != currentActiveChallengeSignature) {
        return null;
      }
    }

    return TasbihResetSnapshot(
      counter: counter,
      activeChallengeId: activeChallengeId,
      activeChallengeProgress: progress,
      target: target,
      selectedDhikrIndex: selectedDhikrIndex,
      activeChallengeTarget: activeChallengeTarget,
      activeChallengeSignature: activeChallengeSignature,
    );
  }

  static int? _optionalStrictInt(Object? value, int max) {
    if (value == null) return null;
    return _strictInt(value, max);
  }

  static int? _strictInt(Object? value, int max) {
    if (value is! int || value < 0 || value > max) return null;
    return value;
  }
}
