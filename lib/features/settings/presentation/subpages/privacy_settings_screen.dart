import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../app/theme/app_colors.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/utils/platform_env.dart';
import '../../../../shared/widgets/section_header.dart';
import '../../../../shared/widgets/settings_tile.dart';
import '../../../../shared/widgets/sonora_glass.dart';
import '../../../home/data/taste_profile_service.dart';
import '../../../home/presentation/home_providers.dart';

/// Subpage explaining privacy policies, zero tracking commitments, and device permissions.
class PrivacyPermissionsSettingsScreen extends ConsumerWidget {
  const PrivacyPermissionsSettingsScreen({super.key});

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
    final sonora = context.sonoraTheme;
    final signalCount = ref.watch(
      tasteProfileProvider.select((s) => s.signals.length),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Privacy & Permissions')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          children: [
            SonoraGlassContainer.card(
              margin: const EdgeInsets.all(AppSpacing.md),
              padding: AppSpacing.insetsMd,
              borderRadius: AppSpacing.roundedLg,
              tintColor: sonora.surfaceElevated.withValues(alpha: 0.78),
              borderColor: AppColors.darkAccent.withValues(alpha: 0.3),
              child: Row(
                children: [
                  const Icon(
                    Icons.verified_user_rounded,
                    color: AppColors.darkAccent,
                    size: 32,
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Private by Design',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: AppColors.darkAccent,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'SONORA does not collect, transmit, or monetize your listening habits. Zero analytics, zero ads, zero telemetry.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.75,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SectionHeader(
              title: 'Device Permissions',
              subtitle: 'System capabilities required for music playback',
            ),
            const SettingsTile(
              title: 'Storage & Media Access',
              subtitle:
                  'Used when selecting custom profile or playlist images on your device',
              icon: Icons.folder_shared_rounded,
            ),
            if (!isMacOS)
              const SettingsTile(
                title: 'Notification Permissions',
                subtitle:
                    'Required on Android 13+ to render system media controls in the notification drawer',
                icon: Icons.notifications_none_rounded,
              ),
            const SizedBox(height: AppSpacing.md),
            const SectionHeader(
              title: 'Data & Processing',
              subtitle: 'Local storage & minimal network scope',
            ),
            const SettingsTile(
              title: 'Local Preferences & Cache',
              subtitle:
                  'Playlists, liked tracks, lyrics cache, and settings are stored locally on your device',
              icon: Icons.developer_board_rounded,
            ),
            SettingsTile(
              title: 'Clear Taste & Recommendation History',
              subtitle: signalCount == 0
                  ? 'No local taste signals recorded yet'
                  : '$signalCount local signals stored on device • Reset personalization',
              icon: Icons.auto_fix_off_rounded,
              onTap: () => _confirmClearTasteHistory(context, ref),
            ),
            const SettingsTile(
              title: 'Streaming & Metadata Only',
              subtitle:
                  'Network requests are limited to catalog streams, lyrics, artwork, and release checks',
              icon: Icons.public_rounded,
            ),
            const SizedBox(height: AppSpacing.xl),
          ],
        ),
      ),
    );
  }
}
