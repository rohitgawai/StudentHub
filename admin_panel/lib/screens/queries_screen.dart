import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import 'package:url_launcher/url_launcher.dart';
import '../models/admin_user_model.dart';
import '../services/admin_supabase_service.dart';
import '../theme/admin_theme.dart';

class QueriesScreen extends StatefulWidget {
  const QueriesScreen({super.key});

  @override
  State<QueriesScreen> createState() => _QueriesScreenState();
}

class _QueriesScreenState extends State<QueriesScreen> {
  final _searchCtrl = TextEditingController();
  String _selectedType = 'ALL';
  String _selectedStatus = 'ALL';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      Provider.of<AdminSupabaseService>(context, listen: false).fetchSupportQueries();
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _launchEmail(String email, {String subject = 'StudentHub Support'}) async {
    final uri = Uri(
      scheme: 'mailto',
      path: email,
      queryParameters: {'subject': subject},
    );
    await launchUrl(uri, mode: LaunchMode.externalApplication);
  }

  void _showDirectMessageDialog(
    AdminSupabaseService service, {
    AdminUserModel? preselectedUser,
    String? queryId,
    String? prefillEmail,
    String? targetDeviceId,
    String? targetUserId,
  }) {
    AdminUserModel? targetUser = preselectedUser;
    if (targetUser == null && prefillEmail != null && prefillEmail.isNotEmpty) {
      for (final u in service.allUsers) {
        if (u.email.toLowerCase() == prefillEmail.toLowerCase()) {
          targetUser = u;
          break;
        }
      }
    }

    final userSearchCtrl = TextEditingController(text: targetUser?.email ?? prefillEmail ?? '');
    final titleCtrl = TextEditingController(
      text: queryId != null ? 'Password & Account Support' : '',
    );
    final bodyCtrl = TextEditingController();
    bool isSending = false;

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final q = userSearchCtrl.text.trim().toLowerCase();
          final matches = q.isEmpty
              ? service.allUsers.take(5).toList()
              : service.allUsers
                  .where((u) =>
                      u.fullName.toLowerCase().contains(q) ||
                      u.email.toLowerCase().contains(q) ||
                      (u.studentId ?? '').toLowerCase().contains(q))
                  .take(6)
                  .toList();

          return AlertDialog(
            backgroundColor: AdminTheme.surfaceCard,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
              side: const BorderSide(color: AdminTheme.borderDark),
            ),
            title: Text(
              queryId != null ? 'Reply to User Query' : 'Message Specific User',
              style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold),
            ),
            content: SizedBox(
              width: 460,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (targetUser != null) ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: AdminTheme.primary.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AdminTheme.primary.withValues(alpha: 0.35)),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.person, color: AdminTheme.primaryLight, size: 18),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                '${targetUser!.fullName} (${targetUser!.email})',
                                style: const TextStyle(color: Colors.white, fontSize: 13),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            if (queryId == null)
                              IconButton(
                                icon: const Icon(Icons.close, size: 16, color: AdminTheme.textMuted),
                                onPressed: () => setDialogState(() => targetUser = null),
                              ),
                          ],
                        ),
                      ),
                    ] else ...[
                      TextField(
                        controller: userSearchCtrl,
                        style: const TextStyle(color: Colors.white, fontSize: 13),
                        decoration: InputDecoration(
                          labelText: 'Select User (Name, Email, or MIT ID)',
                          labelStyle: const TextStyle(color: AdminTheme.textMuted),
                          prefixIcon: const Icon(Icons.search, color: AdminTheme.textMuted),
                          filled: true,
                          fillColor: AdminTheme.bgDark,
                          border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                        ),
                        onChanged: (_) => setDialogState(() {}),
                      ),
                      const SizedBox(height: 8),
                      ...matches.map(
                        (u) => ListTile(
                          dense: true,
                          title: Text(u.fullName, style: const TextStyle(color: Colors.white, fontSize: 13)),
                          subtitle: Text(
                            '${u.email} • ${u.studentId ?? ''}',
                            style: const TextStyle(color: AdminTheme.textMuted, fontSize: 11),
                          ),
                          onTap: () => setDialogState(() => targetUser = u),
                        ),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      controller: titleCtrl,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: InputDecoration(
                        labelText: 'Notification Title',
                        labelStyle: const TextStyle(color: AdminTheme.textMuted),
                        filled: true,
                        fillColor: AdminTheme.bgDark,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: bodyCtrl,
                      maxLines: 4,
                      style: const TextStyle(color: Colors.white, fontSize: 13),
                      decoration: InputDecoration(
                        labelText: 'Message Body',
                        labelStyle: const TextStyle(color: AdminTheme.textMuted),
                        filled: true,
                        fillColor: AdminTheme.bgDark,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              if ((targetUser?.email ?? prefillEmail ?? '').isNotEmpty)
                TextButton.icon(
                  icon: const Icon(Icons.email_outlined, size: 16),
                  label: const Text('Send Email'),
                  onPressed: () => _launchEmail(
                    targetUser?.email ?? prefillEmail!,
                    subject: titleCtrl.text.trim().isEmpty ? 'StudentHub Support' : titleCtrl.text.trim(),
                  ),
                ),
              TextButton(
                onPressed: isSending ? null : () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AdminTheme.primary,
                  foregroundColor: Colors.white,
                ),
                icon: isSending
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                      )
                    : const Icon(Icons.send_rounded, size: 16),
                label: const Text('Send In-App + Push'),
                onPressed: isSending ||
                        (targetUser == null &&
                            (targetUserId ?? '').isEmpty &&
                            (targetDeviceId ?? '').isEmpty) ||
                        titleCtrl.text.trim().isEmpty ||
                        bodyCtrl.text.trim().isEmpty
                    ? null
                    : () async {
                        setDialogState(() => isSending = true);
                        bool ok = true;
                        if (queryId != null) {
                          ok = await service.replyToSupportQuery(
                            queryId: queryId,
                            userId: targetUser?.id ?? targetUserId,
                            targetDeviceId: targetDeviceId,
                            title: titleCtrl.text.trim(),
                            body: bodyCtrl.text.trim(),
                          );
                        } else {
                          ok = await service.sendDirectUserMessage(
                            userId: targetUser?.id,
                            targetDeviceId: targetDeviceId,
                            title: titleCtrl.text.trim(),
                            body: bodyCtrl.text.trim(),
                          );
                        }
                        if (ctx.mounted) Navigator.pop(ctx);
                        if (mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                ok
                                    ? 'Message sent to ${targetUser?.fullName ?? prefillEmail ?? 'user'}'
                                    : 'No active user or device token found; saved reply only.',
                              ),
                              backgroundColor: ok ? Colors.green : AdminTheme.statusDanger,
                            ),
                          );
                        }
                      },
              ),
            ],
          );
        },
      ),
    );
  }

  void _showQuickResetPasswordDialog(
    AdminSupabaseService service, {
    required String email,
    String? userId,
    required String queryId,
  }) {
    final passCtrl = TextEditingController(text: '12345678');
    bool isSaving = false;
    String error = '';

    showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          backgroundColor: AdminTheme.surfaceCard,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: const BorderSide(color: AdminTheme.borderDark),
          ),
          title: Text(
            'Reset User Password',
            style: GoogleFonts.outfit(color: Colors.white, fontWeight: FontWeight.bold),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Account: $email',
                style: const TextStyle(color: AdminTheme.primaryLight, fontSize: 13),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: passCtrl,
                style: const TextStyle(color: Colors.white),
                decoration: InputDecoration(
                  labelText: 'New Password (min 8 chars)',
                  labelStyle: const TextStyle(color: AdminTheme.textMuted),
                  filled: true,
                  fillColor: AdminTheme.bgDark,
                  border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                ),
              ),
              if (error.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text(error, style: const TextStyle(color: AdminTheme.statusDanger, fontSize: 12)),
              ],
            ],
          ),
          actions: [
            TextButton(
              onPressed: isSaving ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: AdminTheme.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: isSaving
                  ? null
                  : () async {
                      if (passCtrl.text.length < 8) {
                        setDialogState(() => error = 'Password must be at least 8 characters.');
                        return;
                      }
                      setDialogState(() {
                        isSaving = true;
                        error = '';
                      });
                      final res = await service.adminResetUserPassword(
                        email: email,
                        userId: userId,
                        newPassword: passCtrl.text,
                      );
                      if (res.success) {
                        await service.updateSupportQueryStatus(queryId, 'resolved');
                        if (ctx.mounted) Navigator.pop(ctx);
                      } else {
                        setDialogState(() {
                          isSaving = false;
                          error = res.message;
                        });
                      }
                    },
              child: isSaving
                  ? const SizedBox(
                      width: 14,
                      height: 14,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Text('Reset & Mark Resolved'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = Provider.of<AdminSupabaseService>(context);
    final isDesktop = MediaQuery.of(context).size.width >= 900;
    final queryText = _searchCtrl.text.trim().toLowerCase();

    final filtered = service.supportQueries.where((q) {
      final type = (q['query_type']?.toString() ?? '').toLowerCase();
      final status = (q['status']?.toString() ?? '').toLowerCase();
      if (_selectedType != 'ALL' && type != _selectedType) return false;
      if (_selectedStatus != 'ALL' && status != _selectedStatus) return false;
      if (queryText.isEmpty) return true;
      return (q['email']?.toString().toLowerCase().contains(queryText) ?? false) ||
          (q['user_name']?.toString().toLowerCase().contains(queryText) ?? false) ||
          (q['student_or_employee_id']?.toString().toLowerCase().contains(queryText) ?? false) ||
          (q['message']?.toString().toLowerCase().contains(queryText) ?? false);
    }).toList();

    return Padding(
      padding: EdgeInsets.all(isDesktop ? 24 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'User Queries & Direct Messaging',
                      style: GoogleFonts.outfit(
                        fontSize: 20,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    Text(
                      'Review forgot-password requests, reply via in-app/push or email, and message any user directly.',
                      style: GoogleFonts.inter(color: AdminTheme.textMuted, fontSize: 12),
                    ),
                  ],
                ),
              ),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(
                  backgroundColor: AdminTheme.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                ),
                icon: const Icon(Icons.send_rounded, size: 18),
                label: const Text('Message Specific User'),
                onPressed: () => _showDirectMessageDialog(service),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Search + Query Type + Status Filter Bar
          Wrap(
            spacing: 12,
            runSpacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: isDesktop ? 320 : double.infinity,
                child: TextField(
                  controller: _searchCtrl,
                  style: const TextStyle(color: Colors.white, fontSize: 13),
                  decoration: InputDecoration(
                    hintText: 'Search email, name, MIT ID or message...',
                    hintStyle: const TextStyle(color: AdminTheme.textMuted, fontSize: 12),
                    prefixIcon: const Icon(Icons.search, color: AdminTheme.textMuted, size: 18),
                    filled: true,
                    fillColor: AdminTheme.surfaceCard,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: const BorderSide(color: AdminTheme.borderDark),
                    ),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ),
              DropdownButton<String>(
                value: _selectedType,
                dropdownColor: AdminTheme.surfaceCard,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                items: const [
                  DropdownMenuItem(value: 'ALL', child: Text('All Query Types')),
                  DropdownMenuItem(value: 'forgot_password', child: Text('Forgot Password')),
                  DropdownMenuItem(value: 'account_issue', child: Text('Account Issue')),
                  DropdownMenuItem(value: 'general', child: Text('General')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _selectedType = v);
                },
              ),
              DropdownButton<String>(
                value: _selectedStatus,
                dropdownColor: AdminTheme.surfaceCard,
                style: const TextStyle(color: Colors.white, fontSize: 13),
                items: const [
                  DropdownMenuItem(value: 'ALL', child: Text('All Status')),
                  DropdownMenuItem(value: 'pending', child: Text('Pending')),
                  DropdownMenuItem(value: 'resolved', child: Text('Resolved')),
                ],
                onChanged: (v) {
                  if (v != null) setState(() => _selectedStatus = v);
                },
              ),
              IconButton(
                icon: const Icon(Icons.refresh_rounded, color: AdminTheme.textMuted),
                tooltip: 'Refresh Queries',
                onPressed: () => service.fetchSupportQueries(),
              ),
            ],
          ),
          const SizedBox(height: 16),

          Expanded(
            child: filtered.isEmpty
                ? Center(
                    child: Text(
                      'No matching user queries.',
                      style: GoogleFonts.inter(color: AdminTheme.textMuted, fontSize: 14),
                    ),
                  )
                : ListView.separated(
                    itemCount: filtered.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (ctx, i) {
                      final q = filtered[i];
                      final id = q['id'].toString();
                      final email = q['email']?.toString() ?? '';
                      final userId = q['user_id']?.toString() ?? '';
                      final name = q['user_name']?.toString() ?? '';
                      final mitId = q['student_or_employee_id']?.toString() ?? '';
                      final msg = q['message']?.toString() ?? '';
                      final type = q['query_type']?.toString() ?? 'forgot_password';
                      final status = q['status']?.toString() ?? 'pending';
                      final reply = q['admin_reply']?.toString() ?? '';
                      final isPending = status == 'pending';

                      return Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: AdminTheme.surfaceCard,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isPending
                                ? AdminTheme.primary.withValues(alpha: 0.45)
                                : AdminTheme.borderDark,
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: AdminTheme.primary.withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    type.toUpperCase().replaceAll('_', ' '),
                                    style: const TextStyle(
                                      color: AdminTheme.primaryLight,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: (isPending ? Colors.orange : Colors.green)
                                        .withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                  child: Text(
                                    status.toUpperCase(),
                                    style: TextStyle(
                                      color: isPending ? Colors.orangeAccent : Colors.greenAccent,
                                      fontSize: 11,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  q['created_at']?.toString().split('T').first ?? '',
                                  style: const TextStyle(color: AdminTheme.textMuted, fontSize: 11),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              name.isNotEmpty ? '$name ($email)' : email,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                              ),
                            ),
                            if (mitId.isNotEmpty) ...[
                              const SizedBox(height: 2),
                              Text(
                                'MIT ID: $mitId',
                                style: const TextStyle(color: AdminTheme.textMuted, fontSize: 12),
                              ),
                            ],
                            const SizedBox(height: 8),
                            Text(
                              msg,
                              style: const TextStyle(color: Color(0xFFE2E8F0), fontSize: 13),
                            ),
                            if (reply.isNotEmpty) ...[
                              const SizedBox(height: 8),
                              Container(
                                width: double.infinity,
                                padding: const EdgeInsets.all(10),
                                decoration: BoxDecoration(
                                  color: AdminTheme.bgDark,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'Admin Reply: $reply',
                                  style: const TextStyle(color: AdminTheme.textMuted, fontSize: 12),
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            Wrap(
                              spacing: 8,
                              runSpacing: 8,
                              children: [
                                ElevatedButton.icon(
                                  style: ElevatedButton.styleFrom(
                                    backgroundColor: AdminTheme.primary,
                                    foregroundColor: Colors.white,
                                  ),
                                  icon: const Icon(Icons.message_rounded, size: 15),
                                  label: const Text('Send Message'),
                                  onPressed: () => _showDirectMessageDialog(
                                    service,
                                    queryId: id,
                                    prefillEmail: email,
                                    targetDeviceId: q['device_id']?.toString(),
                                    targetUserId: userId,
                                  ),
                                ),
                                OutlinedButton.icon(
                                  icon: const Icon(Icons.email_outlined, size: 15),
                                  label: const Text('Email'),
                                  onPressed: () => _launchEmail(email),
                                ),
                                if (type == 'forgot_password')
                                  OutlinedButton.icon(
                                    icon: const Icon(Icons.lock_reset_rounded, size: 15),
                                    label: const Text('Reset Password'),
                                    onPressed: () => _showQuickResetPasswordDialog(
                                      service,
                                      email: email,
                                      userId: userId.isEmpty ? null : userId,
                                      queryId: id,
                                    ),
                                  ),
                                TextButton(
                                  onPressed: () => service.updateSupportQueryStatus(
                                    id,
                                    isPending ? 'resolved' : 'pending',
                                  ),
                                  child: Text(isPending ? 'Mark Resolved' : 'Reopen'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}
