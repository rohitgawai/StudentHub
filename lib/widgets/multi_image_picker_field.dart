import 'package:flutter/material.dart';
import '../services/device_file_service.dart';
import 'app_image.dart';
import 'attachments_section_card.dart';
import 'post_image_zoom_modal.dart';

/// Multi-image upload field for gallery posts: collects 3-6 images from the
/// device picker, shows thumbnails with per-image remove, and reports the
/// current selection through [onImagesChanged].
class MultiImagePickerField extends StatefulWidget {
  final List<String> initialImages;
  final ValueChanged<List<String>> onImagesChanged;
  final int minImages;
  final int maxImages;

  const MultiImagePickerField({
    super.key,
    this.initialImages = const [],
    required this.onImagesChanged,
    this.minImages = 3,
    this.maxImages = 6,
  });

  @override
  State<MultiImagePickerField> createState() => _MultiImagePickerFieldState();
}

class _MultiImagePickerFieldState extends State<MultiImagePickerField> {
  late List<String> _images;

  @override
  void initState() {
    super.initState();
    _images = List.from(widget.initialImages);
  }

  Future<void> _pickImages() async {
    final remaining = widget.maxImages - _images.length;
    if (remaining <= 0) return;
    try {
      final picked = await pickMultipleImagesFromDevice(limit: remaining);
      if (!mounted) return;
      if (picked.isEmpty) return;
      final sources = picked
          .map((f) => f.source)
          .whereType<String>()
          .take(remaining)
          .toList();
      if (sources.isEmpty) return;
      setState(() => _images.addAll(sources));
      widget.onImagesChanged(List.from(_images));
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('⚠️ Could not open file picker. Please try again.'),
          backgroundColor: Colors.red,
        ),
      );
    }
  }

  void _removeImage(int index) {
    setState(() => _images.removeAt(index));
    widget.onImagesChanged(List.from(_images));
  }

  @override
  Widget build(BuildContext context) {
    final canAdd = _images.length < widget.maxImages;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
          if (_images.isNotEmpty) ...[
            GridView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 3,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
              ),
              itemCount: _images.length,
              itemBuilder: (context, index) {
                return Stack(
                  fit: StackFit.expand,
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(10),
                      child: GestureDetector(
                        onTap: () => showPostImageZoomModal(
                          context,
                          imageUrl: _images[index],
                          title: 'Gallery Image ${index + 1}',
                        ),
                        child: AppImage(
                          source: _images[index],
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                    Positioned(
                      left: 4,
                      bottom: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black54,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '${index + 1}',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      right: 4,
                      top: 4,
                      child: GestureDetector(
                        onTap: () => _removeImage(index),
                        child: CircleAvatar(
                          radius: 12,
                          backgroundColor: Colors.black54,
                          child: const Icon(
                            Icons.close,
                            size: 13,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 10),
          ],

          SizedBox(
            width: double.infinity,
            child: AttachmentActionButton(
              icon: Icons.add_photo_alternate_outlined,
              label: canAdd
                  ? (_images.isEmpty ? 'Upload Image' : 'Add More Images (${_images.length}/${widget.maxImages})')
                  : 'Maximum images added',
              helperText: 'JPG, PNG (Max 10 MB)',
              isActive: _images.isNotEmpty,
              onTap: canAdd ? _pickImages : null,
            ),
          ),
        ],
    );
  }
}