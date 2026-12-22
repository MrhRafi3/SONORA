import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/services/external_link_service.dart';
import '../../../../shared/widgets/settings_tile.dart';
import '../../../../shared/widgets/sonora_glass.dart';
import '../../../home/data/taste_profile_service.dart';
import '../../../home/presentation/home_providers.dart';

/// Concise Privacy Policy & GPL-3.0 licensing overview screen.
class PrivacyPermissionsSettingsScreen extends ConsumerWidget {
  const PrivacyPermissionsSettingsScreen({super.key});

  static const String _licenseUrl =
      'https://github.com/MrhRafi3/SONORA/blob/main/LICENSE';

  Future<void> _confirmClearTasteHistory(
    BuildContext context,
    WidgetRef ref,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Clear taste & recommendation history?'),
        content: const Text(
          'Locally recorded listening completion, skip signals, and personalized recommendations will be cleared. Your liked songs, playlists, and downloaded music remain intact.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Clear'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    await ref.read(tasteProfileProvider.notifier).clearAll();
    await ref
        .read(homeFeedProvider.notifier)
        .clearPersonalizedRecommendations();
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Cleared local taste & recommendation history'),
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final signalCount = ref.watch(
      tasteProfileProvider.select((s) => s.signals.length),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Privacy Policy')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            SonoraGlassContainer.card(
              padding: AppSpacing.insetsMd,
              borderRadius: AppSpacing.roundedXl,
              borderColor: primary.withValues(alpha: 0.28),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(Icons.verified_user_rounded, color: primary, size: 28),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Local-First Privacy',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: primary,
                          ),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'SONORA stores your playlists, liked tracks, listening history, and profile locally on your device. No analytics, ads, or personal tracking are collected.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            height: 1.45,
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.78,
                            ),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Network access is used only to stream audio, fetch lyrics or artwork, and check app releases.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            height: 1.45,
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.65,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            SonoraGlassContainer.card(
              padding: AppSpacing.insetsMd,
              borderRadius: AppSpacing.roundedXl,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(Icons.policy_outlined, color: primary, size: 22),
                      const SizedBox(width: AppSpacing.sm),
                      Text(
                        'Open-Source License',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'SONORA is free, open-source software distributed under the GNU General Public License v3.0 (GPL-3.0).',
                    style: theme.textTheme.bodySmall?.copyWith(
                      height: 1.45,
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.78,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () =>
                            ExternalLinkService.openUrl(context, _licenseUrl),
                        icon: const Icon(Icons.open_in_new_rounded, size: 16),
                        label: const Text('Full GPL-3.0 License'),
                      ),
                      TextButton(
                        onPressed: () => showLicensePage(
                          context: context,
                          applicationName: AppConstants.appName,
                          applicationVersion: AppConstants.appVersion,
                        ),
                        child: const Text('Third-Party Notices'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            SonoraGlassContainer.card(
              borderRadius: AppSpacing.roundedXl,
              child: SettingsTile(
                title: 'Clear Taste & Recommendation History',
                subtitle: signalCount == 0
                    ? 'No local taste signals recorded yet'
                    : '$signalCount local signals stored on device • Reset personalization',
                icon: Icons.auto_fix_off_rounded,
                onTap: () => _confirmClearTasteHistory(context, ref),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
