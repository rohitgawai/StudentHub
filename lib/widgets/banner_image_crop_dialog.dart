import 'dart:convert';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// Result returned by [showBannerImageCropDialog].
class BannerCropResult {
  final String dataUri;
  final String fileName;
  final bool wasCropped;

  const BannerCropResult({
    required this.dataUri,
    required this.fileName,
    required this.wasCropped,
  });
}

enum _DragMode { none, move, topLeft, topRight, bottomLeft, bottomRight }

/// Opens a full-screen crop & adjust editor showing the full image with a
/// movable and corner-resizable crop frame locked to [aspectRatio].
Future<BannerCropResult?> showBannerImageCropDialog(
  BuildContext context, {
  required Uint8List imageBytes,
  required String fileName,
  double aspectRatio = 2.8,
  String? title,
}) {
  return Navigator.of(context, rootNavigator: true).push<BannerCropResult>(
    PageRouteBuilder<BannerCropResult>(
      opaque: true,
      transitionDuration: const Duration(milliseconds: 200),
      reverseTransitionDuration: const Duration(milliseconds: 160),
      pageBuilder: (_, _, _) => BannerImageCropScreen(
        imageBytes: imageBytes,
        fileName: fileName,
        aspectRatio: aspectRatio,
        title: title,
      ),
      transitionsBuilder: (_, animation, _, child) {
        return FadeTransition(opacity: animation, child: child);
      },
    ),
  );
}

class BannerImageCropScreen extends StatefulWidget {
  final Uint8List imageBytes;
  final String fileName;
  final double aspectRatio;
  final String? title;

  const BannerImageCropScreen({
    super.key,
    required this.imageBytes,
    required this.fileName,
    this.aspectRatio = 2.8,
    this.title,
  });

  @override
  State<BannerImageCropScreen> createState() => _BannerImageCropScreenState();
}

class _BannerImageCropScreenState extends State<BannerImageCropScreen> {
  ui.Image? _decodedImage;
  bool _loadFailed = false;
  bool _isExporting = false;

  /// Crop rectangle in original [ui.Image] pixel coordinates.
  Rect? _cropRect;
  _DragMode _dragMode = _DragMode.none;

  @override
  void initState() {
    super.initState();
    _decodeBytes();
  }

  @override
  void dispose() {
    _decodedImage?.dispose();
    super.dispose();
  }

