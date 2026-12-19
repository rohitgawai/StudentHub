import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../models/admin_user_model.dart';
import '../services/admin_supabase_service.dart';
import '../theme/admin_theme.dart';
import '../widgets/admin_components.dart';

class UserDirectoryScreen extends StatefulWidget {
  const UserDirectoryScreen({super.key});

  @override
  State<UserDirectoryScreen> createState() => _UserDirectoryScreenState();
}

class _UserDirectoryScreenState extends State<UserDirectoryScreen> {
  String _search = '';
  String _roleFilter = 'all';

  bool _isSpecialRole(String role) {
    final r = role.toLowerCase();
    return r == 'host' || r == 'eventhost' || r == 'event_host' || r == 'faculty';
  }

  String _normalizedRole(String role) {
    final r = role.toLowerCase();
    if (r == 'eventhost' || r == 'event_host' || r == 'host') return 'host';
    if (r == 'faculty') return 'faculty';
    return 'student';
  }

  String _formatRoleName(String roleKey) {
    switch (roleKey.toLowerCase()) {
      case 'student':
        return 'Student';
      case 'host':
      case 'eventhost':
      case 'event_host':
        return 'Host';
      case 'faculty':
        return 'Faculty';
      case 'banned':
        return 'Banned';
      default:
        if (roleKey.isEmpty) return 'Student';
        return roleKey[0].toUpperCase() + roleKey.substring(1);
    }
  }

  Color _roleColor(String role) {
    switch (_normalizedRole(role)) {
      case 'faculty':
        return AdminTheme.purpleAccent;
      case 'host':
        return AdminTheme.link;
      default:
        return AdminTheme.mute;
    }
  }

