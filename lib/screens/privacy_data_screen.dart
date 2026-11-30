import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../providers/arena_experience_provider.dart';
import '../providers/family_challenge_provider.dart';
import '../providers/game_journey_provider.dart';
import '../services/privacy_data_service.dart';
import '../widgets/calm_ui.dart';

class PrivacyDataScreen extends StatefulWidget {
  const PrivacyDataScreen({super.key});

  @override
  State<PrivacyDataScreen> createState() => _PrivacyDataScreenState();
}

class _PrivacyDataScreenState extends State<PrivacyDataScreen> {
  bool _busy = false;

  void _snack(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
  }

  Future<bool> _confirmDeletion({
    required String title,
    required String scope,
  }) async {
    return await showDialog<bool>(
          context: context,
          builder: (context) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              title: Text(title),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(scope),
                    const SizedBox(height: 12),
                    const Text(
                      'لن يتغير أي شيء حتى تؤكد. سيُحذف هذا النطاق من الذاكرة المحلية ونسخ الاستعادة التابعة له.',
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'ستبقى سجلات الصلاة وملاحظاتها، وعدادات العبادة، والموقع، وإعدادات التنبيه، وجميع البيانات الأخرى كما هي.',
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('إلغاء'),
                ),
                FilledButton.tonal(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('تأكيد الحذف'),
                ),
              ],
            ),
          ),
        ) ??
        false;
  }

  Future<void> _deleteArenaAndJourney() async {
    if (_busy) return;
    final accepted = await _confirmDeletion(
      title: 'حذف تقدّم الألعاب؟',
      scope:
          'سيُحذف تقدّم رحلة الألعاب والشارات والمهام الأسبوعية وسجل تجارب الصالة وتعليماتها فقط. تبقى تفضيلات العرض والاهتزاز وإمكانية الوصول كما هي.',
    );
    if (!accepted || !mounted) return;

    setState(() => _busy = true);
    try {
      await PrivacyDataService.deleteArenaGameJourneyProgress(
        arenaExperience: context.read<ArenaExperienceProvider>(),
        gameJourney: context.read<GameJourneyProvider>(),
      );
      _snack('حُذف تقدّم الألعاب المحدد؛ بقيت بيانات الصلاة والعبادة وغيرها.');
    } catch (_) {
      _snack('تعذر حذف كل بيانات الألعاب المحلية. لم تُمس البيانات الأخرى.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _deleteFamilyChallenge() async {
    if (_busy) return;
    final accepted = await _confirmDeletion(
      title: 'حذف أسماء وسجل تحدي العائلة؟',
      scope:
          'سيُحذف المشاركون المحفوظون وأسماؤهم وصورهم وسجل المباريات ونتائج التحدي. يبقى عدّاد التسبيح الشخصي محفوظاً بصورة مستقلة.',
    );
    if (!accepted || !mounted) return;

    setState(() => _busy = true);
    try {
      await PrivacyDataService.deleteFamilyChallengeNamesAndHistory(
        familyChallenge: context.read<FamilyChallengeProvider>(),
      );
      _snack(
          'حُذفت أسماء وسجلات تحدي العائلة؛ بقي عدّاد التسبيح والبيانات الأخرى.');
    } catch (_) {
      _snack('تعذر حذف كل نسخ بيانات تحدي العائلة. لم تُمس البيانات الأخرى.');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: CalmPage(
        title: 'الخصوصية والبيانات',
        subtitle: 'تحكم محلي واضح في نطاقات بياناتك',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            CalmCard(
              child: Text(
                'تعمل خيارات الحذف على نطاقات محددة فقط. لا تمس سجلات الصلاة أو ملاحظاتها، وعدادات العبادة، والموقع، وإعدادات التنبيه أو أي بيانات أخرى. لا يوجد حذف شامل للتخزين.',
                style: theme.textTheme.bodyMedium?.copyWith(height: 1.6),
              ),
            ),
            const SizedBox(height: 14),
            CalmCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'تقدّم الألعاب ورحلتها',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 7),
                  const Text(
                    'يشمل سجل تجارب الألعاب وتعليماتها، والمراحل والشارات والتقدّم الأسبوعي. تبقى تفضيلات العرض والاهتزاز وإمكانية الوصول كما هي.',
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _deleteArenaAndJourney,
                    icon: const Icon(Icons.sports_esports_outlined),
                    label: const Text('مسح بيانات الألعاب الشخصية'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            CalmCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'تحدي العائلة',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 7),
                  const Text(
                    'يحذف أسماء المشاركين وصورهم وملفاتهم المحلية وسجل المباريات ونتائج التحدي من المخزن الأساسي ونسخة الاستعادة. يبقى عدّاد التسبيح الشخصي منفصلاً ومحفوظاً.',
                  ),
                  const SizedBox(height: 12),
                  OutlinedButton.icon(
                    onPressed: _busy ? null : _deleteFamilyChallenge,
                    icon: const Icon(Icons.groups_outlined),
                    label: const Text('حذف أسماء وسجل تحدي العائلة'),
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                    ),
                  ),
                ],
              ),
            ),
            if (_busy) ...[
              const SizedBox(height: 14),
              const Center(child: CircularProgressIndicator()),
            ],
          ],
        ),
      ),
    );
  }
}
