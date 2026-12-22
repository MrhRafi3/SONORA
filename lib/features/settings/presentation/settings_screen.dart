import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/constants/app_constants.dart';
import '../../../shared/widgets/format_badge.dart';
import '../../../shared/widgets/sonora_glass.dart';
import '../../../shared/widgets/sonora_profile_avatar.dart';
import '../../../shared/widgets/sonora_profile_popup.dart';
import '../../collection/domain/collection_models.dart';
import '../../collection/presentation/collection_providers.dart';
import '../../equalizer/presentation/equalizer_providers.dart';
import '../../player/presentation/player_state.dart';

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
    final hasActiveTrack = ref.watch(
      playerProvider.select((s) => s.track != null),
    );
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final listBottomPadding = (hasActiveTrack ? 164.0 : 104.0) + bottomInset;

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
            bottom: false,
            child: ListView(
              padding: EdgeInsets.fromLTRB(
                AppSpacing.md,
                AppSpacing.xs,
                AppSpacing.md,
                listBottomPadding,
              ),
              children: [
                const _SettingsSectionLabel(title: 'Profile'),
                _GlossyProfileCard(profile: profile, theme: theme),

                const SizedBox(height: 10),
                const _SettingsSectionLabel(title: 'Audio'),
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

                const SizedBox(height: 10),
                const _SettingsSectionLabel(title: 'Legal & Support'),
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

                const SizedBox(height: 12),
                _AboutSummaryCard(theme: theme, primary: primary),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SettingsSectionLabel extends StatelessWidget {
  const _SettingsSectionLabel({required this.title});

  final String title;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(left: 4, bottom: 5),
      child: Text(
        title,
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
          color: theme.colorScheme.onSurface.withValues(alpha: 0.88),
        ),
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
    return SonoraGlassContainer.card(
      key: const Key('settings_profile_card'),
      borderRadius: AppSpacing.roundedXl,
      tintColor: theme.colorScheme.surface.withValues(alpha: 0.72),
      borderColor: Colors.white.withValues(alpha: 0.12),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: () => showSonoraProfilePopup(context, profile),
          borderRadius: AppSpacing.roundedXl,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: primary.withValues(alpha: 0.72),
                      width: 1.5,
                    ),
                  ),
                  child: SonoraProfileAvatar(
                    size: 48,
                    displayName: profile.displayName,
                    avatarColorValue: profile.avatarColorValue,
                    avatarPath: profile.avatarPath,
                    zoom: profile.avatarZoom,
                    offsetX: profile.avatarOffsetX,
                    offsetY: profile.avatarOffsetY,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    profile.displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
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
                  icon: Icon(Icons.edit_outlined, size: 15, color: primary),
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
    return SonoraGlassContainer.card(
      borderRadius: AppSpacing.roundedLg,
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
      dense: true,
      visualDensity: const VisualDensity(vertical: -2),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 1),
      leading: Container(
        width: 34,
        height: 34,
        decoration: BoxDecoration(
          borderRadius: AppSpacing.roundedSm,
          color: primary.withValues(alpha: 0.14),
          border: Border.all(
            color: primary.withValues(alpha: 0.28),
            width: 0.8,
          ),
        ),
        child: Icon(icon, size: 18, color: primary),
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
                fontSize: 11.5,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.62),
              ),
            )
          : null,
      trailing: Icon(
        Icons.chevron_right_rounded,
        size: 19,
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
      indent: 60,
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
    return SonoraGlassContainer.card(
      key: const Key('settings_about_card'),
      borderRadius: AppSpacing.roundedXl,
      tintColor: theme.colorScheme.surface.withValues(alpha: 0.68),
      borderColor: Colors.white.withValues(alpha: 0.11),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 14,
        ),
        child: Column(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: primary.withValues(alpha: 0.14),
                border: Border.all(
                  color: primary.withValues(alpha: 0.45),
                  width: 1.4,
                ),
              ),
              child: ClipOval(
                child: Image.asset(
                  'assets/branding/sonora_logo.png',
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) =>
                      Icon(Icons.graphic_eq_rounded, color: primary, size: 24),
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'SONORA',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
                letterSpacing: 2.2,
                color: primary,
              ),
            ),
            const SizedBox(height: 3),
            Text(
              'MRH STUDIO',
              textAlign: TextAlign.center,
              style: theme.textTheme.labelMedium?.copyWith(
                letterSpacing: 2.0,
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.78),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Developed by MRH RAFI',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w600,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.72),
              ),
            ),
            const SizedBox(height: 8),
            const FormatBadge(
              label: 'v${AppConstants.appVersion}',
              isGold: true,
            ),
          ],
        ),
      ),
    );
  }
}
