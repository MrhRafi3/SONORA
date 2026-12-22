import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../app/theme/app_colors.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_theme.dart';
import '../../../shared/widgets/format_badge.dart';
import '../../../shared/widgets/sonora_glass.dart';
import '../../player/presentation/player_state.dart';
import '../domain/equalizer_preset.dart';
import 'equalizer_providers.dart';
import 'widgets/frequency_response_graph.dart';
import 'widgets/spectrum_visualizer.dart';

/// Full-featured audiophile equalizer and native DSP control screen.
///
/// Provides 5-band and 10-band ISO standard graphic EQ modes, real-time
/// frequency curve visualization, spectrum analyzer, preamp staging,
/// sub-bass enhancement, and custom preset saving.
class EqualizerScreen extends ConsumerStatefulWidget {
  const EqualizerScreen({super.key});

  @override
  ConsumerState<EqualizerScreen> createState() => _EqualizerScreenState();
}

class _EqualizerScreenState extends ConsumerState<EqualizerScreen> {
  final TextEditingController _customPresetController = TextEditingController();

  @override
  void dispose() {
    _customPresetController.dispose();
    super.dispose();
  }

  void _showSavePresetDialog(BuildContext context, WidgetRef ref) {
    _customPresetController.clear();
    showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: const Text('Save Custom Preset'),
          content: TextField(
            controller: _customPresetController,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Preset Name',
              hintText: 'e.g., My Audiophile Warmth',
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                final name = _customPresetController.text.trim();
                if (name.isNotEmpty) {
                  ref.read(equalizerProvider.notifier).saveCustomPreset(name);
                  Navigator.pop(context);
                }
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sonora = context.sonoraTheme;
    final eqState = ref.watch(equalizerProvider);
    final eqNotifier = ref.read(equalizerProvider.notifier);
    final isPlaying = ref.watch(playerProvider.select((s) => s.isPlaying));
    final isSupported = eqState.isHardwareEqSupported;
    final isActive = isSupported && eqState.isEnabled;

    final allPresets = [
      ...EqualizerPreset.builtInPresets.map((p) => p.name),
      ...eqState.customPresets.map((p) => p.name),
    ];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Equalizer & DSP'),
        actions: [
          IconButton(
            icon: const Icon(Icons.restart_alt_rounded),
            tooltip: 'Reset to Flat (0 dB)',
            onPressed: isActive ? () => eqNotifier.resetAllToFlat() : null,
          ),
          Switch.adaptive(
            key: const Key('equalizer_master_switch'),
            value: isActive,
            activeTrackColor: AppColors.darkAccent,
            onChanged: isSupported ? (val) => eqNotifier.toggleEnabled() : null,
          ),
          const SizedBox(width: AppSpacing.md),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          physics: const BouncingScrollPhysics(),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Engine Status Card
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.md,
                  vertical: AppSpacing.xs,
                ),
                child: SonoraGlassContainer.card(
                  padding: AppSpacing.insetsMd,
                  borderRadius: AppSpacing.roundedXl,
                  tintColor: sonora.surfaceElevated.withValues(alpha: 0.78),
                  borderColor:
                      (isActive
                              ? AppColors.darkAccent
                              : theme.colorScheme.outline)
                          .withValues(alpha: isActive ? 0.35 : 0.16),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(AppSpacing.sm),
                        decoration: BoxDecoration(
                          color: (isActive ? AppColors.darkAccent : Colors.grey)
                              .withValues(alpha: 0.15),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          Icons.tune_rounded,
                          color: isActive ? AppColors.darkAccent : Colors.grey,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.md),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Wrap(
                              crossAxisAlignment: WrapCrossAlignment.center,
                              spacing: AppSpacing.xs,
                              runSpacing: 4,
                              children: [
                                Text(
                                  isSupported
                                      ? 'Android AudioFX Equalizer'
                                      : 'Equalizer',
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                FormatBadge(
                                  label: isSupported
                                      ? 'Android AudioFX'
                                      : 'Android Only',
                                  isGold: isSupported,
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            Text(
                              !isSupported
                                  ? 'Live audio EQ and preamp are currently supported on Android only. Controls are disabled on this platform.'
                                  : eqState.isEnabled
                                  ? 'Active Preset: ${eqState.activePreset} • Android AudioFX Pipeline'
                                  : 'Hardware Bypass Active (Pure Bit-Perfect)',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: theme.colorScheme.onSurface.withValues(
                                  alpha: 0.6,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const SizedBox(height: AppSpacing.sm),

              IgnorePointer(
                ignoring: !isSupported,
                child: ExcludeSemantics(
                  excluding: !isSupported,
                  child: Opacity(
                    opacity: isSupported ? 1.0 : 0.45,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Frequency Response Curve Visualization
                        FrequencyResponseGraph(state: eqState, height: 140.0),

                        const SizedBox(height: AppSpacing.md),

                        // Band Mode Toggle (5-Band vs 10-Band ISO)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                          ),
                          child: Wrap(
                            alignment: WrapAlignment.spaceBetween,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            spacing: AppSpacing.md,
                            runSpacing: AppSpacing.xs,
                            children: [
                              Text(
                                'BAND ARCHITECTURE',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  letterSpacing: 1.2,
                                  color: theme.colorScheme.onSurface.withValues(
                                    alpha: 0.6,
                                  ),
                                ),
                              ),
                              SegmentedButton<int>(
                                segments: const [
                                  ButtonSegment(
                                    value: 5,
                                    label: Text('5 Bands'),
                                  ),
                                  ButtonSegment(
                                    value: 10,
                                    label: Text('10 Bands ISO'),
                                  ),
                                ],
                                selected: {eqState.bandCount},
                                onSelectionChanged: eqState.isEnabled
                                    ? (selected) => eqNotifier.setBandCount(
                                        selected.first,
                                      )
                                    : null,
                                style: ButtonStyle(
                                  visualDensity: VisualDensity.compact,
                                  tapTargetSize:
                                      MaterialTapTargetSize.shrinkWrap,
                                ),
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(height: AppSpacing.sm),

                        // Presets Horizontal Row
                        SizedBox(
                          height: 40,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.md,
                            ),
                            itemCount: allPresets.length + 1,
                            separatorBuilder: (context, index) =>
                                const SizedBox(width: AppSpacing.xs),
                            itemBuilder: (context, index) {
                              if (index == allPresets.length) {
                                return ActionChip(
                                  avatar: const Icon(
                                    Icons.add_rounded,
                                    size: 16,
                                  ),
                                  label: const Text('Save Preset'),
                                  onPressed: eqState.isEnabled
                                      ? () =>
                                            _showSavePresetDialog(context, ref)
                                      : null,
                                );
                              }

                              final presetName = allPresets[index];
                              final isSelected =
                                  eqState.activePreset == presetName &&
                                  eqState.isEnabled;

                              return FilterChip(
                                selected: isSelected,
                                label: Text(presetName),
                                selectedColor: AppColors.darkAccent.withValues(
                                  alpha: 0.2,
                                ),
                                checkmarkColor: AppColors.darkAccent,
                                labelStyle: TextStyle(
                                  color: isSelected
                                      ? AppColors.darkAccent
                                      : theme.colorScheme.onSurface,
                                  fontWeight: isSelected
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                  fontSize: 12,
                                ),
                                onSelected: eqState.isEnabled
                                    ? (_) => eqNotifier.applyPreset(presetName)
                                    : null,
                              );
                            },
                          ),
                        ),

                        const SizedBox(height: AppSpacing.md),

                        // Equalizer Slider Deck
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                          ),
                          child: SonoraGlassContainer.card(
                            padding: const EdgeInsets.symmetric(
                              horizontal: AppSpacing.xs,
                              vertical: AppSpacing.md,
                            ),
                            borderRadius: AppSpacing.roundedXl,
                            tintColor: sonora.surfaceElevated.withValues(
                              alpha: 0.74,
                            ),
                            child: SizedBox(
                              height: 224,
                              child: Opacity(
                                opacity: eqState.isEnabled ? 1.0 : 0.35,
                                child: LayoutBuilder(
                                  builder: (context, constraints) {
                                    final bandCount = eqState.bands.length;
                                    const minColumnWidth = 36.0;
                                    final totalNeededWidth =
                                        bandCount * minColumnWidth;
                                    final shouldScroll =
                                        constraints.maxWidth < totalNeededWidth;

                                    final sliderContent = Row(
                                      mainAxisAlignment: shouldScroll
                                          ? MainAxisAlignment.start
                                          : MainAxisAlignment.spaceEvenly,
                                      children: eqState.bands.map((band) {
                                        if (shouldScroll) {
                                          return SizedBox(
                                            width: (constraints.maxWidth / 6)
                                                .clamp(38.0, 52.0),
                                            child: _EqualizerSliderColumn(
                                              band: band,
                                              isEnabled: eqState.isEnabled,
                                              onGainChanged: (val) => eqNotifier
                                                  .setBandGain(band.index, val),
                                            ),
                                          );
                                        } else {
                                          return Expanded(
                                            child: _EqualizerSliderColumn(
                                              band: band,
                                              isEnabled: eqState.isEnabled,
                                              onGainChanged: (val) => eqNotifier
                                                  .setBandGain(band.index, val),
                                            ),
                                          );
                                        }
                                      }).toList(),
                                    );

                                    if (shouldScroll) {
                                      return SingleChildScrollView(
                                        scrollDirection: Axis.horizontal,
                                        physics: const BouncingScrollPhysics(),
                                        child: ConstrainedBox(
                                          constraints: BoxConstraints(
                                            minWidth: constraints.maxWidth,
                                          ),
                                          child: sliderContent,
                                        ),
                                      );
                                    }
                                    return sliderContent;
                                  },
                                ),
                              ),
                            ),
                          ),
                        ),

                        const SizedBox(height: AppSpacing.md),

                        // Preamp, Bass Enhancement & Limiter Card
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                          ),
                          child: SonoraGlassContainer.card(
                            padding: AppSpacing.insetsMd,
                            borderRadius: AppSpacing.roundedXl,
                            tintColor: sonora.surfaceElevated.withValues(
                              alpha: 0.78,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Wrap(
                                  alignment: WrapAlignment.spaceBetween,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: AppSpacing.md,
                                  runSpacing: AppSpacing.xs,
                                  children: [
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.tune_rounded,
                                          size: 18,
                                          color: AppColors.darkAccent,
                                        ),
                                        const SizedBox(width: AppSpacing.xs),
                                        ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            maxWidth: 220,
                                          ),
                                          child: Text(
                                            'Acoustic Processing & Dynamics',
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.titleSmall
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w700,
                                                ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Soft Limiter',
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: theme
                                                    .colorScheme
                                                    .onSurface
                                                    .withValues(alpha: 0.7),
                                              ),
                                        ),
                                        const SizedBox(width: 4),
                                        Switch.adaptive(
                                          value: eqState.isLimiterActive,
                                          activeTrackColor:
                                              AppColors.darkAccent,
                                          onChanged: eqState.isEnabled
                                              ? (_) =>
                                                    eqNotifier.toggleLimiter()
                                              : null,
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                                const SizedBox(height: AppSpacing.sm),

                                // Master Preamp Slider
                                Row(
                                  children: [
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        minWidth: 80,
                                        maxWidth: 105,
                                      ),
                                      child: Text(
                                        'Preamp Gain',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                    Expanded(
                                      child: SliderTheme(
                                        data: theme.sliderTheme.copyWith(
                                          trackHeight: 3.0,
                                          thumbShape:
                                              const RoundSliderThumbShape(
                                                enabledThumbRadius: 6,
                                              ),
                                        ),
                                        child: Slider(
                                          value: eqState.preampGain,
                                          min: -12.0,
                                          max: 12.0,
                                          divisions: 48,
                                          onChanged: eqState.isEnabled
                                              ? (val) => eqNotifier
                                                    .setPreampGain(val)
                                              : null,
                                        ),
                                      ),
                                    ),
                                    SizedBox(
                                      width: 50,
                                      child: Text(
                                        '${eqState.preampGain >= 0 ? '+' : ''}${eqState.preampGain.toStringAsFixed(1)}dB',
                                        textAlign: TextAlign.end,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              color: eqState.preampGain != 0.0
                                                  ? AppColors.darkAccent
                                                  : null,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),

                                // Sub-bass Enhancement Slider
                                Row(
                                  children: [
                                    ConstrainedBox(
                                      constraints: const BoxConstraints(
                                        minWidth: 80,
                                        maxWidth: 105,
                                      ),
                                      child: Text(
                                        'Bass Enhancement',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                    Expanded(
                                      child: SliderTheme(
                                        data: theme.sliderTheme.copyWith(
                                          trackHeight: 3.0,
                                          thumbShape:
                                              const RoundSliderThumbShape(
                                                enabledThumbRadius: 6,
                                              ),
                                        ),
                                        child: Slider(
                                          value: eqState.bassEnhancement,
                                          min: 0.0,
                                          max: 10.0,
                                          divisions: 20,
                                          onChanged: eqState.isEnabled
                                              ? (val) => eqNotifier
                                                    .setBassEnhancement(val)
                                              : null,
                                        ),
                                      ),
                                    ),
                                    SizedBox(
                                      width: 50,
                                      child: Text(
                                        '+${eqState.bassEnhancement.toStringAsFixed(1)}dB',
                                        textAlign: TextAlign.end,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                              color:
                                                  eqState.bassEnhancement > 0.0
                                                  ? AppColors.darkAccent
                                                  : null,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),

                        const SizedBox(height: AppSpacing.md),

                        // Real-Time Spectrum Visualizer Bar
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.md,
                          ),
                          child: SonoraGlassContainer.card(
                            padding: AppSpacing.insetsMd,
                            borderRadius: AppSpacing.roundedXl,
                            tintColor: sonora.surfaceElevated.withValues(
                              alpha: 0.78,
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Flexible(
                                      child: Text(
                                        'LIVE FREQUENCY SPECTRUM (32 BANDS)',
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w800,
                                              letterSpacing: 1.1,
                                              color: theme.colorScheme.onSurface
                                                  .withValues(alpha: 0.6),
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.xs),
                                    Text(
                                      isPlaying ? 'MONITORING' : 'IDLE',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: isPlaying
                                                ? AppColors.darkAccent
                                                : Colors.grey,
                                          ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: AppSpacing.sm),
                                SpectrumVisualizerWidget(
                                  isPlaying: isPlaying,
                                  barCount: 32,
                                  height: 52.0,
                                  accentColor: AppColors.darkAccent,
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              const SizedBox(height: AppSpacing.xl),
            ],
          ),
        ),
      ),
    );
  }
}

class _EqualizerSliderColumn extends StatelessWidget {
  const _EqualizerSliderColumn({
    required this.band,
    required this.isEnabled,
    required this.onGainChanged,
  });

  final EqualizerBand band;
  final bool isEnabled;
  final ValueChanged<double> onGainChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final gain = band.gain;

    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        GestureDetector(
          onDoubleTap: isEnabled ? () => onGainChanged(0.0) : null,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
            decoration: BoxDecoration(
              color: gain.abs() > 0.05
                  ? AppColors.darkAccent.withValues(alpha: 0.15)
                  : Colors.transparent,
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              '${gain >= 0 ? '+' : ''}${gain.toStringAsFixed(1)}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: gain.abs() > 0.05
                    ? AppColors.darkAccent
                    : theme.colorScheme.onSurface.withValues(alpha: 0.5),
                fontWeight: FontWeight.w700,
                fontSize: 10,
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Expanded(
          child: RotatedBox(
            quarterTurns: 3,
            child: SliderTheme(
              data: theme.sliderTheme.copyWith(
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6),
                trackHeight: 3.0,
              ),
              child: Slider(
                value: gain,
                min: -12.0,
                max: 12.0,
                divisions: 48,
                onChanged: isEnabled ? onGainChanged : null,
              ),
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.xs),
        Text(
          band.label,
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w600,
            fontSize: 10,
          ),
        ),
      ],
    );
  }
}
