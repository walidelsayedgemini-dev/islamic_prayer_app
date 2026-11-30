import '../providers/arena_experience_provider.dart';
import '../providers/family_challenge_provider.dart';
import '../providers/game_journey_provider.dart';

/// Local-only deletion operations with explicit, provider-owned scopes.
/// No operation clears SharedPreferences globally or touches prayer, location,
/// alarm, or unrelated application data.
class PrivacyDataService {
  const PrivacyDataService._();

  static Future<void> deleteArenaGameJourneyProgress({
    required ArenaExperienceProvider arenaExperience,
    required GameJourneyProvider gameJourney,
  }) async {
    await arenaExperience.clearPersonalProgress();
    await gameJourney.clearPersonalProgress();
  }

  static Future<void> deleteFamilyChallengeNamesAndHistory({
    required FamilyChallengeProvider familyChallenge,
  }) async {
    await familyChallenge.clearNamesAndHistory();
  }
}
