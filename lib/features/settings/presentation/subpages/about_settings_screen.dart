import 'package:material_ui/material_ui.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/services/external_link_service.dart';
import '../../../../shared/widgets/format_badge.dart';
import '../../../../shared/widgets/settings_tile.dart';
import '../../../../shared/widgets/sonora_glass.dart';

/// Minimal, Liquid Glass About SONORA screen.
class AboutSettingsScreen extends StatelessWidget {
  const AboutSettingsScreen({super.key});

  static const String _repoUrl = AppConstants.githubRepoUrl;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return Scaffold(
      appBar: AppBar(title: const Text('About SONORA')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            SonoraGlassContainer.card(
              padding: const EdgeInsets.symmetric(
                horizontal: AppSpacing.lg,
                vertical: AppSpacing.xl,
              ),
              borderRadius: AppSpacing.roundedXl,
              borderColor: primary.withValues(alpha: 0.30),
              child: Column(
                children: [
                  Container(
                    width: 64,
                    height: 64,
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
                        errorBuilder: (_, _, _) => Icon(
                          Icons.graphic_eq_rounded,
                          color: primary,
                          size: 30,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    'SONORA',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 2.4,
                      color: primary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'MRH STUDIO',
                    style: theme.textTheme.labelMedium?.copyWith(
                      letterSpacing: 1.8,
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.72,
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'A modern online music streaming application.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.78,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  const FormatBadge(
                    label: 'Version ${AppConstants.appVersion}',
                    isGold: true,
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            SonoraGlassContainer.card(
              padding: AppSpacing.insetsMd,
              borderRadius: AppSpacing.roundedXl,
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: primary.withValues(alpha: 0.16),
                      border: Border.all(
                        color: primary.withValues(alpha: 0.45),
                      ),
                    ),
                    child: Icon(Icons.person_rounded, color: primary),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'DEVELOPER',
                          style: theme.textTheme.labelSmall?.copyWith(
                            letterSpacing: 1.2,
                            fontWeight: FontWeight.w800,
                            color: primary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'MRH RAFI',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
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
              borderRadius: AppSpacing.roundedXl,
              child: Column(
                children: [
                  SettingsTile(
                    title: 'License',
                    subtitle: 'GNU General Public License v3.0 (GPL-3.0)',
                    icon: Icons.policy_outlined,
                    onTap: () => showLicensePage(
                      context: context,
                      applicationName: AppConstants.appName,
                      applicationVersion: AppConstants.appVersion,
                    ),
                  ),
                  Divider(
                    height: 1,
                    indent: 56,
                    color: theme.colorScheme.outline.withValues(alpha: 0.16),
                  ),
                  SettingsTile(
                    title: 'GitHub',
                    subtitle: _repoUrl,
                    icon: Icons.code_rounded,
                    onTap: () => ExternalLinkService.openUrl(context, _repoUrl),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
          ],
        ),
      ),
    );
  }
}
