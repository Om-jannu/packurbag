import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:pdfx/pdfx.dart';

import '../data/local_vault.dart';
import '../theme/app_theme.dart';

/// First page of an (encrypted) PDF as a thumbnail. [fallback] is shown while
/// loading fails or the file is not a readable PDF.
class PdfFirstPage extends StatefulWidget {
  const PdfFirstPage({super.key, required this.path, required this.fallback});

  final String path;
  final Widget fallback;

  // Rendered pages are small JPEGs; keep the most recent few.
  static final _cache = <String, Uint8List>{};
  static void evict(String path) => _cache.remove(path);

  @override
  State<PdfFirstPage> createState() => _PdfFirstPageState();
}

class _PdfFirstPageState extends State<PdfFirstPage> {
  Uint8List? _image;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(PdfFirstPage old) {
    super.didUpdateWidget(old);
    if (old.path != widget.path) _load();
  }

  Future<void> _load() async {
    final path = widget.path;
    final cached = PdfFirstPage._cache.remove(path);
    if (cached != null) {
      PdfFirstPage._cache[path] = cached;
      _image = cached;
      return;
    }
    _image = null;
    _failed = false;
    try {
      final bytes = await LocalVault().readDecrypted(path);
      final doc = await PdfDocument.openData(bytes);
      try {
        final page = await doc.getPage(1);
        try {
          final rendered = await page.render(
            width: 480,
            height: 480 * page.height / page.width,
            format: PdfPageImageFormat.jpeg,
            backgroundColor: '#FFFFFF',
            quality: 80,
          );
          final data = rendered?.bytes;
          if (data == null) throw StateError('No image');
          PdfFirstPage._cache[path] = data;
          while (PdfFirstPage._cache.length > 24) {
            PdfFirstPage._cache.remove(PdfFirstPage._cache.keys.first);
          }
          if (!mounted || widget.path != path) return;
          setState(() => _image = data);
        } finally {
          await page.close();
        }
      } finally {
        await doc.close();
      }
    } catch (_) {
      if (!mounted || widget.path != path) return;
      setState(() => _failed = true);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return widget.fallback;
    final image = _image;
    if (image == null) return Container(color: AppTheme.surfaceMuted(context));
    return Image.memory(
      image,
      fit: BoxFit.cover,
      alignment: Alignment.topCenter,
      gaplessPlayback: true,
    );
  }
}

/// Scrollable, pinch-zoomable view of every page of an encrypted PDF.
class PdfDocumentView extends StatefulWidget {
  const PdfDocumentView({super.key, required this.path, required this.onError});

  final String path;
  final Widget onError;

  @override
  State<PdfDocumentView> createState() => _PdfDocumentViewState();
}

class _PdfDocumentViewState extends State<PdfDocumentView> {
  late final PdfControllerPinch _controller = PdfControllerPinch(
    document: LocalVault().readDecrypted(widget.path).then(PdfDocument.openData),
  );
  bool _failed = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_failed) return widget.onError;
    return PdfViewPinch(
      controller: _controller,
      backgroundDecoration: const BoxDecoration(color: Colors.black),
      onDocumentError: (_) => setState(() => _failed = true),
    );
  }
}
