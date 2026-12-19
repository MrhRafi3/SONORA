import 'package:material_ui/material_ui.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../app/theme/app_theme.dart';
import '../../../../core/services/local_image_service.dart';
import '../../../../shared/widgets/local_image_helper.dart';

class PlaylistEditorResult {
  const PlaylistEditorResult({
    required this.name,
    required this.description,
    required this.isPublic,
    this.coverImagePath,
    this.clearCoverImage = false,
  });

  final String name;
  final String description;
  final bool isPublic;
  final String? coverImagePath;
  final bool clearCoverImage;
}

/// Lifecycle-safe dialog for creating or editing a playlist.
///
/// Owns its [TextEditingController]s inside [State] and disposes them only in
/// [State.dispose] after the dialog route has completely finished popping.
class PlaylistEditorDialog extends StatefulWidget {
  const PlaylistEditorDialog({
    super.key,
    required this.title,
    required this.confirmLabel,
    this.initialName = '',
    this.initialDescription = '',
    this.initialIsPublic = false,
    this.initialCoverImagePath,
  });

  final String title;
  final String confirmLabel;
  final String initialName;
  final String initialDescription;
  final bool initialIsPublic;
  final String? initialCoverImagePath;

  @override
  State<PlaylistEditorDialog> createState() => _PlaylistEditorDialogState();
}

class _PlaylistEditorDialogState extends State<PlaylistEditorDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _descCtrl;
  late bool _isPublic;
  String? _coverPath;
  bool _clearCover = false;
  bool _isPicking = false;

  @override
  void initState() {
    super.initState();
    _nameCtrl = TextEditingController(text: widget.initialName);
    _descCtrl = TextEditingController(text: widget.initialDescription);
    _isPublic = widget.initialIsPublic;
    _coverPath = widget.initialCoverImagePath;
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickCover() async {
    if (_isPicking) return;
    setState(() => _isPicking = true);
    final picked = await const LocalImageService().pickAndPersistImage(
      folder: 'playlist_covers',
    );
    if (!mounted) return;
    setState(() {
      _isPicking = false;
      if (picked != null) {
        _coverPath = picked;
        _clearCover = false;
      }
    });
  }

  void _removeCover() {
    setState(() {
      _coverPath = null;
      _clearCover = true;
    });
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    Navigator.of(context).pop(
      PlaylistEditorResult(
        name: _nameCtrl.text.trim(),
        description: _descCtrl.text.trim(),
        isPublic: _isPublic,
        coverImagePath: _coverPath,
        clearCoverImage: _clearCover,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final sonora = context.sonoraTheme;

    return AlertDialog(
      backgroundColor:
          theme.dialogTheme.backgroundColor ?? sonora.surfaceElevated,
      shape: const RoundedRectangleBorder(borderRadius: AppSpacing.roundedLg),
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 68,
                    height: 68,
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.14),
                      borderRadius: AppSpacing.roundedMd,
                      border: Border.all(
                        color: theme.colorScheme.outline.withValues(alpha: 0.3),
                      ),
                    ),
                    child: _coverPath != null && _coverPath!.isNotEmpty
                        ? ClipRRect(
                            borderRadius: AppSpacing.roundedMd,
                            child:
                                buildLocalFileImage(
                                  _coverPath!,
                                  fit: BoxFit.cover,
                                  errorBuilder: (_, _, _) => Icon(
                                    Icons.queue_music_rounded,
                                    color: theme.colorScheme.primary,
                                  ),
                                ) ??
                                Icon(
                                  Icons.queue_music_rounded,
                                  color: theme.colorScheme.primary,
                                ),
                          )
                        : Icon(
                            Icons.queue_music_rounded,
                            size: 30,
                            color: theme.colorScheme.primary,
                          ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        OutlinedButton.icon(
                          onPressed: _isPicking ? null : _pickCover,
                          icon: const Icon(Icons.image_outlined, size: 16),
                          label: Text(
                            _coverPath == null ? 'Add Cover' : 'Change Cover',
                          ),
                        ),
                        if (_coverPath != null)
                          TextButton(
                            onPressed: _removeCover,
                            child: const Text('Remove Cover'),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Playlist name',
                  border: OutlineInputBorder(),
                ),
                validator: (val) {
                  if (val == null || val.trim().isEmpty) {
                    return 'Enter a playlist name';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _descCtrl,
                decoration: const InputDecoration(
                  labelText: 'Description (optional)',
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Public playlist'),
                value: _isPublic,
                onChanged: (v) => setState(() => _isPublic = v),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(onPressed: _submit, child: Text(widget.confirmLabel)),
      ],
    );
  }
}
