import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../constants/app_constants.dart';
import '../utils/platform_env.dart';

/// Launches external HTTPS URLs and `mailto:` feedback intents across mobile,
/// desktop, and Web, falling back gracefully when no handler is available.
class ExternalLinkService {
  const ExternalLinkService._();

  static const String feedbackRecipient = 'mrhrafi99@gmail.com';

  /// Builds a percent-encoded `mailto:` [Uri] for SONORA user feedback.
  ///
  /// Encodes spaces as `%20` via [Uri.encodeComponent] rather than `+` so
  /// Android email clients render the subject and body cleanly.
  static Uri buildFeedbackMailtoUri({
    required String feedback,
    String? category,
  }) {
    final trimmedFeedback = feedback.trim();
    final categoryLabel = category?.trim();
    final hasCategory = categoryLabel != null && categoryLabel.isNotEmpty;
    final subject = hasCategory
        ? 'SONORA Feedback [$categoryLabel] (v${AppConstants.appVersion})'
        : 'SONORA Feedback (v${AppConstants.appVersion})';

    final platformLabel = defaultTargetPlatform.name;
    final body = StringBuffer()
      ..writeln(
        'App: ${AppConstants.appName} v${AppConstants.appVersion} (Build ${AppConstants.appBuildNumber})',
      )
      ..writeln('Platform: $platformLabel')
      ..writeln()
      ..write(trimmedFeedback);

    final query =
        'subject=${Uri.encodeComponent(subject)}'
        '&body=${Uri.encodeComponent(body.toString())}';

    return Uri(scheme: 'mailto', path: feedbackRecipient, query: query);
  }

  /// Opens the device's default email app pre-filled with user feedback.
  ///
  /// Returns `true` only if the OS confirmed launching an email client.
  /// Never claims the feedback was sent.
  static Future<bool> openFeedbackEmail(
    BuildContext context, {
    required String feedback,
    String? category,
  }) async {
    final uri = buildFeedbackMailtoUri(feedback: feedback, category: category);
    if (isFlutterTest) return false;

    try {
      return await launchUrl(uri, mode: LaunchMode.externalApplication);
    } catch (_) {
      return false;
    }
  }

  static Future<bool> openUrl(BuildContext context, String rawUrl) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      return false;
    }

    if (!isFlutterTest) {
      try {
        final opened = await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
        if (opened) return true;
      } catch (_) {
        // Fall through to clipboard fallback.
      }
    }

    await Clipboard.setData(ClipboardData(text: uri.toString()));
    if (context.mounted) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Copied URL: ${uri.toString()}')));
    }
    return false;
  }
}
