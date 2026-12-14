import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../shared/widgets/format_badge.dart';
import '../../../../shared/widgets/settings_tile.dart';

/// Minimal, professional About SONORA 1.0.1 screen.
class AboutSettingsScreen extends StatelessWidget {
  const AboutSettingsScreen({super.key});

  static const String _repoUrl = 'https://github.com/MrhRafi3/SONORA';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sonora = context.sonoraTheme;
    final primary = theme.colorScheme.primary;

    return Scaffold(
      appBar: AppBar(title: const Text('About SONORA')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          children: [
            // 1. SONORA app identity card
            Padding(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.xl,
                ),
                decoration: BoxDecoration(
                  color: sonora.surfaceElevated,
                  borderRadius: AppSpacing.roundedXl,
                  border: Border.all(
                    color: primary.withValues(alpha: 0.32),
                    width: 1.2,
                  ),
                ),
                child: Column(
                  children: [
                    Container(
                      width: 60,
                      height: 60,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: primary.withValues(alpha: 0.16),
                        border: Border.all(
                          color: primary.withValues(alpha: 0.5),
                          width: 1.5,
                        ),
                      ),
                      child: Icon(
                        Icons.graphic_eq_rounded,
                        color: primary,
                        size: 30,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      'SONORA',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 2.5,
                        color: primary,
                      ),
                    ),
                    const SizedBox(height: 6),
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
                    const FormatBadge(label: 'Version 1.0.1', isGold: true),
                  ],
                ),
              ),
            ),

            // 2. Developer credit
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
              child: Container(
                padding: AppSpacing.insetsMd,
                decoration: BoxDecoration(
                  color: sonora.surfaceElevated,
                  borderRadius: AppSpacing.roundedMd,
                  border: Border.all(
                    color: theme.colorScheme.outline.withValues(alpha: 0.25),
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: primary.withValues(alpha: 0.16),
                        border: Border.all(
                          color: primary.withValues(alpha: 0.5),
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
            ),
            const SizedBox(height: AppSpacing.md),

            // 3. License (GPL-3.0)
            SettingsTile(
              title: 'License',
              subtitle: 'GPL-3.0 • Tap to view open-source licenses',
              icon: Icons.policy_outlined,
              onTap: () => showLicensePage(
                context: context,
                applicationName: 'SONORA',
                applicationVersion: '1.0.1',
              ),
            ),

            // 4. GitHub repository
            SettingsTile(
              title: 'GitHub',
              subtitle: _repoUrl,
              icon: Icons.code_rounded,
              onTap: () async {
                await Clipboard.setData(const ClipboardData(text: _repoUrl));
                if (!context.mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Copied repository URL: $_repoUrl'),
                  ),
                );
              },
            ),
            const SizedBox(height: AppSpacing.xl),
          ],
        ),
      ),
    );
  }
}
