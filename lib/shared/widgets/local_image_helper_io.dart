import 'dart:io';
import 'package:material_ui/material_ui.dart';

/// Builds an [Image.file] widget for a local filesystem [path] on IO platforms.
Widget? buildLocalFileImage(
  String path, {
  BoxFit fit = BoxFit.cover,
  double? width,
  double? height,
  int? cacheWidth,
  int? cacheHeight,
  Widget Function(BuildContext, Object, StackTrace?)? errorBuilder,
}) {
  return Image.file(
    File(path),
    fit: fit,
    width: width,
    height: height,
    cacheWidth: cacheWidth,
    cacheHeight: cacheHeight,
    errorBuilder: errorBuilder,
  );
}

/// Creates a [FileImage] provider for a local filesystem [path] on IO platforms.
ImageProvider? createLocalFileImageProvider(String path) {
  return FileImage(File(path));
}
