import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/utils/platform_env.dart';
import 'package:go_router/go_router.dart';
import '../../../app/theme/app_spacing.dart';
import '../../../app/theme/app_theme.dart';
import '../../../core/services/local_image_service.dart';
import '../../../shared/widgets/sonora_profile_avatar.dart';
import '../../collection/presentation/collection_providers.dart';
import 'widgets/avatar_crop_dialog.dart';

/// Dedicated stateful screen for editing the local listener profile.
///
/// Owns and disposes all [TextEditingController]s and [FocusNode]s cleanly
/// in [State.dispose], preventing `_dependents.isEmpty` assertions on pop.
class EditProfileScreen extends ConsumerStatefulWidget {
  const EditProfileScreen({super.key});

  @override
  ConsumerState<EditProfileScreen> createState() => _EditProfileScreenState();
}

class _EditProfileScreenState extends ConsumerState<EditProfileScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _displayNameCtrl;
  late final TextEditingController _usernameCtrl;
  late final TextEditingController _bioCtrl;

  String? _avatarPath;
  late int _avatarColorValue;
  late int _bannerColorValue;
  late double _avatarZoom;
  late double _avatarOffsetX;
  late double _avatarOffsetY;
  bool _isPickingImage = false;

  static const List<int> _avatarColors = [
    0xFFE8C5C9,
    0xFFA85464,
    0xFFE59866,
    0xFF52B788,
    0xFF5DADE2,
    0xFFE5C07B,
    0xFFB39DDB,
  ];

  static const List<int> _bannerColors = [
    0xFF3E3034,
    0xFF28333D,
    0xFF2C382F,
    0xFF3A2F42,
    0xFF42342A,
    0xFF232024,
  ];

  @override
  void initState() {
    super.initState();
    final profile = ref.read(onlineCollectionProvider).profile;
    _displayNameCtrl = TextEditingController(text: profile.displayName);
    _usernameCtrl = TextEditingController(text: profile.username);
    _bioCtrl = TextEditingController(text: profile.bio);
    _avatarPath = profile.avatarPath;
    _avatarColorValue = profile.avatarColorValue;
    _bannerColorValue = profile.bannerColorValue;
    _avatarZoom = profile.avatarZoom;
    _avatarOffsetX = profile.avatarOffsetX;
    _avatarOffsetY = profile.avatarOffsetY;
  }

  @override
  void dispose() {
    _displayNameCtrl.dispose();
    _usernameCtrl.dispose();
    _bioCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickAvatar() async {
    if (_isPickingImage) return;
    setState(() => _isPickingImage = true);
    final picked = await const LocalImageService().pickAndPersistImage(
      folder: 'avatars',
    );
    if (!mounted) return;
    setState(() => _isPickingImage = false);
    if (picked == null) return;

    if (!isFlutterTest) {
      final cropped = await showDialog<AvatarCropResult>(
        context: context,
        builder: (_) => AvatarCropDialog(imagePath: picked),
      );
      if (!mounted) return;
      if (cropped != null) {
        setState(() {
          _avatarPath = picked;
          _avatarZoom = cropped.zoom;
          _avatarOffsetX = cropped.offsetX;
          _avatarOffsetY = cropped.offsetY;
        });
        return;
      }
    }

    setState(() {
      _avatarPath = picked;
      _avatarZoom = 1.0;
      _avatarOffsetX = 0.0;
      _avatarOffsetY = 0.0;
    });
  }

  Future<void> _openCropDialog() async {
    final path = _avatarPath;
    if (path == null || path.isEmpty) return;
    final cropped = await showDialog<AvatarCropResult>(
      context: context,
      builder: (_) => AvatarCropDialog(
        imagePath: path,
        initialZoom: _avatarZoom,
        initialOffsetX: _avatarOffsetX,
        initialOffsetY: _avatarOffsetY,
      ),
    );
    if (!mounted || cropped == null) return;
    setState(() {
      _avatarZoom = cropped.zoom;
      _avatarOffsetX = cropped.offsetX;
      _avatarOffsetY = cropped.offsetY;
    });
  }

  Future<void> _confirmRemoveAvatar() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove Profile Picture'),
        content: const Text(
          'Your custom profile picture will be removed and replaced with your monogram avatar.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      setState(() {
        _avatarPath = null;
        _avatarZoom = 1.0;
        _avatarOffsetX = 0.0;
        _avatarOffsetY = 0.0;
      });
    }
  }

  Future<void> _confirmRestoreDefaults() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Restore Default Profile'),
        content: const Text(
          'Reset display name, username, bio, avatar, and colors back to defaults?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Restore'),
          ),
        ],
      ),
    );
    if (confirmed == true && mounted) {
      final oldPath = ref.read(onlineCollectionProvider).profile.avatarPath;
      if (oldPath != null) {
        await const LocalImageService().deletePersistedImage(oldPath);
      }
      if (!mounted) return;
      ref.read(onlineCollectionProvider.notifier).resetProfileToDefault();
      context.pop();
    }
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final previousPath = ref.read(onlineCollectionProvider).profile.avatarPath;
    if (previousPath != null && previousPath != _avatarPath) {
      await const LocalImageService().deletePersistedImage(previousPath);
    }
    if (!mounted) return;

    ref
        .read(onlineCollectionProvider.notifier)
        .updateProfile(
          displayName: _displayNameCtrl.text.trim(),
          username: _usernameCtrl.text.trim().replaceAll('@', ''),
          bio: _bioCtrl.text.trim(),
          avatarPath: _avatarPath,
          clearAvatarPath: _avatarPath == null,
          avatarColorValue: _avatarColorValue,
          avatarZoom: _avatarZoom,
          avatarOffsetX: _avatarOffsetX,
          avatarOffsetY: _avatarOffsetY,
          bannerColorValue: _bannerColorValue,
        );
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sonora = context.sonoraTheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Edit Profile'),
        leading: IconButton(
          tooltip: 'Cancel',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => context.pop(),
        ),
        actions: [
          TextButton(
            onPressed: _save,
            child: const Text(
              'Save',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Form(
          key: _formKey,
          child: ListView(
            padding: const EdgeInsets.all(AppSpacing.md),
            children: [
              // Live Banner + Circular Avatar Preview
              Container(
                padding: const EdgeInsets.all(20),
                decoration: BoxDecoration(
                  borderRadius: AppSpacing.roundedXl,
                  gradient: LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [Color(_bannerColorValue), sonora.surfaceElevated],
                  ),
                  border: Border.all(
                    color: theme.colorScheme.outline.withValues(alpha: 0.25),
                  ),
                ),
                child: Column(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: theme.colorScheme.primary.withValues(
                            alpha: 0.72,
                          ),
                          width: 1.8,
                        ),
                      ),
                      child: SonoraProfileAvatar(
                        size: 94,
                        displayName: _displayNameCtrl.text,
                        avatarColorValue: _avatarColorValue,
                        avatarPath: _avatarPath,
                        zoom: _avatarZoom,
                        offsetX: _avatarOffsetX,
                        offsetY: _avatarOffsetY,
                      ),
                    ),
                    const SizedBox(height: 14),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.center,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _isPickingImage ? null : _pickAvatar,
                          icon: _isPickingImage
                              ? const SizedBox(
                                  width: 16,
                                  height: 16,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                  ),
                                )
                              : const Icon(
                                  Icons.photo_library_outlined,
                                  size: 18,
                                ),
                          label: Text(
                            _avatarPath == null ? 'Add Photo' : 'Change Photo',
                          ),
                        ),
                        if (_avatarPath != null) ...[
                          OutlinedButton.icon(
                            onPressed: _openCropDialog,
                            icon: const Icon(Icons.crop_rounded, size: 18),
                            label: const Text('Adjust Crop'),
                          ),
                          OutlinedButton.icon(
                            onPressed: _confirmRemoveAvatar,
                            icon: const Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                            ),
                            label: const Text('Remove Photo'),
                          ),
                        ],
                      ],
                    ),
                    if (_avatarPath != null) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          const Icon(Icons.zoom_in_rounded, size: 18),
                          Expanded(
                            child: Slider(
                              value: _avatarZoom,
                              min: 1.0,
                              max: 2.5,
                              onChanged: (v) => setState(() => _avatarZoom = v),
                            ),
                          ),
                          Text('${_avatarZoom.toStringAsFixed(1)}x'),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: AppSpacing.lg),

              TextFormField(
                controller: _displayNameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Display name',
                  border: OutlineInputBorder(),
                ),
                maxLength: 32,
                onChanged: (_) => setState(() {}),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Display name cannot be empty';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),

              TextFormField(
                controller: _usernameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Username',
                  prefixText: '@',
                  border: OutlineInputBorder(),
                ),
                maxLength: 24,
                validator: (val) {
                  final cleaned = (val ?? '').trim();
                  if (cleaned.isEmpty) return 'Username cannot be empty';
                  if (!RegExp(r'^[a-zA-Z0-9_.-]+$').hasMatch(cleaned)) {
                    return 'Use letters, numbers, underscores, or dots only';
                  }
                  return null;
                },
              ),
              const SizedBox(height: AppSpacing.md),

              TextFormField(
                controller: _bioCtrl,
                maxLines: 3,
                maxLength: 140,
                decoration: InputDecoration(
                  labelText: 'Bio (optional)',
                  border: const OutlineInputBorder(),
                  suffixIcon: _bioCtrl.text.isNotEmpty
                      ? IconButton(
                          tooltip: 'Clear bio',
                          icon: const Icon(Icons.clear_rounded),
                          onPressed: () => setState(() => _bioCtrl.clear()),
                        )
                      : null,
                ),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: AppSpacing.lg),

              Text(
                'Avatar Accent',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: _avatarColors.map((c) {
                  final selected = _avatarColorValue == c;
                  return GestureDetector(
                    onTap: () => setState(() => _avatarColorValue = c),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected
                              ? theme.colorScheme.onSurface
                              : Colors.transparent,
                          width: 2.5,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: AppSpacing.lg),

              Text(
                'Banner Tint',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: _bannerColors.map((c) {
                  final selected = _bannerColorValue == c;
                  return GestureDetector(
                    onTap: () => setState(() => _bannerColorValue = c),
                    child: Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected
                              ? theme.colorScheme.primary
                              : theme.colorScheme.outline.withValues(
                                  alpha: 0.4,
                                ),
                          width: selected ? 2.5 : 1,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: AppSpacing.xl),

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _confirmRestoreDefaults,
                      child: const Text('Restore Defaults'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton(
                      onPressed: _save,
                      child: const Text('Save Changes'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.xl),
            ],
          ),
        ),
      ),
    );
  }
}
