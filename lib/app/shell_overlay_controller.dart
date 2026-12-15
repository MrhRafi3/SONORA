import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Immutable reference-counted state tracking active music-related overlays
/// (dialogs, bottom sheets, song details, playlist editors) inside [AppShell].
@immutable
class ShellOverlayState {
  const ShellOverlayState({this.activeTokens = const {}});

  final Set<Object> activeTokens;

  bool get isCapsuleActive => activeTokens.isNotEmpty;

  int get activeCount => activeTokens.length;

  ShellOverlayState copyWith({Set<Object>? activeTokens}) {
    return ShellOverlayState(activeTokens: activeTokens ?? this.activeTokens);
  }
}

/// Manages reference-counted overlay tokens so stacked or chained overlays
/// keep the mini-player + navigation bar in vertical capsule mode until all
/// relevant overlays have closed.
class ShellOverlayNotifier extends Notifier<ShellOverlayState> {
  @override
  ShellOverlayState build() => const ShellOverlayState();

  /// Acquires an overlay token and activates capsule mode.
  Object acquire() {
    final token = Object();
    state = ShellOverlayState(activeTokens: {...state.activeTokens, token});
    return token;
  }

  /// Releases [token] and restores normal chrome once all tokens are released.
  void release(Object token) {
    if (!state.activeTokens.contains(token)) return;
    final next = Set<Object>.from(state.activeTokens)..remove(token);
    state = ShellOverlayState(activeTokens: Set.unmodifiable(next));
  }

  /// Clears all active overlay tokens (useful for testing or forced reset).
  void reset() {
    if (state.activeTokens.isEmpty) return;
    state = const ShellOverlayState();
  }
}

final shellOverlayProvider =
    NotifierProvider<ShellOverlayNotifier, ShellOverlayState>(
      ShellOverlayNotifier.new,
    );
