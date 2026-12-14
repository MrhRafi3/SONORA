import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../app/theme/app_spacing.dart';
import '../app/theme/app_theme.dart';
import '../features/player/presentation/player_state.dart';
import '../features/settings/presentation/settings_providers.dart';
import '../shared/widgets/mini_player.dart';
import '../shared/widgets/sonora_glass.dart';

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

  @override
  void initState() {
    super.initState();
    _lifecycleListener = AppLifecycleListener(
      onPause: () => ref.read(playerProvider.notifier).saveCurrentSession(),
      onInactive: () => ref.read(playerProvider.notifier).saveCurrentSession(),
      onDetach: () => ref.read(playerProvider.notifier).saveCurrentSession(),
      onHide: () => ref.read(playerProvider.notifier).saveCurrentSession(),
    );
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
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.lg),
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
      final bottomInset = MediaQuery.paddingOf(context).bottom;

      shellLayout = Scaffold(
        extendBody: true,
        backgroundColor: Colors.transparent,
        body: Stack(
          children: [
            // Edge-to-edge body so content flows visibly behind & beneath the floating capsule
            Positioned.fill(child: navShell),
            Positioned(
              left: 0,
              right: 0,
              bottom: bottomInset + 14,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const MiniPlayer(),
                  if (hasActiveTrack) const SizedBox(height: 10),
                  _FloatingGlassNavBar(
                    selectedIndex: navShell.currentIndex,
                    onSelected: _onDestinationSelected,
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return PopScope(
      key: const Key('app_shell_pop_scope'),
      canPop: canPop,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBackNavigation();
      },
      child: shellLayout,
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

  static const _items = [
    (
      label: 'Home',
      icon: Icons.home_outlined,
      selectedIcon: Icons.home_rounded,
    ),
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final primary = theme.colorScheme.primary;
    final disableAnimations =
        MediaQuery.maybeOf(context)?.disableAnimations ?? false;

    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24),
        child: SonoraGlassContainer(
          borderRadius: BorderRadius.circular(36),
          blurSigma: 24,
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: List.generate(_items.length, (index) {
              final item = _items[index];
              final isSelected = index == selectedIndex;

              return Material(
                color: Colors.transparent,
                child: InkWell(
                  onTap: () => onSelected(index),
                  borderRadius: BorderRadius.circular(28),
                  splashColor: primary.withValues(alpha: 0.16),
                  highlightColor: primary.withValues(alpha: 0.08),
                  child: AnimatedContainer(
                    duration: disableAnimations
                        ? Duration.zero
                        : const Duration(milliseconds: 260),
                    curve: Curves.easeOutCubic,
                    padding: EdgeInsets.symmetric(
                      horizontal: isSelected ? 18 : 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: isSelected
                          ? primary.withValues(alpha: isDark ? 0.20 : 0.14)
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(28),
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
                            size: 21,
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
    );
  }
}
