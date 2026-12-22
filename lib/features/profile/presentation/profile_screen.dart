import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_theme.dart';
import '../../../shared/widgets/sonora_glass.dart';
import '../../../shared/widgets/sonora_profile_avatar.dart';
import '../../collection/presentation/collection_providers.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final sonora = context.sonoraTheme;
    final profile = ref.watch(
      onlineCollectionProvider.select((s) => s.profile),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.lg),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: SonoraGlassContainer.card(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.xl,
                ),
                borderRadius: AppSpacing.roundedXl,
                tintColor: Color.alphaBlend(
                  Color(profile.bannerColorValue).withValues(
                    alpha: theme.brightness == Brightness.dark ? 0.38 : 0.16,
                  ),
                  sonora.surfaceElevated.withValues(alpha: 0.78),
                ),
                borderColor: Colors.white.withValues(alpha: 0.14),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: theme.colorScheme.primary.withValues(
                            alpha: 0.72,
                          ),
                          width: 2,
                        ),
                      ),
                      child: SonoraProfileAvatar(
                        size: 96,
                        displayName: profile.displayName,
                        avatarColorValue: profile.avatarColorValue,
                        avatarPath: profile.avatarPath,
                        zoom: profile.avatarZoom,
                        offsetX: profile.avatarOffsetX,
                        offsetY: profile.avatarOffsetY,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      profile.displayName,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: AppSpacing.lg),
                    OutlinedButton.icon(
                      onPressed: () => context.push('/profile/edit'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 12,
                        ),
                        side: BorderSide(
                          color: theme.colorScheme.primary.withValues(
                            alpha: 0.5,
                          ),
                        ),
                        shape: const RoundedRectangleBorder(
                          borderRadius: AppSpacing.roundedFull,
                        ),
                      ),
                      icon: Icon(
                        Icons.edit_outlined,
                        size: 18,
                        color: theme.colorScheme.primary,
                      ),
                      label: Text(
                        'Edit Profile',
                        style: TextStyle(
                          color: theme.colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
