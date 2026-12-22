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
import '../../equalizer/presentation/equalizer_providers.dart';

/// SONORA Settings screen structured into five focused Liquid Glass sections:
/// Profile, Equalizer, Privacy Policy, Feedback, and About.
class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final profile = ref.watch(
      onlineCollectionProvider.select((s) => s.profile),
    );
    final eqEnabled = ref.watch(
      equalizerProvider.select((s) => s.isEnabled && s.isHardwareEqSupported),
    );
    final eqPreset = ref.watch(equalizerProvider.select((s) => s.activePreset));

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(title: const Text('Settings')),
      body: Stack(
        fit: StackFit.expand,
        children: [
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
                const SectionHeader(title: 'Audio'),
                _GlossySettingsGroup(
                  theme: theme,
                  children: [
                    _SettingsRow(
                      icon: Icons.tune_rounded,
                      title: 'Equalizer',
                      subtitle: eqEnabled
                          ? 'Active: $eqPreset • Graphic EQ & DSP'
                          : 'Graphic EQ, sound presets & preamp',
                      onTap: () => context.push('/equalizer'),
                    ),
                  ],
                ),

                const SizedBox(height: AppSpacing.md),
                const SectionHeader(title: 'Legal & Support'),
                _GlossySettingsGroup(
                  theme: theme,
                  children: [
                    _SettingsRow(
                      icon: Icons.verified_user_outlined,
                      title: 'Privacy Policy',
                      subtitle: 'Local-first privacy & GPL-3.0 license',
                      onTap: () => context.push('/settings/privacy'),
                    ),
                    _SettingsDivider(theme: theme),
                    _SettingsRow(
                      icon: Icons.mail_outline_rounded,
                      title: 'Feedback',
                      subtitle: 'Send feedback via your email app',
                      onTap: () => context.push('/settings/feedback'),
                    ),
                  ],
                ),

                const SizedBox(height: AppSpacing.md),
                const SectionHeader(title: 'About'),
                _AboutSummaryCard(theme: theme, primary: primary),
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
                  padding: const EdgeInsets.all(2.5),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: primary.withValues(alpha: 0.72),
                      width: 1.6,
                    ),
                  ),
                  child: SonoraProfileAvatar(
                    size: 58,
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
                      if (profile.bio.isNotEmpty) ...[
                        const SizedBox(height: 3),
                        Text(
                          profile.bio,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.52,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: AppSpacing.xs),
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
  const _AboutSummaryCard({required this.theme, required this.primary});

  final ThemeData theme;
  final Color primary;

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
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: primary.withValues(alpha: 0.15),
                      border: Border.all(color: primary.withValues(alpha: 0.4)),
                    ),
                    child: ClipOval(
                      child: Image.asset(
                        'assets/branding/sonora_logo.png',
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Icon(
                          Icons.graphic_eq_rounded,
                          color: primary,
                          size: 24,
                        ),
                      ),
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
                          'MRH STUDIO • High-fidelity audio player',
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
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: 2,
              ),
              leading: Icon(Icons.code_rounded, size: 21, color: primary),
              title: const Text('GitHub Repository'),
              subtitle: const Text(
                AppConstants.githubRepoUrl,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              trailing: Icon(
                Icons.open_in_new_rounded,
                size: 18,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
              ),
              onTap: () => ExternalLinkService.openUrl(
                context,
                AppConstants.githubRepoUrl,
              ),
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
            _SettingsDivider(theme: theme),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.md,
                vertical: 2,
              ),
              leading: Icon(
                Icons.info_outline_rounded,
                size: 21,
                color: primary,
              ),
              title: const Text('About SONORA'),
              subtitle: const Text('Studio, developer & project details'),
              trailing: Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
              ),
              onTap: () => context.push('/settings/about'),
            ),
          ],
        ),
      ),
    );
  }
}
