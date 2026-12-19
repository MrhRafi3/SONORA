import 'dart:ui';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../core/constants/app_constants.dart';
import '../../../core/services/external_link_service.dart';
import '../../../shared/widgets/format_badge.dart';
import '../../../shared/widgets/sonora_glass.dart';
import '../domain/update_models.dart';
import 'update_notifier.dart';

/// Shows SONORA's glossy Dynamic Dark Gray in-app update dialog.
Future<void> showSonoraUpdateDialog(BuildContext context) {
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Update Available',
    barrierColor: Colors.black.withValues(alpha: 0.45),
    transitionDuration: const Duration(milliseconds: 220),
    pageBuilder: (dialogContext, _, _) {
      return BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
        child: const Center(
          child: Padding(
            padding: EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            child: SonoraUpdateDialog(),
          ),
        ),
      );
    },
  );
}

class SonoraUpdateDialog extends ConsumerWidget {
  const SonoraUpdateDialog({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(updateProvider);
    final notifier = ref.read(updateProvider.notifier);
    final supportsApkInstall = ref
        .watch(updatePlatformBridgeProvider)
        .supportsInAppApkInstall;
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;
    final release = state.availableRelease;

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 420),
      child: Material(
        type: MaterialType.transparency,
        child: SonoraGlassContainer(
          key: const Key('sonora_update_dialog'),
          borderRadius: AppSpacing.roundedXl,
          blurSigma: 20,
          tintColor: theme.colorScheme.surface.withValues(alpha: 0.84),
          borderColor: Colors.white.withValues(alpha: 0.14),
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: primary.withValues(alpha: 0.16),
                        border: Border.all(
                          color: primary.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Icon(
                        Icons.system_update_rounded,
                        color: primary,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Update Available',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'v${state.installedVersion} → '
                            '${release != null ? "v${release.version}" : "Latest"}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (release != null)
                      FormatBadge(
                        label: release.selectedAbiLabel,
                        isGold: true,
                      ),
                  ],
                ),
                if (supportsApkInstall && release?.selectedApk != null) ...[
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    'Package: ${release!.selectedApk!.name} '
                    '(${_formatSize(release.selectedApk!.sizeBytes)})',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.68,
                      ),
                    ),
                  ),
                ],
                if (release != null && release.releaseNotes.isNotEmpty) ...[
                  const SizedBox(height: AppSpacing.md),
                  Container(
                    width: double.infinity,
                    constraints: const BoxConstraints(maxHeight: 160),
                    padding: const EdgeInsets.all(AppSpacing.sm + 4),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.24),
                      borderRadius: AppSpacing.roundedMd,
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.08),
                      ),
                    ),
                    child: SingleChildScrollView(
                      child: Text(
                        release.releaseNotes,
                        style: theme.textTheme.bodySmall?.copyWith(
                          height: 1.45,
                          color: theme.colorScheme.onSurface.withValues(
                            alpha: 0.86,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
                if (state.stage == UpdateStage.downloading ||
                    state.stage == UpdateStage.verifying) ...[
                  const SizedBox(height: AppSpacing.md),
                  ClipRRect(
                    borderRadius: AppSpacing.roundedFull,
                    child: LinearProgressIndicator(
                      value: state.stage == UpdateStage.verifying
                          ? null
                          : state.downloadProgress,
                      minHeight: 6,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _progressLabel(state),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.78,
                      ),
                    ),
                  ),
                ],
                if (state.stage == UpdateStage.awaitingPermission ||
                    state.stage == UpdateStage.installing) ...[
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    state.statusMessage ?? '',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                if (state.stage == UpdateStage.error &&
                    state.errorMessage != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  Text(
                    state.errorMessage!,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.lg),
                _buildActions(
                  context,
                  state,
                  notifier,
                  primary,
                  supportsApkInstall: supportsApkInstall,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildActions(
    BuildContext context,
    UpdateState state,
    UpdateNotifier notifier,
    Color primary, {
    required bool supportsApkInstall,
  }) {
    if (!supportsApkInstall) {
      final releaseUrl =
          state.availableRelease?.htmlUrl ??
          '${AppConstants.githubRepoUrl}/releases';
      return Wrap(
        alignment: WrapAlignment.end,
        spacing: 8,
        runSpacing: 8,
        children: [
          TextButton(
            onPressed: () {
              notifier.dismissUpdate();
              Navigator.of(context).pop();
            },
            child: const Text('Later'),
          ),
          FilledButton.icon(
            onPressed: () async {
              await ExternalLinkService.openUrl(context, releaseUrl);
              if (context.mounted) {
                Navigator.of(context).pop();
              }
            },
            style: FilledButton.styleFrom(backgroundColor: primary),
            icon: const Icon(Icons.open_in_new_rounded, size: 18),
            label: const Text('Download on GitHub'),
          ),
        ],
      );
    }
    if (state.stage == UpdateStage.downloading ||
        state.stage == UpdateStage.verifying) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            onPressed: notifier.cancelDownload,
            child: const Text('Cancel'),
          ),
        ],
      );
    }

    if (state.stage == UpdateStage.awaitingPermission) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Later'),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            onPressed: notifier.openInstallPermissionSettings,
            child: const Text('Open Settings'),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: notifier.retryInstallAfterPermission,
            style: FilledButton.styleFrom(backgroundColor: primary),
            child: const Text('Install Now'),
          ),
        ],
      );
    }

    if (state.stage == UpdateStage.installing) {
      return Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Close'),
          ),
          const SizedBox(width: 8),
          FilledButton(
            onPressed: notifier.retryInstallAfterPermission,
            style: FilledButton.styleFrom(backgroundColor: primary),
            child: const Text('Reopen Installer'),
          ),
        ],
      );
    }

    return Row(
      mainAxisAlignment: MainAxisAlignment.end,
      children: [
        TextButton(
          onPressed: () {
            notifier.dismissUpdate();
            Navigator.of(context).pop();
          },
          child: const Text('Later'),
        ),
        const SizedBox(width: 8),
        FilledButton.icon(
          onPressed: notifier.startDownloadAndInstall,
          style: FilledButton.styleFrom(backgroundColor: primary),
          icon: const Icon(Icons.download_rounded, size: 18),
          label: Text(
            state.stage == UpdateStage.error ? 'Retry' : 'Update Now',
          ),
        ),
      ],
    );
  }

  static String _progressLabel(UpdateState state) {
    if (state.stage == UpdateStage.verifying) {
      return 'Verifying SHA-256 checksum...';
    }
    final progress = state.downloadProgress;
    final pct = progress != null ? '${(progress * 100).round()}%' : '';
    if (state.downloadTotalBytes > 0) {
      return 'Downloading $pct (${_formatSize(state.downloadReceivedBytes)} / '
          '${_formatSize(state.downloadTotalBytes)})';
    }
    return 'Downloading ${_formatSize(state.downloadReceivedBytes)}...';
  }

  static String _formatSize(int bytes) {
    if (bytes <= 0) return 'Unknown size';
    final mb = bytes / (1024 * 1024);
    if (mb >= 1) return '${mb.toStringAsFixed(1)} MB';
    final kb = bytes / 1024;
    return '${kb.toStringAsFixed(0)} KB';
  }
}
