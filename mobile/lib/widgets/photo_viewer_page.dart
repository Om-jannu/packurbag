import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';

import 'attachment_kind.dart';
import 'attachment_thumbnail.dart';
import 'pdf_widgets.dart';

/// Full-screen, zoomable, swipeable view of one or more locally-stored
/// photos — used for both Documents and expense receipts.
class PhotoViewerPage extends StatefulWidget {
  const PhotoViewerPage({
    super.key,
    required this.imagePaths,
    required this.title,
    this.initialIndex = 0,
  });

  final List<String> imagePaths;
  final String title;
  final int initialIndex;

  @override
  State<PhotoViewerPage> createState() => _PhotoViewerPageState();
}

class _PhotoViewerPageState extends State<PhotoViewerPage> {
  late final PageController _pageController;
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    _pageController = PageController(initialPage: widget.initialIndex);
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final multiple = widget.imagePaths.length > 1;
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(multiple ? '${widget.title} (${_currentIndex + 1}/${widget.imagePaths.length})' : widget.title),
        actions: [
          if (!isImageAttachment(widget.imagePaths[_currentIndex]))
            IconButton(
              tooltip: 'Open in another app',
              icon: const Icon(LucideIcons.externalLink),
              onPressed: () => openAttachmentExternally(context, widget.imagePaths[_currentIndex]),
            ),
        ],
      ),
      body: PageView.builder(
        controller: _pageController,
        itemCount: widget.imagePaths.length,
        onPageChanged: (index) => setState(() => _currentIndex = index),
        itemBuilder: (context, index) {
          final path = widget.imagePaths[index];
          if (isPdfAttachment(path)) {
            return PdfDocumentView(path: path, onError: _OtherFilePage(path: path));
          }
          if (!isImageAttachment(path)) return _OtherFilePage(path: path);
          return Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Center(
              child: InteractiveViewer(
                minScale: 0.5,
                maxScale: 4,
                // Full resolution: the viewer zooms in up to 4x.
                child: buildAttachmentThumbnail(
                  context,
                  path,
                  iconSize: 64,
                  fullResolution: true,
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Page for a file that can't be previewed in the app: name and a button that
/// opens it in whichever app handles that type.
class _OtherFilePage extends StatelessWidget {
  const _OtherFilePage({required this.path});

  final String path;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(LucideIcons.fileText, size: 64, color: Colors.white70),
            const SizedBox(height: 12),
            Text(
              attachmentDisplayName(path),
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 16),
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => openAttachmentExternally(context, path),
              icon: const Icon(LucideIcons.externalLink),
              label: const Text('Open in another app'),
            ),
          ],
        ),
      ),
    );
  }
}
