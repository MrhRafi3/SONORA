import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../app/theme/app_spacing.dart';
import '../app/theme/app_theme.dart';
import '../core/services/connectivity_service.dart';
import '../core/utils/platform_env.dart';
import '../features/library/presentation/library_providers.dart';
import '../features/player/presentation/player_state.dart';
import '../features/settings/presentation/settings_providers.dart';
import '../features/update/presentation/update_dialog.dart';
import '../features/update/presentation/update_notifier.dart';
import '../shared/widgets/animated_play_pause_button.dart';
import '../shared/widgets/mini_player.dart';
import '../shared/widgets/sonora_artwork.dart';
import '../shared/widgets/sonora_glass.dart';
import 'shell_overlay_controller.dart';

/// Responsive root application shell with LastWave-inspired floating glass
/// navigation, floating mini-player, and reliable back-navigation history.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.navigationShell});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  final List<int> _branchHistory = [0];
  late final AppLifecycleListener _lifecycleListener;
  bool _updateDialogOpen = false;

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onResume: () {
        if (!mounted) return;
        ref.read(connectivityProvider.notifier).refresh();
        if (!isFlutterTest &&
            ref.read(updatePlatformBridgeProvider).supportsUpdateCheck) {
          ref.read(updateProvider.notifier).checkForUpdates(manual: false);
        }
      },
      onPause: () => ref.read(playerProvider.notifier).saveCurrentSession(),
      onInactive: () => ref.read(playerProvider.notifier).saveCurrentSession(),
      onDetach: () => ref.read(playerProvider.notifier).saveCurrentSession(),
      onHide: () => ref.read(playerProvider.notifier).saveCurrentSession(),
    );
    if (!isFlutterTest &&
        ref.read(updatePlatformBridgeProvider).supportsUpdateCheck) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(updateProvider.notifier).checkForUpdates(manual: false);
        }
      });
    }
  }

  @override
  void dispose() {
    _lifecycleListener.dispose();
    super.dispose();
  }

  void _onDestinationSelected(int index) {
    if (index != widget.navigationShell.currentIndex) {
      _branchHistory.remove(index);
      _branchHistory.add(index);
    }
    widget.navigationShell.goBranch(
      index,
      initialLocation: index == widget.navigationShell.currentIndex,
    );
  }

  bool _isTypingInTextField() {
    final focusWidget = FocusManager.instance.primaryFocus?.context?.widget;
    if (focusWidget is EditableText) return true;
    final focusObj = FocusManager.instance.primaryFocus;
    if (focusObj?.context == null) return false;
    return focusObj!.context!.findAncestorWidgetOfExactType<EditableText>() !=
        null;
  }

  KeyEventResult _handleDesktopShortcut(FocusNode node, KeyEvent event) {
    if (!isDesktop) return KeyEventResult.ignored;
    if (event is! KeyDownEvent) return KeyEventResult.ignored;

    final key = event.logicalKey;
    final isPrimaryModifier = isMacOS
        ? HardwareKeyboard.instance.isMetaPressed
        : HardwareKeyboard.instance.isControlPressed;

    if (key == LogicalKeyboardKey.space &&
        !HardwareKeyboard.instance.isMetaPressed &&
        !HardwareKeyboard.instance.isControlPressed &&
        !HardwareKeyboard.instance.isAltPressed) {
      if (_isTypingInTextField()) return KeyEventResult.ignored;
      ref.read(playerProvider.notifier).togglePlayPause();
      return KeyEventResult.handled;
    }

    if (isPrimaryModifier && key == LogicalKeyboardKey.arrowRight) {
      ref.read(playerProvider.notifier).nextTrack();
      return KeyEventResult.handled;
    }
    if (isPrimaryModifier && key == LogicalKeyboardKey.arrowLeft) {
      ref.read(playerProvider.notifier).previousTrack();
      return KeyEventResult.handled;
    }
    if (isPrimaryModifier && key == LogicalKeyboardKey.arrowUp) {
      ref.read(playerProvider.notifier).adjustVolume(0.05);
      return KeyEventResult.handled;
    }
    if (isPrimaryModifier && key == LogicalKeyboardKey.arrowDown) {
      ref.read(playerProvider.notifier).adjustVolume(-0.05);
      return KeyEventResult.handled;
    }
    if (isPrimaryModifier && key == LogicalKeyboardKey.keyF) {
      _onDestinationSelected(2);
      return KeyEventResult.handled;
    }
    if (isMacOS && isPrimaryModifier && key == LogicalKeyboardKey.comma) {
      _onDestinationSelected(3);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  void _handleBackNavigation() {
    if (_branchHistory.isNotEmpty &&
        _branchHistory.last == widget.navigationShell.currentIndex) {
      _branchHistory.removeLast();
    }
    final targetBranch = _branchHistory.isNotEmpty ? _branchHistory.last : 0;
    widget.navigationShell.goBranch(targetBranch);
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    final current = widget.navigationShell.currentIndex;
    if (_branchHistory.isEmpty || _branchHistory.last != current) {
      _branchHistory.remove(current);
      _branchHistory.add(current);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ref = this.ref;
    ref.listen<String?>(playerProvider.select((s) => s.playbackError), (
      _,
      nextError,
    ) {
      if (nextError == null || nextError.isEmpty) return;
      final messenger = ScaffoldMessenger.maybeOf(context);
      if (messenger != null) {
        messenger.hideCurrentSnackBar();
        final hasTrack = ref.read(playerProvider).track != null;
        messenger.showSnackBar(
          SnackBar(
            content: Text(nextError),
            behavior: SnackBarBehavior.floating,
            action: hasTrack
                ? SnackBarAction(
                    label: 'Retry',
                    onPressed: () {
                      ref.read(playerProvider.notifier).retryCurrentTrack();
                    },
                  )
                : null,
          ),
        );
      }
      Future.microtask(() {
        ref.read(playerProvider.notifier).clearPlaybackError();
      });
    });

    ref.listen<bool>(updateProvider.select((s) => s.shouldPromptDialog), (
      _,
      shouldPrompt,
    ) {
      if (!shouldPrompt || _updateDialogOpen || !mounted) return;
      _updateDialogOpen = true;
      WidgetsBinding.instance.addPostFrameCallback((_) async {
        if (!mounted) {
          _updateDialogOpen = false;
          return;
        }
        try {
          await showSonoraUpdateDialog(context);
        } finally {
          _updateDialogOpen = false;
        }
      });
    });

    final pauseOnDisconnect = ref.read(
      settingsProvider.select((s) => s.pauseOnDisconnect),
    );
    ref.read(audioHandlerProvider)?.setPauseOnBecomingNoisy(pauseOnDisconnect);
    ref.listen<bool>(settingsProvider.select((s) => s.pauseOnDisconnect), (
      _,
      enabled,
    ) {
      ref.read(audioHandlerProvider)?.setPauseOnBecomingNoisy(enabled);
    });

    final screenWidth = MediaQuery.sizeOf(context).width;
    final isWideScreen = screenWidth >= 720;
    final theme = Theme.of(context);
    final sonora = context.sonoraTheme;
    final navShell = widget.navigationShell;
    final hasActiveTrack = ref.watch(
      playerProvider.select((s) => s.track != null),
    );

    final canPop =
        navShell.currentIndex == 0 &&
        (_branchHistory.isEmpty ||
            (_branchHistory.length == 1 && _branchHistory.first == 0));

    final Widget shellLayout;

    if (isWideScreen) {
      shellLayout = Scaffold(
        body: SafeArea(
          child: Row(
            children: [
              NavigationRail(
                selectedIndex: navShell.currentIndex,
                onDestinationSelected: _onDestinationSelected,
                backgroundColor: sonora.surfaceElevated,
                labelType: NavigationRailLabelType.all,
                indicatorColor: theme.colorScheme.primary.withValues(
                  alpha: 0.16,
                ),
                leading: Padding(
                  padding: EdgeInsets.only(
                    top: isMacOS ? AppSpacing.xl : AppSpacing.lg,
                    bottom: AppSpacing.lg,
                  ),
                  child: Column(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: theme.colorScheme.primary.withValues(
                            alpha: 0.15,
                          ),
                          border: Border.all(
                            color: theme.colorScheme.primary.withValues(
                              alpha: 0.4,
                            ),
                          ),
                        ),
                        child: Icon(
                          Icons.graphic_eq_rounded,
                          color: theme.colorScheme.primary,
                          size: 22,
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Text(
                        'SONORA',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.2,
                          color: theme.colorScheme.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                destinations: const [
                  NavigationRailDestination(
                    icon: Icon(Icons.home_outlined),
                    selectedIcon: Icon(Icons.home_rounded),
                    label: Text('Home'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.library_music_outlined),
                    selectedIcon: Icon(Icons.library_music_rounded),
                    label: Text('Library'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.search_outlined),
                    selectedIcon: Icon(Icons.search_rounded),
                    label: Text('Search'),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.settings_outlined),
                    selectedIcon: Icon(Icons.settings_rounded),
                    label: Text('Settings'),
                  ),
                ],
              ),
              VerticalDivider(
                width: 1,
                thickness: 1,
                color: theme.colorScheme.outline.withValues(alpha: 0.15),
              ),
              Expanded(
                child: Stack(
                  children: [
                    Padding(
                      padding: EdgeInsets.only(bottom: hasActiveTrack ? 80 : 0),
                      child: navShell,
                    ),
                    const Positioned(
                      left: 0,
                      right: 0,
                      bottom: 12,
                      child: MiniPlayer(),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    } else {
      shellLayout = Scaffold(
        extendBody: true,
        resizeToAvoidBottomInset: false,
        backgroundColor: Colors.transparent,
        body: Stack(
          children: [
            // Edge-to-edge body so content flows visibly behind & beneath the floating capsule
            Positioned.fill(child: navShell),
            Positioned.fill(
              child: _SmartShellChrome(
                selectedIndex: navShell.currentIndex,
                hasActiveTrack: hasActiveTrack,
                onSelected: _onDestinationSelected,
              ),
            ),
          ],
        ),
      );
    }

    Widget wrappedShell = Focus(
      autofocus: false,
      onKeyEvent: _handleDesktopShortcut,
      child: shellLayout,
    );

    if (isMacOS && !isFlutterTest) {
      wrappedShell = PlatformMenuBar(
        menus: [
          PlatformMenu(
            label: 'SONORA',
            menus: [
              const PlatformMenuItemGroup(
                members: [
                  PlatformProvidedMenuItem(
                    type: PlatformProvidedMenuItemType.about,
                  ),
                ],
              ),
              PlatformMenuItemGroup(
                members: [
                  PlatformMenuItem(
                    label: 'Settings...',
                    shortcut: const SingleActivator(
                      LogicalKeyboardKey.comma,
                      meta: true,
                    ),
                    onSelected: () => _onDestinationSelected(3),
                  ),
                ],
              ),
              const PlatformMenuItemGroup(
                members: [
                  PlatformProvidedMenuItem(
                    type: PlatformProvidedMenuItemType.hide,
                  ),
                  PlatformProvidedMenuItem(
                    type: PlatformProvidedMenuItemType.quit,
                  ),
                ],
              ),
            ],
          ),
          PlatformMenu(
            label: 'File',
            menus: [
              PlatformMenuItem(
                label: 'Import Music Folder...',
                shortcut: const SingleActivator(
                  LogicalKeyboardKey.keyO,
                  meta: true,
                  shift: true,
                ),
                onSelected: () {
                  _onDestinationSelected(1);
                  ref
                      .read(scanStatusProvider.notifier)
                      .startDesktopFolderScan();
                },
              ),
              PlatformMenuItem(
                label: 'Import Audio Files...',
                shortcut: const SingleActivator(
                  LogicalKeyboardKey.keyO,
                  meta: true,
                ),
                onSelected: () {
                  _onDestinationSelected(1);
                  ref
                      .read(scanStatusProvider.notifier)
                      .startDesktopFileImport();
                },
              ),
            ],
          ),
          PlatformMenu(
            label: 'Playback',
            menus: [
              PlatformMenuItem(
                label: 'Play / Pause',
                onSelected: () =>
                    ref.read(playerProvider.notifier).togglePlayPause(),
              ),
              PlatformMenuItem(
                label: 'Next Track',
                shortcut: const SingleActivator(
                  LogicalKeyboardKey.arrowRight,
                  meta: true,
                ),
                onSelected: () => ref.read(playerProvider.notifier).nextTrack(),
              ),
              PlatformMenuItem(
                label: 'Previous Track',
                shortcut: const SingleActivator(
                  LogicalKeyboardKey.arrowLeft,
                  meta: true,
                ),
                onSelected: () =>
                    ref.read(playerProvider.notifier).previousTrack(),
              ),
              PlatformMenuItemGroup(
                members: [
                  PlatformMenuItem(
                    label: 'Volume Up',
                    shortcut: const SingleActivator(
                      LogicalKeyboardKey.arrowUp,
                      meta: true,
                    ),
                    onSelected: () =>
                        ref.read(playerProvider.notifier).adjustVolume(0.05),
                  ),
                  PlatformMenuItem(
                    label: 'Volume Down',
                    shortcut: const SingleActivator(
                      LogicalKeyboardKey.arrowDown,
                      meta: true,
                    ),
                    onSelected: () =>
                        ref.read(playerProvider.notifier).adjustVolume(-0.05),
                  ),
                  PlatformMenuItem(
                    label: 'Mute / Unmute',
                    onSelected: () =>
                        ref.read(playerProvider.notifier).toggleMute(),
                  ),
                ],
              ),
            ],
          ),
          PlatformMenu(
            label: 'View',
            menus: [
              PlatformMenuItem(
                label: 'Home',
                shortcut: const SingleActivator(
                  LogicalKeyboardKey.digit1,
                  meta: true,
                ),
                onSelected: () => _onDestinationSelected(0),
              ),
              PlatformMenuItem(
                label: 'Library',
                shortcut: const SingleActivator(
                  LogicalKeyboardKey.digit2,
                  meta: true,
                ),
                onSelected: () => _onDestinationSelected(1),
              ),
              PlatformMenuItem(
                label: 'Search',
                shortcut: const SingleActivator(
                  LogicalKeyboardKey.digit3,
                  meta: true,
                ),
                onSelected: () => _onDestinationSelected(2),
              ),
              PlatformMenuItem(
                label: 'Settings',
                shortcut: const SingleActivator(
                  LogicalKeyboardKey.digit4,
                  meta: true,
                ),
                onSelected: () => _onDestinationSelected(3),
              ),
            ],
          ),
        ],
        child: wrappedShell,
      );
    }

    return PopScope(
      key: const Key('app_shell_pop_scope'),
      canPop: canPop,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBackNavigation();
      },
      child: wrappedShell,
    );
  }
}

const List<({String label, IconData icon, IconData selectedIcon})>
_kNavDestinations = [
  (label: 'Home', icon: Icons.home_outlined, selectedIcon: Icons.home_rounded),
  (
    label: 'Library',
    icon: Icons.library_music_outlined,
    selectedIcon: Icons.library_music_rounded,
  ),
  (
    label: 'Search',
    icon: Icons.search_outlined,
    selectedIcon: Icons.search_rounded,
  ),
  (
    label: 'Settings',
    icon: Icons.settings_outlined,
    selectedIcon: Icons.settings_rounded,
  ),
];

/// Coordinates the smooth animated morph between the full-width bottom
/// [MiniPlayer] + [_FloatingGlassNavBar] and the right-side vertical capsule
/// when relevant music overlays are open.
class _SmartShellChrome extends ConsumerStatefulWidget {
  const _SmartShellChrome({
    required this.selectedIndex,
    required this.hasActiveTrack,
    required this.onSelected,
  });

  final int selectedIndex;
  final bool hasActiveTrack;
  final ValueChanged<int> onSelected;

  @override
  ConsumerState<_SmartShellChrome> createState() => _SmartShellChromeState();
}

class _SmartShellChromeState extends ConsumerState<_SmartShellChrome>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late final Animation<double> _curved;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    );
    _curved = CurvedAnimation(
      parent: _controller,
      curve: Curves.easeInOutCubicEmphasized,
      reverseCurve: Curves.easeInOutCubic,
    );
    if (ref.read(shellOverlayProvider).isCapsuleActive) {
      _controller.value = 1.0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _syncAnimation(bool isCapsuleActive, bool disableAnimations) {
    final target = isCapsuleActive ? 1.0 : 0.0;
    if (disableAnimations) {
      _controller.value = target;
    } else if (isCapsuleActive) {
      _controller.forward();
    } else {
      _controller.reverse();
    }
  }

  @override
  Widget build(BuildContext context) {
    final isCapsuleActive = ref.watch(
      shellOverlayProvider.select((s) => s.isCapsuleActive),
    );
    final isMiniPlayerDismissed = ref.watch(miniPlayerDismissedProvider);
    final reducedMotion = ref.watch(
      settingsProvider.select((s) => s.reducedMotion),
    );
    final disableAnimations =
        reducedMotion ||
        (MediaQuery.maybeOf(context)?.disableAnimations ?? false);

    ref.listen<bool>(shellOverlayProvider.select((s) => s.isCapsuleActive), (
      _,
      next,
    ) {
      _syncAnimation(next, disableAnimations);
    });

    final padding = MediaQuery.paddingOf(context);

    return AnimatedBuilder(
      animation: _curved,
      builder: (context, _) {
        final t = _curved.value;
        final showBottom = t < 0.99;
        final showCapsule = t > 0.01;

        return Stack(
          children: [
            if (showBottom)
              Positioned(
                left: 0,
                right: 0,
                bottom: padding.bottom + 14,
                child: IgnorePointer(
                  ignoring: isCapsuleActive,
                  child: Transform.translate(
                    offset: Offset(t * 72, -t * 18),
                    child: Transform.scale(
                      scale: 1.0 - (t * 0.08),
                      alignment: Alignment.bottomRight,
                      child: Opacity(
                        opacity: (1.0 - t * 1.4).clamp(0.0, 1.0),
                        child: Column(
                          key: const Key('smart_nav_bottom_bar'),
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const MiniPlayer(),
                            if (widget.hasActiveTrack && !isMiniPlayerDismissed)
                              const SizedBox(height: 10),
                            _FloatingGlassNavBar(
                              selectedIndex: widget.selectedIndex,
                              onSelected: widget.onSelected,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (showCapsule)
              Positioned(
                top: padding.top + 12,
                bottom: padding.bottom + 12,
                right: padding.right + 10,
                child: Align(
                  alignment: Alignment.centerRight,
                  child: IgnorePointer(
                    ignoring: !isCapsuleActive,
                    child: Transform.translate(
                      offset: Offset((1.0 - t) * 44, (1.0 - t) * 48),
                      child: Transform.scale(
                        scale: 0.86 + (t * 0.14),
                        alignment: Alignment.centerRight,
                        child: Opacity(
                          opacity: ((t - 0.15) / 0.85).clamp(0.0, 1.0),
                          child: _VerticalFloatingCapsule(
                            key: const Key('smart_nav_capsule'),
                            selectedIndex: widget.selectedIndex,
                            onSelected: (index) {
                              // Dismiss any branch-local overlays so the user lands
                              // cleanly on the newly selected tab.
                              final nav = Navigator.maybeOf(context);
                              if (nav != null && nav.canPop()) {
                                nav.popUntil((route) => route.isFirst);
                              }
                              widget.onSelected(index);
                            },
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _VerticalFloatingCapsule extends ConsumerWidget {
  const _VerticalFloatingCapsule({
    super.key,
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final track = ref.watch(playerProvider.select((s) => s.track));
    final isPlaying = ref.watch(playerProvider.select((s) => s.isPlaying));

    return RepaintBoundary(
      child: SizedBox(
        width: 62,
        child: SonoraGlassContainer(
          borderRadius: BorderRadius.circular(32),
          blurSigma: 12,
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (track != null) ...[
                Tooltip(
                  message: 'Now Playing: ${track.title}',
                  child: Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () {
                        FocusManager.instance.primaryFocus?.unfocus();
                        context.push('/player');
                      },
                      customBorder: const CircleBorder(),
                      child: SonoraArtwork(
                        size: 42,
                        borderRadius: BorderRadius.circular(21),
                        primaryColor: track.artworkColor,
                        accentColor: track.accentColor,
                        artworkPath: track.artworkPath,
                        artworkUrl: track.artworkUrl,
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 8),
                AnimatedPlayPauseButton(
                  size: 38,
                  iconSize: 20,
                  isPlaying: isPlaying,
                  backgroundColor: primary,
                  iconColor: theme.colorScheme.onPrimary,
                  onPressed: () =>
                      ref.read(playerProvider.notifier).togglePlayPause(),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Container(
                    width: 26,
                    height: 1,
                    color: theme.colorScheme.outline.withValues(alpha: 0.25),
                  ),
                ),
              ],
              for (
                int index = 0;
                index < _kNavDestinations.length;
                index++
              ) ...[
                if (index > 0) const SizedBox(height: 4),
                Builder(
                  builder: (context) {
                    final item = _kNavDestinations[index];
                    final isSelected = index == selectedIndex;
                    return Tooltip(
                      message: item.label,
                      child: Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () => onSelected(index),
                          borderRadius: BorderRadius.circular(22),
                          child: Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? primary.withValues(
                                      alpha: isDark ? 0.22 : 0.15,
                                    )
                                  : Colors.transparent,
                              borderRadius: BorderRadius.circular(22),
                            ),
                            child: Icon(
                              isSelected ? item.selectedIcon : item.icon,
                              size: 21,
                              color: isSelected
                                  ? primary
                                  : theme.colorScheme.onSurface.withValues(
                                      alpha: 0.68,
                                    ),
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _FloatingGlassNavBar extends StatelessWidget {
  const _FloatingGlassNavBar({
    required this.selectedIndex,
    required this.onSelected,
  });

  final int selectedIndex;
  final ValueChanged<int> onSelected;

  static const _items = _kNavDestinations;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final disableAnimations =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    return RepaintBoundary(
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 18),
          child: SonoraGlassContainer(
            borderRadius: BorderRadius.circular(42),
            blurSigma: 12,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: List.generate(_items.length, (index) {
                final item = _items[index];
                final isSelected = index == selectedIndex;

                return Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => onSelected(index),
                    borderRadius: BorderRadius.circular(32),
                    splashColor: primary.withValues(alpha: 0.16),
                    highlightColor: primary.withValues(alpha: 0.08),
                    child: AnimatedContainer(
                      duration: disableAnimations
                          ? Duration.zero
                          : const Duration(milliseconds: 260),
                      curve: Curves.easeOutCubic,
                      padding: EdgeInsets.symmetric(
                        horizontal: isSelected ? 20 : 16,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: isSelected
                            ? primary.withValues(alpha: isDark ? 0.20 : 0.14)
                            : Colors.transparent,
                        borderRadius: BorderRadius.circular(32),
                        boxShadow: isSelected
                            ? [
                                BoxShadow(
                                  color: primary.withValues(alpha: 0.22),
                                  blurRadius: 14,
                                  spreadRadius: -4,
                                ),
                              ]
                            : null,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnimatedScale(
                            scale: isSelected ? 1.06 : 1.0,
                            duration: disableAnimations
                                ? Duration.zero
                                : const Duration(milliseconds: 220),
                            curve: Curves.easeOutBack,
                            child: Icon(
                              isSelected ? item.selectedIcon : item.icon,
                              size: 23,
                              color: isSelected
                                  ? primary
                                  : theme.colorScheme.onSurface.withValues(
                                      alpha: 0.64,
                                    ),
                            ),
                          ),
                          AnimatedSize(
                            duration: disableAnimations
                                ? Duration.zero
                                : const Duration(milliseconds: 220),
                            curve: Curves.easeOutCubic,
                            child: isSelected
                                ? Padding(
                                    padding: const EdgeInsets.only(left: 7),
                                    child: Text(
                                      item.label,
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            color: primary,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  )
                                : const SizedBox.shrink(),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              }),
            ),
          ),
        ),
      ),
    );
  }
}
