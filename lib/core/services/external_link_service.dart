import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import '../utils/platform_env.dart';

/// Launches external HTTPS URLs across mobile, desktop, and Web,
/// falling back to copying the URL to clipboard on failure or in tests.
class ExternalLinkService {
  const ExternalLinkService._();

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
