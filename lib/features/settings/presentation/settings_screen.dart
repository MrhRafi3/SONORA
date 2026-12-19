import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/external_link_service.dart';
import '../../../shared/widgets/format_badge.dart';
import '../../../shared/widgets/section_header.dart';
import '../../../shared/widgets/sonora_glass.dart';
import '../../../shared/widgets/sonora_profile_avatar.dart';
import '../../collection/domain/collection_models.dart';
import '../../collection/presentation/collection_providers.dart';
import '../../update/domain/update_models.dart';
import '../../update/presentation/update_dialog.dart';
import '../../update/presentation/update_notifier.dart';

/// Glossy, artwork-aware Dynamic Dark Gray Settings screen.
///
/// Features a live-synced Profile header card at the top, clean Spotify-inspired
/// grouped glass cards for everyday controls, a consolidated Advanced section,
/// and a polished About card at the bottom.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  static const String _repoUrl = 'https://github.com/MrhRafi3/SONORA';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final profile = ref.watch(
      onlineCollectionProvider.select((s) => s.profile),
    );

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(title: const Text('Settings')),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Subtle artwork-derived ambient top glow matching Home & Now Playing
          DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: const [0.0, 0.36, 1.0],
                colors: [
                  primary.withValues(alpha: 0.11),
                  theme.scaffoldBackgroundColor.withValues(alpha: 0.96),
                  theme.scaffoldBackgroundColor,
                ],
              ),
            ),
          ),
          SafeArea(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                172,
              ),
              children: [
                const SectionHeader(title: 'Profile'),
                _GlossyProfileCard(profile: profile, theme: theme),

                const SizedBox(height: AppSpacing.md),
                const SectionHeader(title: 'Playback & Audio'),
                _GlossySettingsGroup(
                  theme: theme,
                  children: [
                    _SettingsRow(
                      icon: Icons.play_circle_outline_rounded,
                      title: 'Playback',
                      subtitle: 'Streaming quality, crossfade & gapless',
                      onTap: () => context.push('/settings/playback'),
                    ),
                    _SettingsDivider(theme: theme),
                    _SettingsRow(
                      icon: Icons.tune_rounded,
                      title: 'Equalizer',
                      subtitle: '10-band graphic EQ & sound presets',
                      onTap: () => context.push('/equalizer'),
                    ),
                  ],
                ),

                const SizedBox(height: AppSpacing.md),
                const SectionHeader(title: 'Storage & Preferences'),
                _GlossySettingsGroup(
                  theme: theme,
                  children: [
                    _SettingsRow(
                      icon: Icons.storage_outlined,
                      title: 'Downloads & Storage',
                      subtitle: 'Cache management & listening history',
                      onTap: () => context.push('/settings/library'),
                    ),
                    _SettingsDivider(theme: theme),
                    _SettingsRow(
                      icon: Icons.notifications_none_rounded,
                      title: 'Notifications',
                      subtitle: 'Lock screen & media session controls',
                      onTap: () => context.push('/settings/notifications'),
                    ),
                    _SettingsDivider(theme: theme),
                    _SettingsRow(
                      icon: Icons.security_rounded,
                      title: 'Privacy',
                      subtitle: 'Local data storage & streaming policy',
                      onTap: () => context.push('/settings/privacy'),
                    ),
                  ],
                ),

                const SizedBox(height: AppSpacing.md),
                const SectionHeader(title: 'Advanced'),
                _GlossySettingsGroup(
                  theme: theme,
                  children: [
                    _SettingsRow(
                      icon: Icons.settings_suggest_outlined,
                      title: 'Advanced',
                      subtitle:
                          'Dynamic Dark Gray accents, lyrics automation & diagnostics',
                      onTap: () => context.push('/settings/advanced'),
                    ),
                  ],
                ),

                const SizedBox(height: AppSpacing.lg),
                const SectionHeader(title: 'About'),
                _AboutSummaryCard(
                  theme: theme,
                  primary: primary,
                  repoUrl: _repoUrl,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _GlossyProfileCard extends StatelessWidget {
  const _GlossyProfileCard({required this.profile, required this.theme});

  final UserProfile profile;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    final primary = theme.colorScheme.primary;
    return SonoraGlassContainer(
      key: const Key('settings_profile_card'),
      borderRadius: AppSpacing.roundedXl,
      blurSigma: 14,
      tintColor: theme.colorScheme.surface.withValues(alpha: 0.72),
      borderColor: Colors.white.withValues(alpha: 0.12),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: () => context.push('/profile'),
          borderRadius: AppSpacing.roundedXl,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: primary.withValues(alpha: 0.65),
                      width: 1.5,
                    ),
                  ),
                  child: SonoraProfileAvatar(
                    size: 54,
                    displayName: profile.displayName,
                    avatarColorValue: profile.avatarColorValue,
                    avatarPath: profile.avatarPath,
                    zoom: profile.avatarZoom,
                    offsetX: profile.avatarOffsetX,
                    offsetY: profile.avatarOffsetY,
                  ),
                ),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        profile.displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '@${profile.username}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.68,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: () => context.push('/profile/edit'),
                  style: OutlinedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    side: BorderSide(color: primary.withValues(alpha: 0.45)),
                    shape: const RoundedRectangleBorder(
                      borderRadius: AppSpacing.roundedFull,
                    ),
                  ),
                  icon: Icon(Icons.edit_outlined, size: 16, color: primary),
                  label: Text('Edit', style: TextStyle(color: primary)),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _GlossySettingsGroup extends StatelessWidget {
  const _GlossySettingsGroup({required this.theme, required this.children});

  final ThemeData theme;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return SonoraGlassContainer(
      borderRadius: AppSpacing.roundedLg,
      blurSigma: 12,
      tintColor: theme.colorScheme.surface.withValues(alpha: 0.68),
      borderColor: Colors.white.withValues(alpha: 0.10),
      child: Material(
        type: MaterialType.transparency,
        child: Column(mainAxisSize: MainAxisSize.min, children: children),
      ),
    );
  }
}

