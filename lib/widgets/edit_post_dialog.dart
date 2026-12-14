import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/post_model.dart';
import '../services/mock_data_service.dart';
import 'custom_dropdown.dart';

/// Shared edit dialog for the Host & Faculty dashboards: title, description,
/// target department, and target academic year. Pops with the updated [PostModel].
Future<PostModel?> showEditPostDialog(
  BuildContext context, {
  required PostModel post,
  required Color accent,
}) {
  return showDialog<PostModel>(
    context: context,
    builder: (_) => EditPostDialog(post: post, accent: accent),
  );
}

class EditPostDialog extends StatefulWidget {
  final PostModel post;
  final Color accent;

  const EditPostDialog({super.key, required this.post, required this.accent});

  @override
  State<EditPostDialog> createState() => _EditPostDialogState();
}

class _EditPostDialogState extends State<EditPostDialog> {
  late final TextEditingController _titleCtrl;
  late final TextEditingController _descCtrl;
  late String _department;
  String? _targetYear;

  @override
  void initState() {
    super.initState();
    _titleCtrl = TextEditingController(text: widget.post.title);
    _descCtrl = TextEditingController(text: widget.post.description);
    final rawDept = widget.post.department.trim();
    _department =
        (rawDept.isEmpty || MockDataService.isAllDepartments(rawDept))
            ? 'All Departments'
            : rawDept;
    final rawYear = widget.post.targetYear?.trim();
    _targetYear = (rawYear == null ||
            rawYear.isEmpty ||
            rawYear.toLowerCase() == 'all' ||
            rawYear.toLowerCase() == 'all academic years')
        ? null
        : rawYear;
  }

  @override
  void dispose() {
    _titleCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  void _save() {
    final dataService = Provider.of<MockDataService>(
      context,
      listen: false,
    );
    final updated = widget.post.copyWith(
      title: _titleCtrl.text.trim(),
      description: _descCtrl.text.trim(),
      department: _department,
      targetYear: _targetYear,
      clearTargetYear: _targetYear == null,
    );
    dataService.updatePost(updated);
    Navigator.of(context).pop(updated);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('✅ Post updated successfully!'),
        backgroundColor: Colors.green,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dataService = Provider.of<MockDataService>(context, listen: false);
    final departmentOptions = [
      'All Departments',
      ...dataService.config.departments,
    ];
    if (!departmentOptions.contains(_department)) {
      departmentOptions.add(_department);
    }
    final selectableYears = dataService.config.academicYears
        .where((y) => y.trim().toLowerCase() != 'postgraduate')
        .toList();
    final yearOptions = ['All Academic Years', ...selectableYears];
    if (_targetYear != null && !yearOptions.contains(_targetYear!)) {
      yearOptions.add(_targetYear!);
    }
    final dialogTitle = widget.post.isEvent
        ? 'Event/Workshop'
        : (widget.post.category == PostCategory.gallery ? 'Gallery' : 'Post');

    return AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      title: Text(
        '✏️ Edit $dialogTitle',
        style: const TextStyle(fontSize: 17),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextFormField(
              controller: _titleCtrl,
              decoration: const InputDecoration(
                labelText: 'Title',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: _descCtrl,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Description',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            CustomDropdownField<String>(
              value: _department,
              labelText: 'Target Department',
              prefixIcon: Icons.school_outlined,
              items: departmentOptions,
              itemLabel: (d) => d,
              onChanged: (val) {
                if (val != null) {
                  setState(() => _department = val);
                }
              },
            ),
            const SizedBox(height: 12),
            CustomDropdownField<String>(
              value: _targetYear ?? 'All Academic Years',
              labelText: 'Target Academic Year',
              prefixIcon: Icons.calendar_month_outlined,
              items: yearOptions,
              itemLabel: (y) => y,
              onChanged: (val) {
                setState(() {
                  _targetYear =
                      (val == null || val == 'All Academic Years') ? null : val;
                });
              },
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        ElevatedButton(
          style: ElevatedButton.styleFrom(
            backgroundColor: widget.accent,
            foregroundColor: Colors.white,
          ),
          onPressed: _save,
          child: const Text(
            'Save Changes',
            style: TextStyle(fontWeight: FontWeight.bold),
          ),
        ),
      ],
    );
  }
}