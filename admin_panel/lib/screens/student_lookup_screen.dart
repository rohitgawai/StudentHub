import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/admin_user_model.dart';
import '../services/admin_supabase_service.dart';
import '../theme/admin_theme.dart';
import '../widgets/admin_components.dart';

class StudentLookupScreen extends StatefulWidget {
  const StudentLookupScreen({super.key});

  @override
  State<StudentLookupScreen> createState() => _StudentLookupScreenState();
}

class _StudentLookupScreenState extends State<StudentLookupScreen> {
  final _searchController = TextEditingController();
  AdminUserModel? _selectedStudent;

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _formatRoleName(String roleKey) {
    switch (roleKey.toLowerCase()) {
      case 'host':
      case 'eventhost':
      case 'event_host':
        return 'Host';
      case 'faculty':
        return 'Faculty';
      default:
        return 'Student';
    }
  }

  Color _roleColor(String roleKey) {
    switch (roleKey.toLowerCase()) {
      case 'faculty':
        return AdminTheme.purpleAccent;
      case 'host':
      case 'eventhost':
      case 'event_host':
        return AdminTheme.link;
      default:
        return AdminTheme.mute;
    }
  }

  void _showDeleteUserDialog(BuildContext context, AdminUserModel user) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              color: AdminTheme.statusDanger,
              size: 20,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Permanently remove user',
                style: AdminTheme.sans(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: AdminTheme.ink,
                ),
              ),
            ),
          ],
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Are you sure you want to permanently delete ${user.fullName}?',
                style: AdminTheme.sans(color: AdminTheme.ink, fontSize: 14),
              ),
              const SizedBox(height: 4),
              Text(
                '${user.email} · ${user.studentId ?? 'No ID'}',
                style: AdminTheme.mono(color: AdminTheme.mute, fontSize: 11),
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AdminTheme.statusDanger.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(AdminTheme.radiusButton),
                  border: Border.all(
                    color: AdminTheme.statusDanger.withValues(alpha: 0.35),
                  ),
                ),
                child: Text(
                  'This action cannot be undone. Their profile will be erased and they will be removed from the User Directory.',
                  style: AdminTheme.sans(
                    color: AdminTheme.statusDanger,
                    fontSize: 12,
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton.icon(
            style: ElevatedButton.styleFrom(
              backgroundColor: AdminTheme.statusDanger,
              foregroundColor: AdminTheme.onPrimary,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              final service =
                  Provider.of<AdminSupabaseService>(context, listen: false);
              final deleted = await service.deleteUser(user.id);
              if (!mounted) return;
              if (deleted && _selectedStudent?.id == user.id) {
                setState(() => _selectedStudent = null);
              }
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      deleted
                          ? '${user.fullName} permanently removed.'
                          : 'Delete failed. Account was not removed — check server/network.',
                    ),
                    backgroundColor: deleted
                        ? AdminTheme.statusOnline
                        : AdminTheme.statusDanger,
                  ),
                );
              }
            },
            icon: const Icon(Icons.delete_forever_rounded, size: 16),
            label: const Text('Permanently delete'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = Provider.of<AdminSupabaseService>(context);
    final isDesktop = MediaQuery.of(context).size.width >= 900;

    final query = _searchController.text.toLowerCase().trim();
    final searchResults = service.allUsers.where((u) {
      if (query.isEmpty) return true;
      return u.fullName.toLowerCase().contains(query) ||
          u.email.toLowerCase().contains(query) ||
          (u.studentId?.toLowerCase().contains(query) ?? false) ||
          (u.branch?.toLowerCase().contains(query) ?? false) ||
          (u.mobileNumber?.toLowerCase().contains(query) ?? false);
    }).toList();

    return Padding(
      padding: EdgeInsets.all(isDesktop ? 28.0 : 16.0),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1280),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AdminPageHeader(
                title: 'College student inspector',
                subtitle:
                    'Inspect enrollment, contact info, and academic details, or permanently remove an account.',
                trailing: Text(
                  '${searchResults.length} students',
                  style: AdminTheme.mono(color: AdminTheme.mute, fontSize: 12),
                ),
              ),
              const SizedBox(height: 18),

              // Search
              TextField(
                controller: _searchController,
                onChanged: (_) => setState(() {}),
                style: AdminTheme.sans(color: AdminTheme.ink, fontSize: 14),
                decoration: InputDecoration(
                  hintText:
                      'Search name, email, MIT ID, mobile number, or branch...',
                  prefixIcon: const Icon(
                    Icons.search_rounded,
                    color: AdminTheme.mute,
                    size: 18,
                  ),
                  suffixIcon: _searchController.text.isNotEmpty
                      ? IconButton(
                          icon: const Icon(
                            Icons.clear_rounded,
                            color: AdminTheme.mute,
                            size: 18,
                          ),
                          onPressed: () =>
                              setState(() => _searchController.clear()),
                        )
                      : null,
                ),
              ),
              const SizedBox(height: 16),

              Expanded(
                child: isDesktop
                    ? Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 4,
                            child: _buildStudentListPanel(searchResults),
                          ),
                          const SizedBox(width: 20),
                          Expanded(
                            flex: 5,
                            child: _selectedStudent != null
                                ? SingleChildScrollView(
                                    child: _buildInspectorCard(
                                      _selectedStudent!,
                                    ),
                                  )
                                : const AdminEmptyState(
                                    icon: Icons.badge_outlined,
                                    title: 'Select a student to inspect',
                                    subtitle:
                                        'Choose any student from the list to view full profile details or remove the account.',
                                  ),
                          ),
                        ],
                      )
                    : SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if (_selectedStudent != null) ...[
                              _buildInspectorCard(_selectedStudent!),
                              const SizedBox(height: 16),
                            ],
                            SizedBox(
                              height: 420,
                              child: _buildStudentListPanel(searchResults),
                            ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStudentListPanel(List<AdminUserModel> searchResults) {
    return Container(
      decoration: BoxDecoration(
        color: AdminTheme.canvasSoft,
        borderRadius: BorderRadius.circular(AdminTheme.radiusCard),
        border: Border.all(color: AdminTheme.hairline),
      ),
      child: searchResults.isEmpty
          ? Center(
              child: Text(
                'No matching students found',
                style: AdminTheme.sans(color: AdminTheme.mute, fontSize: 13),
              ),
            )
          : ListView.separated(
              padding: EdgeInsets.zero,
              itemCount: searchResults.length,
              separatorBuilder: (_, _) => const Divider(
                height: 1,
                color: AdminTheme.hairline,
              ),
              itemBuilder: (context, index) {
                final student = searchResults[index];
                final isSelected = _selectedStudent?.id == student.id;

                return Material(
                  color: isSelected
                      ? AdminTheme.canvasRaised
                      : Colors.transparent,
                  child: InkWell(
                    onTap: () => setState(() => _selectedStudent = student),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 10),
                      child: Row(
                        children: [
                          // 3px cobalt active indicator matching sidebar
                          AnimatedContainer(
                            duration: const Duration(milliseconds: 140),
                            width: 3,
                            height: isSelected ? 42 : 0,
                            margin: const EdgeInsets.only(right: 11),
                            decoration: BoxDecoration(
                              color: AdminTheme.primary,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          CircleAvatar(
                            radius: 16,
                            backgroundColor: isSelected
                                ? AdminTheme.primary
                                : AdminTheme.canvas,
                            child: Text(
                              student.fullName.isNotEmpty
                                  ? student.fullName[0].toUpperCase()
                                  : 'S',
                              style: AdminTheme.sans(
                                color: AdminTheme.ink,
                                fontWeight: FontWeight.w600,
                                fontSize: 12,
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Flexible(
                                      child: Text(
                                        student.fullName,
                                        style: AdminTheme.sans(
                                          fontWeight: isSelected
                                              ? FontWeight.w600
                                              : FontWeight.w500,
                                          color: AdminTheme.ink,
                                          fontSize: 13.5,
                                        ),
                                        overflow: TextOverflow.ellipsis,
                                        maxLines: 1,
                                      ),
                                    ),
                                    if (student.isVerifiedStudent) ...[
                                      const SizedBox(width: 4),
                                      const Icon(
                                        Icons.verified_rounded,
                                        color: AdminTheme.link,
                                        size: 13,
                                      ),
                                    ],
                                  ],
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  student.email,
                                  style: AdminTheme.mono(
                                    color: AdminTheme.body,
                                    fontSize: 11,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '${student.studentId ?? 'No ID'} · ${student.branch ?? 'General'}',
                                  style: AdminTheme.mono(
                                    color: AdminTheme.mute,
                                    fontSize: 10.5,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                  maxLines: 1,
                                ),
                              ],
                            ),
                          ),
                          const Padding(
                            padding: EdgeInsets.only(right: 12),
                            child: Icon(
                              Icons.chevron_right_rounded,
                              color: AdminTheme.mute,
                              size: 18,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
    );
  }

  Widget _buildInspectorCard(AdminUserModel student) {
    final roleColor = _roleColor(student.role);
    final isWide = MediaQuery.of(context).size.width >= 560;

    final fields = [
      _MetaField(
        label: 'Email address',
        value: student.email.isNotEmpty ? student.email : 'Not provided',
        mono: true,
        fullWidth: true,
      ),
      _MetaField(
        label: 'MIT ID / Roll No',
        value: student.studentId ?? 'Not provided',
        mono: true,
      ),
      _MetaField(
        label: 'Mobile number',
        value: student.mobileNumber ?? 'Not provided',
        mono: true,
      ),
      _MetaField(
        label: 'Branch / Department',
        value: student.branch ?? 'Unassigned',
      ),
      _MetaField(
        label: 'Academic year',
        value: student.year ?? 'N/A',
      ),
    ];

    return AdminSurfaceCard(
      color: AdminTheme.canvasCard,
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Profile Header
          Padding(
            padding: const EdgeInsets.all(22),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 26,
                  backgroundColor: AdminTheme.canvasRaised,
                  child: Text(
                    student.fullName.isNotEmpty
                        ? student.fullName[0].toUpperCase()
                        : 'S',
                    style: AdminTheme.sans(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: AdminTheme.ink,
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Flexible(
                            child: Text(
                              student.fullName,
                              style: AdminTheme.sans(
                                fontSize: 18,
                                fontWeight: FontWeight.w600,
                                color: AdminTheme.ink,
                              ),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                          ),
                          if (student.isVerifiedStudent) ...[
                            const SizedBox(width: 6),
                            const Icon(
                              Icons.verified_rounded,
                              color: AdminTheme.link,
                              size: 16,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        student.email,
                        style: AdminTheme.mono(
                          color: AdminTheme.mute,
                          fontSize: 12,
                        ),
                        overflow: TextOverflow.ellipsis,
                        maxLines: 1,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                AdminStatusBadge(
                  label: student.isBanned ? 'Banned' : 'Active',
                  color: student.isBanned
                      ? AdminTheme.statusDanger
                      : AdminTheme.statusOnline,
                  dot: true,
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: AdminTheme.hairline),

          // Metadata Grid
          Padding(
            padding: const EdgeInsets.all(22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                LayoutBuilder(
                  builder: (context, constraints) {
                    final cols = isWide ? 2 : 1;
                    const gap = 12.0;
                    final tileW =
                        (constraints.maxWidth - gap * (cols - 1)) / cols;
                    return Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (final f in fields)
                          SizedBox(
                            width: f.fullWidth ? constraints.maxWidth : tileW,
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: AdminTheme.canvas,
                                borderRadius: BorderRadius.circular(
                                  AdminTheme.radiusButton,
                                ),
                                border: Border.all(color: AdminTheme.hairline),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    f.label,
                                    style: AdminTheme.sans(
                                      fontSize: 11,
                                      color: AdminTheme.mute,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    f.value,
                                    style: f.mono
                                        ? AdminTheme.mono(
                                            fontSize: 13,
                                            color: AdminTheme.ink,
                                            fontWeight: FontWeight.w500,
                                          )
                                        : AdminTheme.sans(
                                            fontSize: 13.5,
                                            color: AdminTheme.ink,
                                            fontWeight: FontWeight.w500,
                                          ),
                                    overflow: TextOverflow.ellipsis,
                                    maxLines: 2,
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                    );
                  },
                ),
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    AdminStatusBadge(
                      label: 'Role: ${_formatRoleName(student.role)}',
                      color: roleColor,
                    ),
                    AdminStatusBadge(
                      label: student.isVerifiedStudent
                          ? 'Verified student'
                          : 'Unverified',
                      color: student.isVerifiedStudent
                          ? AdminTheme.link
                          : AdminTheme.mute,
                      icon: student.isVerifiedStudent
                          ? Icons.verified_outlined
                          : Icons.help_outline_rounded,
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Danger Zone Footer (replaces Remove Verification)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
            decoration: const BoxDecoration(
              color: AdminTheme.canvasSoft,
              borderRadius: BorderRadius.vertical(
                bottom: Radius.circular(AdminTheme.radiusCard - 1),
              ),
              border: Border(top: BorderSide(color: AdminTheme.hairline)),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final dangerText = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Danger zone',
                      style: AdminTheme.sans(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AdminTheme.ink,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Permanently erase this user profile and remove them from the directory.',
                      style: AdminTheme.sans(
                        fontSize: 12,
                        color: AdminTheme.mute,
                      ),
                    ),
                  ],
                );
                final deleteButton = Material(
                  color: Colors.transparent,
                  child: InkWell(
                    onTap: () => _showDeleteUserDialog(context, student),
                    borderRadius:
                        BorderRadius.circular(AdminTheme.radiusButton),
                    child: Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                      decoration: BoxDecoration(
                        color: AdminTheme.statusDanger.withValues(alpha: 0.14),
                        borderRadius:
                            BorderRadius.circular(AdminTheme.radiusButton),
                        border: Border.all(
                          color:
                              AdminTheme.statusDanger.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.delete_forever_rounded,
                            size: 16,
                            color: AdminTheme.statusDanger,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Permanently remove user',
                            style: AdminTheme.sans(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: AdminTheme.statusDanger,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );

                if (constraints.maxWidth >= 460) {
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: dangerText),
                      const SizedBox(width: 16),
                      deleteButton,
                    ],
                  );
                }

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    dangerText,
                    const SizedBox(height: 12),
                    deleteButton,
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _MetaField {
  final String label;
  final String value;
  final bool mono;
  final bool fullWidth;

  const _MetaField({
    required this.label,
    required this.value,
    this.mono = false,
    this.fullWidth = false,
  });
}
