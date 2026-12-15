import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../app/theme/theme_accent.dart';
import '../../../../shared/widgets/section_header.dart';
import '../settings_providers.dart';

/// Consolidated Advanced settings for appearance tuning, lyrics automation,
/// accessibility motion, and internal cache/diagnostic controls.
class AdvancedSettingsScreen extends ConsumerWidget {
  const AdvancedSettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final sonora = context.sonoraTheme;
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final currentAccent = ref.watch(themeAccentProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Advanced')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.md,
            AppSpacing.sm,
            AppSpacing.md,
            AppSpacing.xl,
          ),
          children: [
            const SectionHeader(
              title: 'Appearance & Theme',
              subtitle: 'Dynamic Dark Gray engine and fallback accent',
            ),
            _AdvancedGroupCard(
              sonora: sonora,
              theme: theme,
              children: [
                ListTile(
                  leading: Icon(
                    Icons.palette_outlined,
                    color: theme.colorScheme.primary,
                  ),
                  title: const Text('Appearance & Accent Palette'),
                  subtitle: Text(
                    'Dynamic Dark Gray • Fallback: ${currentAccent.name}',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/settings/appearance'),
                ),
                Divider(
                  height: 1,
                  color: theme.colorScheme.outline.withValues(alpha: 0.14),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.motion_photos_off_outlined),
                  title: const Text('Reduced Motion'),
                  subtitle: const Text(
                    'Minimize non-essential transitions across screens',
                  ),
                  value: settings.reducedMotion,
                  onChanged: notifier.setReducedMotion,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            const SectionHeader(
              title: 'Lyrics & Metadata',
              subtitle: 'LRCLIB lookup and synchronization behavior',
            ),
            _AdvancedGroupCard(
              sonora: sonora,
              theme: theme,
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.lyrics_outlined),
                  title: const Text('Auto-Fetch Lyrics'),
                  subtitle: const Text(
                    'Look up synced LRCLIB lyrics automatically on play',
                  ),
                  value: settings.autoFetchLyrics,
                  onChanged: notifier.setAutoFetchLyrics,
                ),
                Divider(
                  height: 1,
                  color: theme.colorScheme.outline.withValues(alpha: 0.14),
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.vertical_align_center_rounded),
                  title: const Text('Auto-Scroll Lyrics'),
                  subtitle: const Text(
                    'Follow active playback timestamp in full lyrics view',
                  ),
                  value: settings.autoScrollLyrics,
                  onChanged: notifier.setAutoScrollLyrics,
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.md),
            const SectionHeader(
              title: 'Diagnostics & Maintenance',
              subtitle: 'Internal cache, streaming policy & playback logs',
            ),
            _AdvancedGroupCard(
              sonora: sonora,
              theme: theme,
              children: [
                ListTile(
                  leading: const Icon(Icons.storage_outlined),
                  title: const Text('Cache & Library Maintenance'),
                  subtitle: const Text(
                    'Inspect storage usage and clear temporary caches',
                  ),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => context.push('/settings/library'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _AdvancedGroupCard extends StatelessWidget {
  const _AdvancedGroupCard({
    required this.sonora,
    required this.theme,
    required this.children,
  });

  final SonoraThemeExtension sonora;
  final ThemeData theme;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: sonora.surfaceElevated,
      shape: RoundedRectangleBorder(
        borderRadius: AppSpacing.roundedLg,
        side: BorderSide(
          color: theme.colorScheme.outline.withValues(alpha: 0.18),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(mainAxisSize: MainAxisSize.min, children: children),
    );
  }
}
