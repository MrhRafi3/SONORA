import 'dart:io';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

/// Launches external HTTPS URLs natively on Android/iOS without extra packages,
/// falling back to copying the URL to clipboard on unsupported/test surfaces.
class ExternalLinkService {
  const ExternalLinkService._();

  static const MethodChannel _channel = MethodChannel(
    'com.mrhrafi3.sonora/mediastore',
  );

  static Future<bool> openUrl(BuildContext context, String rawUrl) async {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      return false;
    }

    if (!Platform.environment.containsKey('FLUTTER_TEST')) {
      try {
        final opened = await _channel.invokeMethod<bool>('openExternalUrl', {
          'url': uri.toString(),
        });
        if (opened == true) return true;
      } catch (_) {
        // Fall through to clipboard fallback.
      }
    }

    await Clipboard.setData(ClipboardData(text: uri.toString()));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Copied repository URL: ${uri.toString()}')),
      );
    }
    return false;
  }
}