  void _handleRoleSelection(
    BuildContext context,
    AdminUserModel user,
    String newRole,
  ) {
    final current = _normalizedRole(user.role);
    if (newRole == current) return;

    // Downgrading Host/Faculty -> Student sends the official role-removal notice.
    if (newRole == 'student' && _isSpecialRole(user.role)) {
      _showRemoveRoleDialog(context, user);
      return;
    }

    final service = Provider.of<AdminSupabaseService>(context, listen: false);
    final messenger = ScaffoldMessenger.of(context);
    service.updateUserRole(user.id, newRole).then((_) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            '${user.fullName} updated to ${_formatRoleName(newRole)}.',
          ),
        ),
      );
    });
  }

  void _showRemoveRoleDialog(BuildContext context, AdminUserModel user) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Confirm role removal',
          style: AdminTheme.sans(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: AdminTheme.statusPending,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Revert ${user.fullName} (${user.email}) from ${_formatRoleName(user.role)} back to standard Student status?',
              style: AdminTheme.sans(color: AdminTheme.ink, fontSize: 14),
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AdminTheme.primary.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AdminTheme.radiusButton),
                border: Border.all(
                  color: AdminTheme.primary.withValues(alpha: 0.35),
                ),
              ),
              child: Text(
                'A push & in-app notification will be sent: "Your role has been removed, you can contact if you have any query." They can re-apply anytime.',
                style: AdminTheme.sans(color: AdminTheme.link, fontSize: 12),
              ),
            ),
          ],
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
              final success = await service.removeUserRoleWithNotice(
                user.id,
                user.fullName,
              );
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      success
                          ? 'Role removed and notification sent to ${user.fullName}.'
                          : 'Failed to remove role.',
                    ),
                    backgroundColor: success
                        ? AdminTheme.statusOnline
                        : AdminTheme.statusDanger,
                  ),
                );
              }
            },
            icon: const Icon(Icons.remove_moderator_outlined, size: 16),
            label: const Text('Remove role'),
          ),
        ],
      ),
    );
  }

  void _showResetPasswordDialog(BuildContext context, AdminUserModel user) {
    final passwordCtrl = TextEditingController(text: '123456');
    bool clearMode = false;
    bool isSubmitting = false;
    String errorMsg = '';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Row(
            children: [
              const Icon(
                Icons.lock_reset_rounded,
                color: AdminTheme.statusPending,
                size: 20,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Reset password',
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
            constraints: const BoxConstraints(maxWidth: 420),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  user.fullName,
                  style: AdminTheme.sans(
                    color: AdminTheme.ink,
                    fontWeight: FontWeight.w500,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${user.email} · ${user.studentId ?? 'No ID'}',
                  style: AdminTheme.mono(color: AdminTheme.mute, fontSize: 11),
                ),
                const SizedBox(height: 16),
                RadioGroup<bool>(
                  groupValue: clearMode,
                  onChanged: (val) {
                    if (val != null) {
                      setDialogState(() {
                        clearMode = val;
                        errorMsg = '';
                      });
                    }
                  },
                  child: Column(
                    children: [
                      _modeOption(
                        selected: !clearMode,
                        value: false,
                        title: 'Set a temporary password',
                        subtitle:
                            'Replaces the password immediately (share with student).',
                        onTap: () => setDialogState(() {
                          clearMode = false;
                          errorMsg = '';
                        }),
                      ),
                      if (!clearMode) ...[
                        const SizedBox(height: 8),
                        TextField(
                          controller: passwordCtrl,
                          style: AdminTheme.mono(
                            color: AdminTheme.ink,
                            fontSize: 14,
                          ),
                          decoration: const InputDecoration(
                            labelText: 'New temporary password',
                            hintText: 'Min 6 characters',
                            prefixIcon: Icon(
                              Icons.password_rounded,
                              color: AdminTheme.mute,
                              size: 18,
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 10),
                      _modeOption(
                        selected: clearMode,
                        value: true,
                        title: 'Clear password (student sets new)',
                        subtitle:
                            'Wipes saved password so student creates one on next login.',
                        onTap: () => setDialogState(() {
                          clearMode = true;
                          errorMsg = '';
                        }),
                      ),
                    ],
                  ),
                ),
                if (errorMsg.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Text(
                    errorMsg,
                    style: AdminTheme.sans(
                      color: AdminTheme.statusDanger,
                      fontSize: 12,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: isSubmitting ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: isSubmitting
                  ? null
                  : () async {
                      final newPass = passwordCtrl.text.trim();
                      if (!clearMode && newPass.length < 6) {
                        setDialogState(
                          () => errorMsg =
                              'Password must be at least 6 characters.',
                        );
                        return;
                      }
                      setDialogState(() {
                        isSubmitting = true;
                        errorMsg = '';
                      });
                      final service = Provider.of<AdminSupabaseService>(
                        context,
                        listen: false,
                      );
                      final res = await service.adminResetUserPassword(
                        email: user.email,
                        userId: user.id,
                        newPassword: clearMode ? null : newPass,
                        clearPassword: clearMode,
                      );
                      if (ctx.mounted) Navigator.pop(ctx);
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              res.success
                                  ? (clearMode
                                      ? 'Password cleared. Student will set a new one on login.'
                                      : 'Password reset to: $newPass')
                                  : 'Error: ${res.message}',
                            ),
                            backgroundColor: res.success
                                ? AdminTheme.statusOnline
                                : AdminTheme.statusDanger,
                          ),
                        );
                      }
                    },
              child: isSubmitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AdminTheme.onPrimary,
                      ),
                    )
                  : const Text('Confirm reset'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _modeOption({
    required bool selected,
    required bool value,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AdminTheme.radiusButton),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AdminTheme.canvasRaised : AdminTheme.canvas,
          borderRadius: BorderRadius.circular(AdminTheme.radiusButton),
          border: Border.all(
            color: selected ? AdminTheme.primary : AdminTheme.hairline,
          ),
        ),
        child: Row(
          children: [
            Radio<bool>(
              value: value,
              activeColor: AdminTheme.primary,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: AdminTheme.sans(
                      color: AdminTheme.ink,
                      fontWeight: FontWeight.w500,
                      fontSize: 13,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: AdminTheme.sans(
                      color: AdminTheme.mute,
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = Provider.of<AdminSupabaseService>(context);
    final width = MediaQuery.of(context).size.width;
    final isDesktop = width >= 900;

    final allActive = service.allUsers;
    final specialCount = allActive.where((u) => _isSpecialRole(u.role)).length;

    final filtered = allActive.where((u) {
      final r = u.role.toLowerCase();
      final matchesRole = switch (_roleFilter) {
        'special' => _isSpecialRole(r),
        'student' => r == 'student' || r.isEmpty,
        'host' => r == 'host' || r == 'eventhost' || r == 'event_host',
        'faculty' => r == 'faculty',
        'banned' => u.isBanned,
        _ => true,
      };
      if (!matchesRole) return false;
      if (_search.isEmpty) return true;
      final q = _search.toLowerCase();
      return u.fullName.toLowerCase().contains(q) ||
          u.email.toLowerCase().contains(q) ||
          (u.studentId?.toLowerCase().contains(q) ?? false);
    }).toList();

    final filterChips = [
      ('all', 'All (${allActive.length})'),
      ('special', 'Special roles ($specialCount)'),
      ('student', 'Students'),
      ('host', 'Hosts'),
      ('faculty', 'Faculty'),
      ('banned', 'Banned'),
    ];

    return Padding(
      padding: EdgeInsets.all(isDesktop ? 28.0 : 16.0),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1280),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              AdminPageHeader(
                title: 'User directory & roles',
                subtitle:
                    'Click any role badge to change permissions. Permanent deletion lives in Student lookup.',
                trailing: Text(
                  '${filtered.length} shown',
                  style: AdminTheme.mono(color: AdminTheme.mute, fontSize: 12),
                ),
              ),
              const SizedBox(height: 18),

              // Search
              TextField(
                onChanged: (val) => setState(() => _search = val),
                style: AdminTheme.sans(color: AdminTheme.ink, fontSize: 14),
                decoration: const InputDecoration(
                  hintText: 'Filter by name, email, or student ID...',
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: AdminTheme.mute,
                    size: 18,
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Filter Chips
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    for (final (key, label) in filterChips)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(label),
                          selected: _roleFilter == key,
                          onSelected: (_) => setState(() => _roleFilter = key),
                          showCheckmark: false,
                          selectedColor:
                              AdminTheme.primary.withValues(alpha: 0.18),
                          side: BorderSide(
                            color: _roleFilter == key
                                ? AdminTheme.primary.withValues(alpha: 0.5)
                                : AdminTheme.hairline,
                          ),
                          labelStyle: AdminTheme.sans(
                            fontSize: 12,
                            fontWeight: _roleFilter == key
                                ? FontWeight.w500
                                : FontWeight.w400,
                            color: _roleFilter == key
                                ? AdminTheme.ink
                                : AdminTheme.mute,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // Table Card
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: AdminTheme.canvasCard,
                    borderRadius: BorderRadius.circular(AdminTheme.radiusCard),
                    border: Border.all(color: AdminTheme.hairline),
                  ),
                  child: Column(
                    children: [
                      if (isDesktop)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 18,
                            vertical: 10,
                          ),
                          decoration: const BoxDecoration(
                            color: AdminTheme.canvasSoft,
                            borderRadius: BorderRadius.vertical(
                              top: Radius.circular(AdminTheme.radiusCard - 1),
                            ),
                            border: Border(
                              bottom: BorderSide(color: AdminTheme.hairline),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  'USER',
                                  style: AdminTheme.sans(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: AdminTheme.mute,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 128,
                                child: Text(
                                  'ROLE',
                                  style: AdminTheme.sans(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: AdminTheme.mute,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 204,
                                child: Text(
                                  'ACTIONS',
                                  textAlign: TextAlign.right,
                                  style: AdminTheme.sans(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: AdminTheme.mute,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      Expanded(
                        child: filtered.isEmpty
                            ? Center(
                                child: Text(
                                  _roleFilter == 'special'
                                      ? 'No users currently hold special roles'
                                      : 'No users found',
                                  style: AdminTheme.sans(
                                    color: AdminTheme.mute,
                                    fontSize: 14,
                                  ),
                                ),
                              )
                            : ListView.separated(
                                padding: EdgeInsets.zero,
                                itemCount: filtered.length,
                                separatorBuilder: (_, _) => const Divider(
                                  height: 1,
                                  color: AdminTheme.hairline,
                                ),
                                itemBuilder: (ctx, index) {
                                  final user = filtered[index];
                                  return isDesktop
                                      ? _buildDesktopRow(user, service)
                                      : _buildMobileRow(user, service);
                                },
                              ),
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

  Widget _buildDesktopRow(AdminUserModel user, AdminSupabaseService service) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: Row(
        children: [
          _buildAvatar(user),
          const SizedBox(width: 12),
          Expanded(child: _buildIdentity(user)),
          const SizedBox(width: 12),
          SizedBox(
            width: 128,
            child: Align(
              alignment: Alignment.centerLeft,
              child: _buildRoleDropdown(user),
            ),
          ),
          SizedBox(
            width: 204,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                _buildResetPwButton(user),
                const SizedBox(width: 8),
                _buildBanButton(user, service),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMobileRow(AdminUserModel user, AdminSupabaseService service) {
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _buildAvatar(user, radius: 17),
              const SizedBox(width: 10),
              Expanded(child: _buildIdentity(user)),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _buildRoleDropdown(user),
              _buildResetPwButton(user),
              _buildBanButton(user, service),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAvatar(AdminUserModel user, {double radius = 18}) {
    return CircleAvatar(
      radius: radius,
      backgroundColor: AdminTheme.canvasRaised,
      child: Text(
        user.fullName.isNotEmpty ? user.fullName[0].toUpperCase() : 'U',
        style: AdminTheme.sans(
          color: AdminTheme.ink,
          fontWeight: FontWeight.w600,
          fontSize: 13,
        ),
      ),
    );
  }

  Widget _buildIdentity(AdminUserModel user) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Flexible(
              child: Text(
                user.fullName,
                style: AdminTheme.sans(
                  fontWeight: FontWeight.w500,
                  color: AdminTheme.ink,
                  fontSize: 14,
                ),
                overflow: TextOverflow.ellipsis,
                maxLines: 1,
              ),
            ),
            if (user.isVerifiedStudent) ...[
              const SizedBox(width: 5),
              const Icon(
                Icons.verified_rounded,
                color: AdminTheme.link,
                size: 14,
              ),
            ],
            if (user.isBanned) ...[
              const SizedBox(width: 8),
              const AdminStatusBadge(
                label: 'Banned',
                color: AdminTheme.statusDanger,
                dot: true,
              ),
            ],
          ],
        ),
        const SizedBox(height: 2),
        Text(
          '${user.email} · ${user.studentId ?? 'No ID'}',
          style: AdminTheme.mono(color: AdminTheme.mute, fontSize: 11),
          overflow: TextOverflow.ellipsis,
          maxLines: 1,
        ),
      ],
    );
  }

  /// Inline role pill that opens a dropdown menu on click.
  Widget _buildRoleDropdown(AdminUserModel user) {
    final current = _normalizedRole(user.role);
    final color = _roleColor(current);

    return PopupMenuButton<String>(
      tooltip: 'Change role',
      color: AdminTheme.canvasOverlay,
      offset: const Offset(0, 34),
      onSelected: (value) => _handleRoleSelection(context, user, value),
      itemBuilder: (ctx) => [
        _roleMenuItem('student', 'Student', current),
        _roleMenuItem('host', 'Host (Event Host)', current),
        _roleMenuItem('faculty', 'Faculty', current),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(AdminTheme.radiusButton),
          border: Border.all(color: color.withValues(alpha: 0.35)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              _formatRoleName(current),
              style: AdminTheme.sans(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: current == 'student' ? AdminTheme.body : color,
              ),
            ),
            const SizedBox(width: 4),
            Icon(
              Icons.keyboard_arrow_down_rounded,
              size: 15,
              color: current == 'student' ? AdminTheme.mute : color,
            ),
          ],
        ),
      ),
    );
  }

  PopupMenuItem<String> _roleMenuItem(
    String value,
    String label,
    String current,
  ) {
    final selected = value == current;
    return PopupMenuItem<String>(
      value: value,
      height: 36,
      child: Row(
        children: [
          SizedBox(
            width: 20,
            child: selected
                ? const Icon(
                    Icons.check_rounded,
                    size: 16,
                    color: AdminTheme.link,
                  )
                : null,
          ),
          Text(
            label,
            style: AdminTheme.sans(
              fontSize: 13,
              fontWeight: selected ? FontWeight.w500 : FontWeight.w400,
              color: selected ? AdminTheme.ink : AdminTheme.body,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildResetPwButton(AdminUserModel user) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () => _showResetPasswordDialog(context, user),
        borderRadius: BorderRadius.circular(AdminTheme.radiusButton),
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: AdminTheme.canvasRaised,
            borderRadius: BorderRadius.circular(AdminTheme.radiusButton),
            border: Border.all(color: AdminTheme.hairline),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.lock_reset_rounded,
                size: 14,
                color: AdminTheme.body,
              ),
              const SizedBox(width: 5),
              Text(
                'Reset PW',
                style: AdminTheme.sans(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  color: AdminTheme.body,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildBanButton(AdminUserModel user, AdminSupabaseService service) {
    final banned = user.isBanned;
    final color = banned ? AdminTheme.statusOnline : AdminTheme.statusDanger;

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: () async {
          final messenger = ScaffoldMessenger.of(context);
          await service.toggleBanUser(user.id, !banned);
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                banned
                    ? '${user.fullName} has been unbanned.'
                    : '${user.fullName} has been banned.',
              ),
              backgroundColor: color,
            ),
          );
        },
        borderRadius: BorderRadius.circular(AdminTheme.radiusButton),
        child: Container(
          height: 30,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(AdminTheme.radiusButton),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                banned ? Icons.lock_open_rounded : Icons.block_rounded,
                size: 13,
                color: color,
              ),
              const SizedBox(width: 5),
              Text(
                banned ? 'Unban' : 'Ban',
                style: AdminTheme.sans(
                  fontSize: 12,
                  fontWeight: FontWeight.w400,
                  color: color,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
