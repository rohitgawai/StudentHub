import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import '../models/form_models.dart';
import '../models/post_model.dart';
import '../services/device_file_service.dart';
import 'app_image.dart';
import 'banner_image_crop_dialog.dart';
import 'link_form_editor.dart';
import 'post_image_zoom_modal.dart';

/// Compact outlined action button with a leading icon, vertical divider,
/// label, and subtle format hint underneath.
class AttachmentActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final String? helperText;
  final VoidCallback? onTap;
  final Color accentColor;
  final bool isActive;

  const AttachmentActionButton({
    super.key,
    required this.icon,
    required this.label,
    this.helperText,
    this.onTap,
    this.accentColor = const Color(0xFF2563EB),
    this.isActive = false,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final enabled = onTap != null;
    final darkFg = Color.lerp(accentColor, Colors.white, 0.35)!;
    final fgColor = enabled
        ? (isDark ? darkFg : accentColor)
        : Colors.grey;
    final borderColor = enabled
        ? (isActive
            ? fgColor
            : fgColor.withValues(alpha: isDark ? 0.55 : 0.45))
        : Colors.grey.withValues(alpha: 0.35);
    final fillColor = enabled
        ? fgColor.withValues(alpha: isDark ? 0.10 : (isActive ? 0.09 : 0.05))
        : (isDark ? const Color(0xFF18181B) : const Color(0xFFF8FAFC));

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Material(
          color: fillColor,
          borderRadius: BorderRadius.circular(12),
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(12),
            child: Container(
              height: 46,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: borderColor,
                  width: isActive ? 1.5 : 1.1,
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(icon, size: 20, color: fgColor),
                  const SizedBox(width: 9),
                  Container(
                    width: 1,
                    height: 22,
                    color: fgColor.withValues(alpha: 0.25),
                  ),
                  const SizedBox(width: 9),
                  Flexible(
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: fgColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        if (helperText != null && helperText!.isNotEmpty) ...[
          const SizedBox(height: 5),
          Text(
            helperText!,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 11,
              color: isDark ? Colors.grey.shade400 : const Color(0xFF64748B),
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ],
    );
  }
}

/// Reusable header for attachment cards with a soft icon badge, title, and
/// subtitle.
class AttachmentsCardHeader extends StatelessWidget {
  final String title;
  final String subtitle;
  final IconData icon;
  final Color accentColor;

  const AttachmentsCardHeader({
    super.key,
    this.title = 'Attachments',
    this.subtitle = 'Add supporting media or documents',
    this.icon = Icons.attach_file_rounded,
    this.accentColor = const Color(0xFF2563EB),
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final badgeBg = accentColor.withValues(alpha: isDark ? 0.16 : 0.10);
    final iconColor = isDark
        ? Color.lerp(accentColor, Colors.white, 0.35)!
        : accentColor;

    return Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: badgeBg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 19, color: iconColor),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  fontSize: 14.5,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 1),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 11.5,
                  color: isDark ? Colors.grey.shade400 : const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// Unified Attachments card for Campus Post and Event & Workshop creation:
/// Side-by-side Upload Image & Attach PDF buttons with format hints, plus
/// previews for the selected image and PDF.
class AttachmentsSectionCard extends StatefulWidget {
  final String? initialImageUrl;
  final ValueChanged<String?> onImageSelected;
  final ValueChanged<String?>? onOriginalImageSelected;
  final ValueChanged<List<PostAttachment>> onPdfsChanged;
  final bool showLinkForm;
  final Color linkFormAccent;
  final String initialFormLabel;
  final ValueChanged<List<PostLink>>? onLinksChanged;
  final ValueChanged<FormDefinition?>? onFormChanged;

  /// When non-null (used for Event & Workshop cover banners), picking the
  /// 1st image opens an interactive crop/adjust modal locked to this aspect
  /// ratio, and the preview uses the same banner proportions.
  final double? bannerAspectRatio;

  const AttachmentsSectionCard({
    super.key,
    this.initialImageUrl,
    required this.onImageSelected,
    this.onOriginalImageSelected,
    required this.onPdfsChanged,
    this.showLinkForm = false,
    this.linkFormAccent = const Color(0xFF7C3AED),
    this.initialFormLabel = 'Response Form',
    this.onLinksChanged,
    this.onFormChanged,
    this.bannerAspectRatio,
  });

  @override
  State<AttachmentsSectionCard> createState() => _AttachmentsSectionCardState();
}

class _AttachmentsSectionCardState extends State<AttachmentsSectionCard> {
  String? _selectedImageUrl;
  String? _selectedImageName;
  String? _originalImageUrl;
  Uint8List? _originalImageBytes;
  String? _originalImageName;
  String? _selectedPdfTitle;
  String? _selectedPdfSize;
  String? _selectedPdfUrl;

  @override
  void initState() {
    super.initState();
    _selectedImageUrl = widget.initialImageUrl;
    if (_selectedImageUrl != null && _selectedImageUrl!.isNotEmpty) {
      _selectedImageName = 'Uploaded_Image.jpg';
    }
  }

  Future<void> _pickImage() async {
    try {
      final picked = await pickImageFromDevice();
      if (picked == null || !mounted) return;

      final bannerRatio = widget.bannerAspectRatio;
      if (bannerRatio != null) {
        final bytes = await _resolvePickedBytes(picked);
        if (!mounted) return;
        if (bytes != null && bytes.isNotEmpty) {
          final result = await showBannerImageCropDialog(
            context,
            imageBytes: bytes,
            fileName: picked.name,
            aspectRatio: bannerRatio,
          );
          if (result == null || !mounted) return;
          final originalUri = _encodeDataUri(bytes, picked.name);
          setState(() {
            _originalImageBytes = bytes;
            _originalImageName = picked.name;
            _originalImageUrl = originalUri;
            _selectedImageUrl = result.dataUri;
            _selectedImageName = result.fileName;
          });
          widget.onOriginalImageSelected?.call(_originalImageUrl);
          widget.onImageSelected(_selectedImageUrl);
          return;
        }
      }

      setState(() {
        _originalImageBytes = picked.bytes;
        _originalImageName = picked.name;
        _originalImageUrl = picked.source;
        _selectedImageUrl = picked.source;
        _selectedImageName = picked.name;
      });
      widget.onOriginalImageSelected?.call(_originalImageUrl);
      widget.onImageSelected(_selectedImageUrl);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Could not open file picker. Please try again.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  String _encodeDataUri(Uint8List bytes, String fileName) {
    final lower = fileName.toLowerCase();
    final mime = lower.endsWith('.png') ? 'image/png' : 'image/jpeg';
    return 'data:$mime;base64,${base64Encode(bytes)}';
  }

  Future<Uint8List?> _resolvePickedBytes(PickedDeviceFile picked) async {
    if (picked.bytes != null && picked.bytes!.isNotEmpty) {
      return picked.bytes;
    }
    if (picked.path != null && picked.path!.isNotEmpty) {
      try {
        return await File(picked.path!).readAsBytes();
      } catch (_) {
        return null;
      }
    }
    final src = picked.source;
    if (src != null && src.startsWith('data:')) {
      final comma = src.indexOf(',');
      if (comma != -1) {
        return base64Decode(src.substring(comma + 1));
      }
    }
    return null;
  }

  Future<void> _reAdjustBanner() async {
    final bannerRatio = widget.bannerAspectRatio;
    final bytes = _originalImageBytes;
    if (bannerRatio == null || bytes == null) return;
    final result = await showBannerImageCropDialog(
      context,
      imageBytes: bytes,
      fileName: _originalImageName ?? _selectedImageName ?? 'banner.jpg',
      aspectRatio: bannerRatio,
    );
    if (result == null || !mounted) return;
    setState(() {
      _selectedImageUrl = result.dataUri;
      _selectedImageName = result.fileName;
    });
    widget.onImageSelected(_selectedImageUrl);
  }

  void _clearImage() {
    setState(() {
      _selectedImageUrl = null;
      _selectedImageName = null;
      _originalImageUrl = null;
      _originalImageBytes = null;
      _originalImageName = null;
    });
    widget.onOriginalImageSelected?.call(null);
    widget.onImageSelected(null);
  }

  Future<void> _pickPdf() async {
    try {
      final picked = await pickPdfFromDevice();
      if (picked == null || !mounted) return;
      setState(() {
        _selectedPdfTitle = picked.name;
        _selectedPdfSize = picked.sizeLabel;
        _selectedPdfUrl = picked.source;
      });
      widget.onPdfsChanged([
        PostAttachment(
          title: picked.name,
          fileType: 'pdf',
          url: _selectedPdfUrl ?? 'official_document.pdf',
          fileSize: _selectedPdfSize ?? 'Size unknown',
        ),
      ]);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Could not open file picker. Please try again.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _clearPdf() {
    setState(() {
      _selectedPdfTitle = null;
      _selectedPdfSize = null;
      _selectedPdfUrl = null;
    });
    widget.onPdfsChanged([]);
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final hasImage = _selectedImageUrl != null && _selectedImageUrl!.isNotEmpty;
    final hasPdf = _selectedPdfTitle != null && _selectedPdfTitle!.isNotEmpty;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF121212) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? const Color(0xFF262626) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const AttachmentsCardHeader(),
          const SizedBox(height: 14),

          // Row 1: Side-by-side Upload Image & Attach PDF
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: AttachmentActionButton(
                  icon: Icons.add_photo_alternate_outlined,
                  label: hasImage ? 'Change Image' : 'Upload Image',
                  helperText: widget.bannerAspectRatio == null
                      ? 'JPG, PNG (Max 10 MB)'
                      : (widget.bannerAspectRatio! >= 2.4
                          ? 'Banner 14:5 • JPG, PNG'
                          : 'Cover 16:10 • JPG, PNG'),
                  isActive: hasImage,
                  onTap: _pickImage,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: AttachmentActionButton(
                  icon: Icons.picture_as_pdf_rounded,
                  label: hasPdf ? 'Change PDF' : 'Attach PDF',
                  helperText: 'PDF (Max 10 MB)',
                  isActive: hasPdf,
                  onTap: _pickPdf,
                ),
              ),
            ],
          ),

          // Selected Image Preview
          if (hasImage) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: Stack(
                children: [
                  GestureDetector(
                    onTap: () => showPostImageZoomModal(
                      context,
                      imageUrl: _originalImageUrl ?? _selectedImageUrl!,
                      title: _selectedImageName ?? 'Attached Photo',
                    ),
                    child: widget.bannerAspectRatio != null
                        ? AspectRatio(
                            aspectRatio: widget.bannerAspectRatio!,
                            child: AppImage(
                              source: _selectedImageUrl,
                              width: double.infinity,
                              fit: BoxFit.cover,
                            ),
                          )
                        : AppImage(
                            source: _selectedImageUrl,
                            height: 140,
                            width: double.infinity,
                            fit: BoxFit.cover,
                          ),
                  ),
                  if (widget.bannerAspectRatio != null &&
                      _originalImageBytes != null)
                    Positioned(
                      right: 8,
                      bottom: 8,
                      child: Material(
                        color: Colors.black.withValues(alpha: 0.62),
                        borderRadius: BorderRadius.circular(8),
                        child: InkWell(
                          onTap: _reAdjustBanner,
                          borderRadius: BorderRadius.circular(8),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.crop_rounded,
                                  size: 13,
                                  color: Colors.white,
                                ),
                                SizedBox(width: 4),
                                Text(
                                  'Adjust',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 10.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  Positioned(
                    left: 8,
                    bottom: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.black54,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.image, color: Colors.white, size: 12),
                          const SizedBox(width: 4),
                          Text(
                            _selectedImageName ?? 'Uploaded_Photo.jpg',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    right: 8,
                    top: 8,
                    child: CircleAvatar(
                      radius: 14,
                      backgroundColor: Colors.black54,
                      child: IconButton(
                        iconSize: 14,
                        padding: EdgeInsets.zero,
                        icon: const Icon(Icons.close, color: Colors.white),
                        onPressed: _clearImage,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Selected PDF Preview
          if (hasPdf) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: isDark ? const Color(0xFF18181B) : const Color(0xFFF8FAFC),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(
                  color: isDark ? const Color(0xFF262626) : const Color(0xFFE2E8F0),
                ),
              ),
              child: Row(
                children: [
                  const Icon(Icons.picture_as_pdf_rounded, color: Colors.red, size: 24),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _selectedPdfTitle!,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: isDark ? Colors.white : const Color(0xFF0F172A),
                          ),
                        ),
                        Text(
                          _selectedPdfSize ?? 'PDF attached',
                          style: TextStyle(
                            fontSize: 11,
                            color: isDark ? Colors.grey.shade400 : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded, size: 18),
                    tooltip: 'Remove PDF',
                    visualDensity: VisualDensity.compact,
                    onPressed: _clearPdf,
                  ),
                ],
              ),
            ),
          ],

          if (widget.showLinkForm) ...[
            const SizedBox(height: 12),
            Divider(
              height: 1,
              color: isDark ? const Color(0xFF262626) : const Color(0xFFE2E8F0),
            ),
            const SizedBox(height: 12),

            // Row 2: + Link and + Form
            LinkFormEditor(
              accent: widget.linkFormAccent,
              initialFormLabel: widget.initialFormLabel,
              onLinksChanged: widget.onLinksChanged,
              onFormChanged: widget.onFormChanged,
            ),
          ],
        ],
      ),
    );
  }
}

/// Separate "Additional" card for adding links or creating a form, matching the
/// Attachments card layout with a soft purple accent.
class AdditionalSectionCard extends StatelessWidget {
  final String subtitle;
  final Color accentColor;
  final String initialFormLabel;
  final ValueChanged<List<PostLink>> onLinksChanged;
  final ValueChanged<FormDefinition?> onFormChanged;

  const AdditionalSectionCard({
    super.key,
    this.subtitle = 'Add a link or create a form',
    this.accentColor = const Color(0xFF7C3AED),
    required this.initialFormLabel,
    required this.onLinksChanged,
    required this.onFormChanged,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF121212) : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isDark ? const Color(0xFF262626) : const Color(0xFFE2E8F0),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: isDark ? 0.3 : 0.03),
            blurRadius: 10,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AttachmentsCardHeader(
            title: 'Additional',
            subtitle: subtitle,
            icon: Icons.library_add_outlined,
            accentColor: accentColor,
          ),
          const SizedBox(height: 14),
          LinkFormEditor(
            accent: accentColor,
            initialFormLabel: initialFormLabel,
            onLinksChanged: onLinksChanged,
            onFormChanged: onFormChanged,
          ),
        ],
      ),
    );
  }
}
