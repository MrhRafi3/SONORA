import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import '../../../../app/theme/app_spacing.dart';
import '../../../../core/constants/app_constants.dart';
import '../../../../core/services/external_link_service.dart';
import '../../../../shared/widgets/sonora_glass.dart';

/// Clean, backend-free Feedback screen that hands off user feedback to the
/// device's default email app via a `mailto:` intent.
class FeedbackScreen extends StatefulWidget {
  const FeedbackScreen({super.key});

  @override
  State<FeedbackScreen> createState() => _FeedbackScreenState();
}

class _FeedbackScreenState extends State<FeedbackScreen> {
  final TextEditingController _feedbackController = TextEditingController();
  String _selectedCategory = 'General';
  String? _validationError;
  bool _isLaunching = false;

  static const List<String> _categories = [
    'General',
    'Bug Report',
    'Feature Request',
    'Audio & EQ',
  ];

  @override
  void dispose() {
    _feedbackController.dispose();
    super.dispose();
  }

  Future<void> _sendFeedback() async {
    final text = _feedbackController.text.trim();
    if (text.isEmpty) {
      setState(() {
        _validationError = 'Please write your feedback before opening email.';
      });
      return;
    }

    setState(() {
      _validationError = null;
      _isLaunching = true;
    });

    final opened = await ExternalLinkService.openFeedbackEmail(
      context,
      feedback: text,
      category: _selectedCategory,
    );

    if (!mounted) return;
    setState(() => _isLaunching = false);

    if (opened) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            behavior: SnackBarBehavior.floating,
            content: Text(
              'Opened your email app. Send the email there to submit your feedback.',
            ),
          ),
        );
      return;
    }

    await _showNoEmailAppDialog(text);
  }

  Future<void> _showNoEmailAppDialog(String feedback) async {
    final uri = ExternalLinkService.buildFeedbackMailtoUri(
      feedback: feedback,
      category: _selectedCategory,
    );
    final subject = uri.queryParameters['subject'] ?? 'SONORA Feedback';

    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('No Email App Found'),
        content: const Text(
          'No default email app is available on this device. You can copy the recipient address and your message to send it manually.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
          FilledButton.icon(
            onPressed: () async {
              final payload =
                  'To: ${ExternalLinkService.feedbackRecipient}\n'
                  'Subject: $subject\n\n$feedback';
              await Clipboard.setData(ClipboardData(text: payload));
              if (!ctx.mounted) return;
              Navigator.of(ctx).pop();
              if (!mounted) return;
              ScaffoldMessenger.of(context)
                ..hideCurrentSnackBar()
                ..showSnackBar(
                  const SnackBar(
                    behavior: SnackBarBehavior.floating,
                    content: Text(
                      'Copied recipient and feedback message to clipboard.',
                    ),
                  ),
                );
            },
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Copy Email & Message'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final primary = theme.colorScheme.primary;

    return Scaffold(
      appBar: AppBar(title: const Text('Feedback')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(AppSpacing.md),
          children: [
            SonoraGlassContainer.card(
              borderRadius: AppSpacing.roundedXl,
              padding: AppSpacing.insetsMd,
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: primary.withValues(alpha: 0.14),
                      border: Border.all(
                        color: primary.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Icon(Icons.mail_outline_rounded, color: primary),
                  ),
                  const SizedBox(width: AppSpacing.md),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Send Feedback via Email',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'To: ${ExternalLinkService.feedbackRecipient} • ${AppConstants.appName} v${AppConstants.appVersion}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: theme.colorScheme.onSurface.withValues(
                              alpha: 0.68,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            SonoraGlassContainer.card(
              borderRadius: AppSpacing.roundedXl,
              padding: AppSpacing.insetsMd,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Topic',
                    style: theme.textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.7),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: _categories.map((cat) {
                      final selected = _selectedCategory == cat;
                      return ChoiceChip(
                        label: Text(cat),
                        selected: selected,
                        showCheckmark: false,
                        selectedColor: primary.withValues(alpha: 0.2),
                        labelStyle: TextStyle(
                          fontSize: 12,
                          fontWeight: selected
                              ? FontWeight.w700
                              : FontWeight.w500,
                          color: selected
                              ? primary
                              : theme.colorScheme.onSurface,
                        ),
                        onSelected: (_) =>
                            setState(() => _selectedCategory = cat),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    key: const Key('feedback_message_input'),
                    controller: _feedbackController,
                    maxLines: 6,
                    minLines: 4,
                    maxLength: 1000,
                    textInputAction: TextInputAction.newline,
                    onChanged: (_) {
                      if (_validationError != null) {
                        setState(() => _validationError = null);
                      }
                    },
                    decoration: InputDecoration(
                      labelText: 'Your feedback',
                      hintText:
                          'Share bug details, audio notes, or suggestions...',
                      alignLabelWithHint: true,
                      errorText: _validationError,
                      border: const OutlineInputBorder(
                        borderRadius: AppSpacing.roundedMd,
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    'Pressing Send opens your default email app with your message pre-filled. Your feedback is sent only when you submit it there.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      key: const Key('feedback_send_button'),
                      onPressed: _isLaunching ? null : _sendFeedback,
                      icon: _isLaunching
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.send_rounded, size: 18),
                      label: const Text('Send'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