class _SettingsRow extends StatelessWidget {
  const _SettingsRow({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    return ListTile(
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 4,
      ),
      leading: Container(
        width: 38,
        height: 38,
        decoration: BoxDecoration(
          borderRadius: AppSpacing.roundedSm,
          color: primary.withValues(alpha: 0.14),
          border: Border.all(
            color: primary.withValues(alpha: 0.28),
            width: 0.8,
          ),
        ),
        child: Icon(icon, size: 20, color: primary),
      ),
      title: Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w600,
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.62),
              ),
            )
          : null,
      trailing: Icon(
        Icons.chevron_right_rounded,
        size: 20,
        color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
      ),
      onTap: onTap,
    );
  }
}

class _SettingsDivider extends StatelessWidget {
  const _SettingsDivider({required this.theme});

  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      indent: 66,
      color: theme.colorScheme.outline.withValues(alpha: 0.16),
    );
  }
}

class _AboutSummaryCard extends StatelessWidget {
  const _AboutSummaryCard({
    required this.theme,
    required this.primary,
    required this.repoUrl,
  });

  final ThemeData theme;
  final Color primary;
  final String repoUrl;

  @override
  Widget build(BuildContext context) {
    return SonoraGlassContainer(
      borderRadius: AppSpacing.roundedXl,
      blurSigma: 12,
      tintColor: theme.colorScheme.surface.withValues(alpha: 0.68),
      borderColor: Colors.white.withValues(alpha: 0.11),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.md,
                AppSpacing.sm,
              ),
              child: Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: primary.withValues(alpha: 0.15),
                      border: Border.all(color: primary.withValues(alpha: 0.4)),
                    ),
                    child: Icon(
                      Icons.graphic_eq_rounded,
                      color: primary,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'SONORA',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            letterSpacing: 1.6,
                            color: primary,
                          ),
                        ),
                        Text(
                          'High-fidelity music streaming',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.65,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const FormatBadge(
                    label: 'v${AppConstants.appVersion}',
                    isGold: true,
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: AppSpacing.xs,
              ),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: primary.withValues(alpha: 0.10),
                  borderRadius: AppSpacing.roundedMd,
                  border: Border.all(color: primary.withValues(alpha: 0.28)),
                ),
                child: Row(
                  children: [
                    Icon(Icons.person_rounded, size: 18, color: primary),
                    const SizedBox(width: 10),
                    Text(
                      'DEVELOPED BY',
                      style: theme.textTheme.labelSmall?.copyWith(
                        letterSpacing: 1.1,
                        fontWeight: FontWeight.w700,
                        color: theme.colorScheme.onSurface.withValues(
                          alpha: 0.65,
                        ),
                      ),
                    ),
                    const Spacer(),
                    Text(
                      'MRH RAFI',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: primary,
                        letterSpacing: 0.8,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 4),
            _SettingsDivider(theme: theme),
            _CheckForUpdatesTile(theme: theme, primary: primary),
            _SettingsDivider(theme: theme),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: 2,
              ),
              leading: Icon(Icons.code_rounded, size: 21, color: primary),
              title: const Text('GitHub Repository'),
              subtitle: Text(
                repoUrl,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Icon(
                Icons.open_in_new_rounded,
                size: 18,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
              ),
              onTap: () => ExternalLinkService.openUrl(context, repoUrl),
            ),
            _SettingsDivider(theme: theme),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: 2,
              ),
              leading: Icon(Icons.policy_outlined, size: 21, color: primary),
              title: const Text('GPL-3.0 License'),
              subtitle: const Text('Open-source license & attributions'),
              trailing: Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
              ),
              onTap: () => showLicensePage(
                context: context,
                applicationName: AppConstants.appName,
                applicationVersion: AppConstants.appVersion,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _CheckForUpdatesTile extends ConsumerWidget {
  const _CheckForUpdatesTile({required this.theme, required this.primary});

  final ThemeData theme;
  final Color primary;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final supportsUpdateCheck = ref
        .watch(updatePlatformBridgeProvider)
        .supportsUpdateCheck;
    if (!supportsUpdateCheck) {
      return const SizedBox.shrink();
    }
    final updateState = ref.watch(updateProvider);
    final isChecking = updateState.stage == UpdateStage.checking;

    final subtitle = switch (updateState.stage) {
      UpdateStage.checking => 'Checking GitHub Releases...',
      UpdateStage.available =>
        'Update available: v${updateState.availableRelease?.version}',
      UpdateStage.upToDate => 'Up to date (v${updateState.installedVersion})',
      UpdateStage.error =>
        updateState.errorMessage ?? 'Unable to check for updates',
      _ => 'Installed: v${AppConstants.appVersion} (GitHub Releases)',
    };

    return ListTile(
      key: const Key('settings_check_updates_tile'),
      contentPadding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.md,
        vertical: 2,
      ),
      leading: Icon(Icons.system_update_rounded, size: 21, color: primary),
      title: const Text('Check for Updates'),
      subtitle: Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: isChecking
          ? SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2, color: primary),
            )
          : Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
            ),
      onTap: isChecking
          ? null
          : () async {
              await ref
                  .read(updateProvider.notifier)
                  .checkForUpdates(manual: true);
              if (!context.mounted) return;
              final next = ref.read(updateProvider);
              if (next.stage == UpdateStage.available &&
                  next.availableRelease != null) {
                await showSonoraUpdateDialog(context);
              } else if (next.stage == UpdateStage.upToDate ||
                  next.stage == UpdateStage.error) {
                final messenger = ScaffoldMessenger.maybeOf(context);
                messenger?.hideCurrentSnackBar();
                messenger?.showSnackBar(
                  SnackBar(
                    behavior: SnackBarBehavior.floating,
                    content: Text(
                      next.stage == UpdateStage.upToDate
                          ? (next.statusMessage ??
                                'SONORA is already up to date.')
                          : (next.errorMessage ??
                                'Could not check for updates.'),
                    ),
                  ),
                );
              }
            },
    );
  }
}
