import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';

import '../data/local_vault.dart';
import '../theme/app_theme.dart';
import 'attachment_kind.dart';
import 'pdf_widgets.dart';

/// Renders a locally-stored attachment at [path] as an image. Documents can
/// now hold non-image files too (PDFs, etc. picked via "Choose file") — when
/// the file can't be decoded as an image, this falls back to a generic
/// document icon instead of a broken-image placeholder.
///
/// Encrypted photos are decoded at about the size they are shown, unless
/// [fullResolution] is set (the photo viewer, which zooms in).
Widget buildAttachmentThumbnail(
  BuildContext context,
  String path, {
  BoxFit? fit,
  double iconSize = 22,
  bool fullResolution = false,
}) {
  Widget errorBuilder(BuildContext context, Object error, StackTrace? stackTrace) {
    return Container(
      color: AppTheme.surfaceMuted(context),
      alignment: Alignment.center,
      child: _FileTypeBadge(extension: attachmentExtension(path), iconSize: iconSize),
    );
  }

  if (kIsWeb) return Image.network(path, fit: fit, errorBuilder: errorBuilder);
  if (path.endsWith('.enc')) {
    // Only images and PDFs are decrypted for a preview; other file types show
    // a badge with their extension.
    if (isPdfAttachment(path) && !fullResolution) {
      return PdfFirstPage(path: path, fallback: errorBuilder(context, const FormatException('Not readable'), null));
    }
    if (!_mayBeImage(path)) return errorBuilder(context, const FormatException('Not an image'), null);
    return _EncryptedImage(
      path: path,
      fit: fit,
      errorBuilder: errorBuilder,
      fullResolution: fullResolution,
    );
  }
  if (!isImageAttachment(path)) return errorBuilder(context, const FormatException('Not an image'), null);
  return Image.file(File(path), fit: fit, errorBuilder: errorBuilder);
}

const _imageExtensions = {'jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp', 'heic', 'heif'};

/// `…/1712_passport.jpg.enc` → true. A name without an extension is tried,
/// as before encryption, since it may still be an image.
bool _mayBeImage(String encPath) {
  final name = encPath.substring(0, encPath.length - '.enc'.length).split('/').last;
  final dot = name.lastIndexOf('.');
  if (dot <= 0) return true;
  return _imageExtensions.contains(name.substring(dot + 1).toLowerCase());
}

/// The pixel width to decode a photo at so it stays sharp in a box with
/// [constraints], or null to decode at full size when the box has no finite
/// size. It uses the box's longest side times two: decoding keeps the photo's
/// shape, so a portrait or landscape photo up to 2:1 still covers a
/// `BoxFit.cover` tile without being stretched up. A full-size camera photo
/// decoded into a 72-pixel tile would otherwise use tens of MB of memory.
@visibleForTesting
int? thumbnailCacheWidth(BoxConstraints constraints, double devicePixelRatio) {
  final sides = [constraints.maxWidth, constraints.maxHeight].where((side) => side.isFinite);
  if (sides.isEmpty) return null;
  final longest = sides.reduce((a, b) => a > b ? a : b);
  if (longest <= 0) return null;
  return (longest * devicePixelRatio * 2).ceil();
}

/// Drops the cached decrypted bytes for [path]; called when the file is
/// deleted.
void evictAttachmentThumbnail(String path) {
  _EncryptedImage.evict(path);
  PdfFirstPage.evict(path);
}

/// File icon with the extension underneath, for files without a preview.
class _FileTypeBadge extends StatelessWidget {
  const _FileTypeBadge({required this.extension, required this.iconSize});

  final String extension;
  final double iconSize;

  @override
  Widget build(BuildContext context) {
    final muted = AppTheme.textMuted(context, opacity: 0.5);
    return Column(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(LucideIcons.fileText, size: iconSize, color: muted),
        if (extension.isNotEmpty && iconSize >= 22)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text(
              extension.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.clip,
              style: TextStyle(fontSize: 10, fontWeight: FontWeight.w700, color: muted),
            ),
          ),
      ],
    );
  }
}

/// Shows an encrypted (`.enc`) attachment. A decrypt failure (for example a
/// lost key) and non-image files both show [errorBuilder]'s file icon.
class _EncryptedImage extends StatefulWidget {
  const _EncryptedImage({
    required this.path,
    required this.fit,
    required this.errorBuilder,
    required this.fullResolution,
  });

  final String path;
  final BoxFit? fit;
  final ImageErrorWidgetBuilder errorBuilder;
  final bool fullResolution;

  // A small most-recently-used cache of decrypted bytes: lists and the photo
  // viewer rebuild often, and would otherwise decrypt the same file each time.
  // A map literal is a LinkedHashMap, so the first key is the least recent.
  // Capped by total size too, since camera photos are several MB each.
  static final _cache = <String, Uint8List>{};
  static const _maxEntries = 24;
  static const _maxBytes = 32 * 1024 * 1024;
  static var _cachedBytes = 0;

  static void evict(String path) {
    final bytes = _cache.remove(path);
    if (bytes != null) _cachedBytes -= bytes.length;
  }

  static Uint8List? _cached(String path) {
    final bytes = _cache.remove(path);
    if (bytes != null) _cache[path] = bytes; // Move to the most recent end.
    return bytes;
  }

  static void _remember(String path, Uint8List bytes) {
    evict(path);
    if (bytes.length > _maxBytes) return;
    _cache[path] = bytes;
    _cachedBytes += bytes.length;
    while (_cache.length > _maxEntries || _cachedBytes > _maxBytes) {
      evict(_cache.keys.first);
    }
  }

  @override
  State<_EncryptedImage> createState() => _EncryptedImageState();
}

class _EncryptedImageState extends State<_EncryptedImage> {
  Uint8List? _bytes;
  Object? _error;
  StackTrace? _stackTrace;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(_EncryptedImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.path != widget.path) _load();
  }

  void _load() {
    final path = widget.path;
    _error = null;
    _stackTrace = null;
    _bytes = _EncryptedImage._cached(path);
    if (_bytes != null) return;
    LocalVault().readDecrypted(path).then(
      (bytes) {
        _EncryptedImage._remember(path, bytes);
        if (!mounted || widget.path != path) return;
        setState(() => _bytes = bytes);
      },
      onError: (Object error, StackTrace stackTrace) {
        if (!mounted || widget.path != path) return;
        setState(() {
          _error = error;
          _stackTrace = stackTrace;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final error = _error;
    if (error != null) return widget.errorBuilder(context, error, _stackTrace);
    final bytes = _bytes;
    if (bytes == null) return Container(color: AppTheme.surfaceMuted(context));
    if (widget.fullResolution) {
      return Image.memory(
        bytes,
        fit: widget.fit,
        gaplessPlayback: true,
        errorBuilder: widget.errorBuilder,
      );
    }
    return LayoutBuilder(
      builder: (context, constraints) => Image.memory(
        bytes,
        fit: widget.fit,
        gaplessPlayback: true,
        errorBuilder: widget.errorBuilder,
        cacheWidth: thumbnailCacheWidth(constraints, MediaQuery.devicePixelRatioOf(context)),
      ),
    );
  }
}
