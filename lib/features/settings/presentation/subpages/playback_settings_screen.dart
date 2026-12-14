import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../shared/widgets/section_header.dart';
import '../../../../shared/widgets/settings_tile.dart';
import '../settings_providers.dart';

/// Subpage for online streaming quality, playback transitions, and lyrics behavior.
class PlaybackSettingsScreen extends ConsumerWidget {
  const PlaybackSettingsScreen({super.key});

  void _showQualityDialog(
    BuildContext context,
    WidgetRef ref,
    StreamingAudioQuality current,
  ) {
    showDialog<void>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Streaming Audio Quality'),
        children: StreamingAudioQuality.values.map((q) {
          final isSelected = q == current;
          return ListTile(
            leading: Icon(
              isSelected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              color: isSelected ? Theme.of(ctx).colorScheme.primary : null,
            ),
            title: Text(q.label),
            onTap: () {
              ref.read(settingsProvider.notifier).setAudioQuality(q);
              Navigator.pop(ctx);
            },
          );
        }).toList(),
      ),
    );
  }

  void _showCrossfadeDialog(
    BuildContext context,
    WidgetRef ref,
    double initialSeconds,
  ) {
    showDialog<void>(
      context: context,
      builder: (_) => _CrossfadeDialog(initialSeconds: initialSeconds),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    final notifier = ref.read(settingsProvider.notifier);
    final primary = Theme.of(context).colorScheme.primary;

    return Scaffold(
      appBar: AppBar(title: const Text('Playback & Streaming')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
          children: [
            const SectionHeader(
              title: 'Streaming & Data Usage',
              subtitle: 'Online audio quality and network preferences',
            ),
            SettingsTile(
              title: 'Streaming Quality',
              subtitle: settings.audioQuality.label,
              icon: Icons.high_quality_rounded,
              onTap: () =>
                  _showQualityDialog(context, ref, settings.audioQuality),
            ),
            SettingsTile(
              title: 'Stream on Wi-Fi Only',
              subtitle: 'Reduce mobile data usage when away from Wi-Fi',
              icon: Icons.wifi_rounded,
              trailing: Switch.adaptive(
                value: settings.wifiOnlyStreaming,
                activeTrackColor: primary,
                onChanged: notifier.setWifiOnlyStreaming,
              ),
            ),
            SettingsTile(
              title: 'Radio Autoplay',
              subtitle: 'Continue with similar online tracks when queue ends',
              icon: Icons.radio_rounded,
              trailing: Switch.adaptive(
                value: settings.radioAutoplay,
                activeTrackColor: primary,
                onChanged: notifier.setRadioAutoplay,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            const SectionHeader(
              title: 'Playback & Transitions',
              subtitle: 'Gapless flow, normalization, and accessories',
            ),
            SettingsTile(
              title: 'Gapless Playback',
              subtitle: 'Seamless track transitions without silence',
              icon: Icons.all_inclusive_rounded,
              trailing: Switch.adaptive(
                value: settings.gaplessPlayback,
                activeTrackColor: primary,
                onChanged: notifier.setGapless,
              ),
            ),
            SettingsTile(
              title: 'Crossfade',
              subtitle: settings.crossfadeSeconds == 0
                  ? 'Off'
                  : '${settings.crossfadeSeconds.toStringAsFixed(1)}s overlap',
              icon: Icons.compare_arrows_rounded,
              onTap: () =>
                  _showCrossfadeDialog(context, ref, settings.crossfadeSeconds),
            ),
            SettingsTile(
              title: 'Loudness Normalization',
              subtitle: 'Balance volume levels across different tracks',
              icon: Icons.volume_up_rounded,
              trailing: Switch.adaptive(
                value: settings.replayGain,
                activeTrackColor: primary,
                onChanged: notifier.setReplayGain,
              ),
            ),
            SettingsTile(
              title: 'Pause on Disconnect',
              subtitle: 'Pause automatically when headphones disconnect',
              icon: Icons.headset_off_rounded,
              trailing: Switch.adaptive(
                value: settings.pauseOnDisconnect,
                activeTrackColor: primary,
                onChanged: notifier.setPauseOnDisconnect,
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            const SectionHeader(
              title: 'Lyrics & Motion',
              subtitle: 'Synchronized lyrics and animation preferences',
            ),
            SettingsTile(
              title: 'Auto-Fetch Lyrics',
              subtitle: 'Automatically load synchronized lyrics from LRCLIB',
              icon: Icons.lyrics_outlined,
              trailing: Switch.adaptive(
                value: settings.autoFetchLyrics,
                activeTrackColor: primary,
                onChanged: notifier.setAutoFetchLyrics,
              ),
            ),
            SettingsTile(
              title: 'Auto-Scroll Active Lyric',
              subtitle: 'Keep the current lyric centered during playback',
              icon: Icons.vertical_align_center_rounded,
              trailing: Switch.adaptive(
                value: settings.autoScrollLyrics,
                activeTrackColor: primary,
                onChanged: notifier.setAutoScrollLyrics,
              ),
            ),
            SettingsTile(
              title: 'Reduce Motion',
              subtitle: 'Minimize decorative transitions across screens',
              icon: Icons.motion_photos_off_outlined,
              trailing: Switch.adaptive(
                value: settings.reducedMotion,
                activeTrackColor: primary,
                onChanged: notifier.setReducedMotion,
              ),
            ),
            const SizedBox(height: AppSpacing.xl),
          ],
        ),
      ),
    );
  }
}

class _CrossfadeDialog extends ConsumerStatefulWidget {
  const _CrossfadeDialog({required this.initialSeconds});

  final double initialSeconds;

  @override
  ConsumerState<_CrossfadeDialog> createState() => _CrossfadeDialogState();
}

class _CrossfadeDialogState extends ConsumerState<_CrossfadeDialog> {
  late double _currentVal;

  @override
  void initState() {
    super.initState();
    _currentVal = widget.initialSeconds;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      backgroundColor: context.sonoraTheme.surfaceElevated,
      shape: const RoundedRectangleBorder(borderRadius: AppSpacing.roundedLg),
      title: const Text('Crossfade Duration'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            '${_currentVal.toStringAsFixed(1)} seconds',
            style: TextStyle(
              fontSize: 22,
              fontWeight: FontWeight.w700,
              color: Theme.of(context).colorScheme.primary,
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          Slider(
            value: _currentVal,
            min: 0.0,
            max: 8.0,
            divisions: 16,
            label: '${_currentVal.toStringAsFixed(1)}s',
            onChanged: (val) {
              setState(() => _currentVal = val);
              ref.read(settingsProvider.notifier).setCrossfade(val);
            },
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Done'),
        ),
      ],
    );
  }
}