  Future<void> _decodeBytes() async {
    try {
      final codec = await ui.instantiateImageCodec(widget.imageBytes);
      final frame = await codec.getNextFrame();
      if (!mounted) {
        frame.image.dispose();
        return;
      }
      setState(() {
        _decodedImage = frame.image;
        _cropRect = _initialCropRect(frame.image);
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loadFailed = true);
    }
  }

  Rect _initialCropRect(ui.Image img) {
    final imgW = img.width.toDouble();
    final imgH = img.height.toDouble();
    var cropW = imgW;
    var cropH = cropW / widget.aspectRatio;
    if (cropH > imgH) {
      cropH = imgH;
      cropW = cropH * widget.aspectRatio;
    }
    return Rect.fromLTWH(
      (imgW - cropW) / 2,
      (imgH - cropH) / 2,
      cropW,
      cropH,
    );
  }

  void _onPanStart(
    DragStartDetails details,
    Rect displayCropRect,
  ) {
    final pos = details.localPosition;
    const hitRadius = 28.0;

    if ((pos - displayCropRect.topLeft).distance <= hitRadius) {
      _dragMode = _DragMode.topLeft;
    } else if ((pos - displayCropRect.topRight).distance <= hitRadius) {
      _dragMode = _DragMode.topRight;
    } else if ((pos - displayCropRect.bottomLeft).distance <= hitRadius) {
      _dragMode = _DragMode.bottomLeft;
    } else if ((pos - displayCropRect.bottomRight).distance <= hitRadius) {
      _dragMode = _DragMode.bottomRight;
    } else if (displayCropRect.contains(pos)) {
      _dragMode = _DragMode.move;
    } else {
      _dragMode = _DragMode.none;
    }
  }

  void _onPanUpdate(DragUpdateDetails details, double fitScale) {
    final img = _decodedImage;
    final rect = _cropRect;
    if (img == null || rect == null || _dragMode == _DragMode.none) return;

    final imgW = img.width.toDouble();
    final imgH = img.height.toDouble();
    final dx = details.delta.dx / fitScale;
    final dy = details.delta.dy / fitScale;

    if (_dragMode == _DragMode.move) {
      final nextLeft = (rect.left + dx).clamp(0.0, imgW - rect.width);
      final nextTop = (rect.top + dy).clamp(0.0, imgH - rect.height);
      setState(() {
        _cropRect = Rect.fromLTWH(nextLeft, nextTop, rect.width, rect.height);
      });
      return;
    }

    // Corner resize while keeping the opposite corner anchored and maintaining
    // widget.aspectRatio.
    final minW = math.min(imgW, 80.0 / fitScale);
    final ratio = widget.aspectRatio;

    double anchorX;
    double anchorY;
    double targetW;

    switch (_dragMode) {
      case _DragMode.topLeft:
        anchorX = rect.right;
        anchorY = rect.bottom;
        final wFromX = rect.width - dx;
        final wFromY = (rect.height - dy) * ratio;
        targetW = dx.abs() >= dy.abs() ? wFromX : wFromY;
        final maxW = math.min(anchorX, anchorY * ratio);
        targetW = targetW.clamp(minW, maxW);
        final targetH = targetW / ratio;
        setState(() {
          _cropRect = Rect.fromLTWH(
            anchorX - targetW,
            anchorY - targetH,
            targetW,
            targetH,
          );
        });
      case _DragMode.topRight:
        anchorX = rect.left;
        anchorY = rect.bottom;
        final wFromX = rect.width + dx;
        final wFromY = (rect.height - dy) * ratio;
        targetW = dx.abs() >= dy.abs() ? wFromX : wFromY;
        final maxW = math.min(imgW - anchorX, anchorY * ratio);
        targetW = targetW.clamp(minW, maxW);
        final targetH = targetW / ratio;
        setState(() {
          _cropRect = Rect.fromLTWH(
            anchorX,
            anchorY - targetH,
            targetW,
            targetH,
          );
        });
      case _DragMode.bottomLeft:
        anchorX = rect.right;
        anchorY = rect.top;
        final wFromX = rect.width - dx;
        final wFromY = (rect.height + dy) * ratio;
        targetW = dx.abs() >= dy.abs() ? wFromX : wFromY;
        final maxW = math.min(anchorX, (imgH - anchorY) * ratio);
        targetW = targetW.clamp(minW, maxW);
        final targetH = targetW / ratio;
        setState(() {
          _cropRect = Rect.fromLTWH(
            anchorX - targetW,
            anchorY,
            targetW,
            targetH,
          );
        });
      case _DragMode.bottomRight:
        anchorX = rect.left;
        anchorY = rect.top;
        final wFromX = rect.width + dx;
        final wFromY = (rect.height + dy) * ratio;
        targetW = dx.abs() >= dy.abs() ? wFromX : wFromY;
        final maxW = math.min(imgW - anchorX, (imgH - anchorY) * ratio);
        targetW = targetW.clamp(minW, maxW);
        final targetH = targetW / ratio;
        setState(() {
          _cropRect = Rect.fromLTWH(anchorX, anchorY, targetW, targetH);
        });
      case _DragMode.move:
      case _DragMode.none:
        break;
    }
  }

  void _onPanEnd(DragEndDetails _) {
    _dragMode = _DragMode.none;
  }

  Size _outputDimensions() {
    const outWidth = 1400.0;
    final outHeight = (outWidth / widget.aspectRatio).roundToDouble();
    return Size(outWidth, outHeight);
  }

  Future<void> _applyCrop() async {
    final img = _decodedImage;
    final srcRect = _cropRect;
    if (img == null || srcRect == null) return;

    setState(() => _isExporting = true);
    try {
      final outDims = _outputDimensions();
      final dstRect = Rect.fromLTWH(0, 0, outDims.width, outDims.height);

      final recorder = ui.PictureRecorder();
      final canvas = Canvas(recorder, dstRect);
      final paint = Paint()..filterQuality = FilterQuality.high;
      canvas.drawImageRect(img, srcRect, dstRect, paint);

      final picture = recorder.endRecording();
      final cropped = await picture.toImage(
        outDims.width.toInt(),
        outDims.height.toInt(),
      );
      final byteData = await cropped.toByteData(format: ui.ImageByteFormat.png);
      cropped.dispose();
      picture.dispose();

      if (byteData == null) {
        throw StateError('Failed to encode cropped image');
      }

      final pngBytes = byteData.buffer.asUint8List();
      final dataUri = 'data:image/png;base64,${base64Encode(pngBytes)}';
      if (!mounted) return;
      Navigator.of(context).pop(
        BannerCropResult(
          dataUri: dataUri,
          fileName: _croppedFileName(widget.fileName),
          wasCropped: true,
        ),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _isExporting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Could not crop image. Please try again.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  static String _croppedFileName(String original) {
    final dot = original.lastIndexOf('.');
    final stem = dot > 0 ? original.substring(0, dot) : original;
    return '${stem}_adjusted.png';
  }

  @override
  Widget build(BuildContext context) {
    final outDims = _outputDimensions();
    final isWideBanner = widget.aspectRatio >= 2.4;
    final editorTitle = widget.title ?? 'Crop & Adjust';
    final applyLabel = isWideBanner ? 'Apply Banner' : 'Apply Image';
    final canApply = _decodedImage != null && _cropRect != null && !_isExporting;

    return Scaffold(
      backgroundColor: const Color(0xFF090D16),
      body: SafeArea(
        child: Column(
          children: [
            // Clean Top Bar (Close on left, centered title)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  IconButton(
                    onPressed: _isExporting
                        ? null
                        : () => Navigator.of(context).pop(),
                    icon: const Icon(
                      Icons.close_rounded,
                      color: Colors.white,
                      size: 26,
                    ),
                    tooltip: 'Cancel',
                  ),
                  Expanded(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          editorTitle,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        Text(
                          isWideBanner
                              ? 'Event Banner (${outDims.width.toInt()}×${outDims.height.toInt()})'
                              : 'Post Cover (${outDims.width.toInt()}×${outDims.height.toInt()})',
                          style: const TextStyle(
                            color: Colors.white54,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 48),
                ],
              ),
            ),

            // Full-Image Canvas with Overlay Crop Box
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final canvasW = constraints.maxWidth;
                    final canvasH = constraints.maxHeight;

                    if (_loadFailed) {
                      return const Center(
                        child: Text(
                          'Unable to preview image',
                          style: TextStyle(color: Colors.white70, fontSize: 13),
                        ),
                      );
                    }

                    final img = _decodedImage;
                    final cropRect = _cropRect;
                    if (img == null || cropRect == null) {
                      return const Center(
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      );
                    }

                    final fitScale = math.min(
                      canvasW / img.width,
                      canvasH / img.height,
                    );
                    final displayW = img.width * fitScale;
                    final displayH = img.height * fitScale;
                    final imgLeft = (canvasW - displayW) / 2;
                    final imgTop = (canvasH - displayH) / 2;

                    final displayCropRect = Rect.fromLTWH(
                      imgLeft + cropRect.left * fitScale,
                      imgTop + cropRect.top * fitScale,
                      cropRect.width * fitScale,
                      cropRect.height * fitScale,
                    );

                    return GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onPanStart: (d) => _onPanStart(d, displayCropRect),
                      onPanUpdate: (d) => _onPanUpdate(d, fitScale),
                      onPanEnd: _onPanEnd,
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Positioned(
                            left: imgLeft,
                            top: imgTop,
                            width: displayW,
                            height: displayH,
                            child: RawImage(
                              image: img,
                              fit: BoxFit.fill,
                            ),
                          ),
                          CustomPaint(
                            painter: _FullImageCropOverlayPainter(
                              cropRect: displayCropRect,
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),

            // Hint Pill
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Text(
                'Drag corners to resize • Drag inside to reposition',
                style: TextStyle(
                  color: Colors.white70,
                  fontSize: 11.5,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            const SizedBox(height: 14),

            // Clean Bottom Apply Button
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 18),
              child: SizedBox(
                width: double.infinity,
                height: 50,
                child: ElevatedButton.icon(
                  onPressed: canApply ? _applyCrop : null,
                  icon: _isExporting
                      ? const SizedBox(
                          width: 17,
                          height: 17,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_rounded, size: 20),
                  label: Text(
                    _isExporting ? 'Applying...' : applyLabel,
                    style: const TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF2563EB),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 0,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FullImageCropOverlayPainter extends CustomPainter {
  final Rect cropRect;

  const _FullImageCropOverlayPainter({required this.cropRect});

  @override
  void paint(Canvas canvas, Size size) {
    // Dim everything outside the crop rectangle
    final overlayPath = Path()
      ..addRect(Offset.zero & size)
      ..addRect(cropRect)
      ..fillType = PathFillType.evenOdd;
    canvas.drawPath(
      overlayPath,
      Paint()..color = Colors.black.withValues(alpha: 0.58),
    );

    // Rule-of-thirds grid inside crop rectangle
    final gridPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.45)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 0.8;

    for (var i = 1; i <= 2; i++) {
      final dx = cropRect.left + cropRect.width * (i / 3);
      final dy = cropRect.top + cropRect.height * (i / 3);
      canvas.drawLine(
        Offset(dx, cropRect.top),
        Offset(dx, cropRect.bottom),
        gridPaint,
      );
      canvas.drawLine(
        Offset(cropRect.left, dy),
        Offset(cropRect.right, dy),
        gridPaint,
      );
    }

    // Crisp crop border
    canvas.drawRect(
      cropRect,
      Paint()
        ..color = Colors.white
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6,
    );

    // Circular white corner handles (matching reference image)
    final handleFill = Paint()..color = Colors.white;
    final handleShadow = Paint()
      ..color = Colors.black.withValues(alpha: 0.25)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;

    for (final corner in [
      cropRect.topLeft,
      cropRect.topRight,
      cropRect.bottomLeft,
      cropRect.bottomRight,
    ]) {
      canvas.drawCircle(corner, 9, handleFill);
      canvas.drawCircle(corner, 9, handleShadow);
    }
  }

  @override
  bool shouldRepaint(covariant _FullImageCropOverlayPainter oldDelegate) =>
      oldDelegate.cropRect != cropRect;
}
