import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';

import '../models/role_request_model.dart';
import '../services/admin_supabase_service.dart';
import '../theme/admin_theme.dart';
import '../widgets/admin_components.dart';

class RoleRequestsScreen extends StatefulWidget {
  const RoleRequestsScreen({super.key});

  @override
  State<RoleRequestsScreen> createState() => _RoleRequestsScreenState();
}

class _RoleRequestsScreenState extends State<RoleRequestsScreen> {
  String _selectedFilter = 'pending';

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
      default:
        if (roleKey.isEmpty) return 'Student';
        return roleKey[0].toUpperCase() + roleKey.substring(1);
    }
  }

  Color _statusColor(String status) {
    switch (status) {
      case 'approved':
        return AdminTheme.statusOnline;
      case 'rejected':
        return AdminTheme.statusDanger;
      default:
        return AdminTheme.statusPending;
    }
  }

  void _showReviewDialog(
    BuildContext context,
    RoleRequestModel req,
    bool approve,
  ) {
    final noteController = TextEditingController(
      text: approve ? 'Role approved by Admin.' : 'Role request rejected.',
    );

    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          approve ? 'Approve role application' : 'Reject role application',
          style: AdminTheme.sans(
            fontSize: 18,
            fontWeight: FontWeight.w600,
            color: AdminTheme.ink,
          ),
        ),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                req.userName,
                style: AdminTheme.sans(
                  color: AdminTheme.ink,
                  fontWeight: FontWeight.w500,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                req.userEmail,
                style: AdminTheme.mono(color: AdminTheme.mute, fontSize: 11),
              ),
              const SizedBox(height: 10),
              AdminStatusBadge(
                label: 'Target role: ${_formatRoleName(req.requestedRole)}',
                color: AdminTheme.link,
              ),
              const SizedBox(height: 16),
              TextField(
                controller: noteController,
                style: AdminTheme.sans(color: AdminTheme.ink, fontSize: 14),
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Review note / reason',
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
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: approve
                  ? AdminTheme.successMuted
                  : AdminTheme.statusDanger,
              foregroundColor: AdminTheme.onPrimary,
            ),
            onPressed: () async {
              Navigator.pop(ctx);
              final service =
                  Provider.of<AdminSupabaseService>(context, listen: false);
              final success = await service.reviewRoleRequest(
                requestId: req.id,
                userId: req.userId,
                targetRole: req.requestedRole.toLowerCase(),
                approve: approve,
                note: noteController.text,
              );

              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      success
                          ? 'Role request updated successfully.'
                          : 'Failed to update role request.',
                    ),
                    backgroundColor: success
                        ? AdminTheme.statusOnline
                        : AdminTheme.statusDanger,
                  ),
                );
              }
            },
            child: Text(approve ? 'Confirm approve' : 'Confirm reject'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final service = Provider.of<AdminSupabaseService>(context);
    final isDesktop = MediaQuery.of(context).size.width >= 900;

    final pendingCount =
        service.roleRequests.where((r) => r.status == 'pending').length;
    final approvedCount =
        service.roleRequests.where((r) => r.status == 'approved').length;
    final rejectedCount =
        service.roleRequests.where((r) => r.status == 'rejected').length;

    final filtered = service.roleRequests.where((r) {
      if (_selectedFilter == 'all') return true;
      return r.status == _selectedFilter;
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
                title: 'Role applications',
                subtitle:
                    'Review student requests for Host or Faculty privileges and send instant decisions.',
                trailing: _buildSegmentedTabs(
                  pendingCount: pendingCount,
                  approvedCount: approvedCount,
                  rejectedCount: rejectedCount,
                  allCount: service.roleRequests.length,
                ),
              ),
              const SizedBox(height: 20),

              Expanded(
                child: filtered.isEmpty
                    ? AdminEmptyState(
                        icon: Icons.assignment_turned_in_outlined,
                        title: _selectedFilter == 'pending'
                            ? 'All caught up'
                            : 'No $_selectedFilter role requests',
                        subtitle: _selectedFilter == 'pending'
                            ? 'There are no pending role applications waiting for review.'
                            : 'Switch tabs above to inspect other applications.',
                      )
                    : ListView.separated(
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, index) =>
                            _buildRequestCard(filtered[index], isDesktop),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSegmentedTabs({
    required int pendingCount,
    required int approvedCount,
    required int rejectedCount,
    required int allCount,
  }) {
    final items = [
      ('pending', 'Pending ($pendingCount)'),
      ('approved', 'Approved ($approvedCount)'),
      ('rejected', 'Rejected ($rejectedCount)'),
      ('all', 'All ($allCount)'),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Container(
        padding: const EdgeInsets.all(3),
        decoration: BoxDecoration(
          color: AdminTheme.canvasSoft,
          borderRadius: BorderRadius.circular(AdminTheme.radiusButton),
          border: Border.all(color: AdminTheme.hairline),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (key, label) in items)
              GestureDetector(
                onTap: () => setState(() => _selectedFilter = key),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: _selectedFilter == key
                        ? AdminTheme.canvasRaised
                        : Colors.transparent,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    label,
                    style: AdminTheme.sans(
                      fontSize: 12,
                      fontWeight: _selectedFilter == key
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: _selectedFilter == key
                          ? AdminTheme.ink
                          : AdminTheme.mute,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildRequestCard(RoleRequestModel req, bool isDesktop) {
    final sColor = _statusColor(req.status);
    final isPending = req.status == 'pending';

    return AdminSurfaceCard(
      color: AdminTheme.canvasCard,
      padding: EdgeInsets.all(isDesktop ? 20 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              CircleAvatar(
                radius: 19,
                backgroundColor: AdminTheme.canvasRaised,
                child: Text(
                  req.userName.isNotEmpty
                      ? req.userName[0].toUpperCase()
                      : 'A',
                  style: AdminTheme.sans(
                    color: AdminTheme.ink,
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      req.userName,
                      style: AdminTheme.sans(
                        fontWeight: FontWeight.w600,
                        color: AdminTheme.ink,
                        fontSize: 15,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                    const SizedBox(height: 1),
                    Text(
                      req.userEmail,
                      style: AdminTheme.mono(
                        color: AdminTheme.mute,
                        fontSize: 11.5,
                      ),
                      overflow: TextOverflow.ellipsis,
                      maxLines: 1,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  AdminStatusBadge(
                    label: _formatRoleName(req.requestedRole),
                    color: AdminTheme.link,
                  ),
                  AdminStatusBadge(
                    label: req.status[0].toUpperCase() +
                        req.status.substring(1),
                    color: sColor,
                    dot: isPending,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AdminTheme.canvas,
              borderRadius: BorderRadius.circular(AdminTheme.radiusButton),
              border: Border.all(color: AdminTheme.hairline),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'REASON / NOTES',
                  style: AdminTheme.sans(
                    color: AdminTheme.mute,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.6,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  req.reason.trim().isEmpty
                      ? 'No additional notes provided.'
                      : req.reason,
                  style: AdminTheme.sans(
                    color: AdminTheme.body,
                    fontSize: 13.5,
                    height: 1.45,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 10,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.schedule_rounded,
                    size: 14,
                    color: AdminTheme.mute,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    DateFormat('MMM dd, yyyy · hh:mm a').format(req.createdAt),
                    style: AdminTheme.mono(
                      color: AdminTheme.mute,
                      fontSize: 11.5,
                    ),
                  ),
                ],
              ),
              if (isPending)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _actionPill(
                      label: 'Reject',
                      icon: Icons.close_rounded,
                      color: AdminTheme.statusDanger,
                      onTap: () => _showReviewDialog(context, req, false),
                    ),
                    const SizedBox(width: 8),
                    _actionPill(
                      label: 'Approve',
                      icon: Icons.check_rounded,
                      color: AdminTheme.statusOnline,
                      onTap: () => _showReviewDialog(context, req, true),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _actionPill({
    required String label,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(AdminTheme.radiusButton),
        child: Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(AdminTheme.radiusButton),
            border: Border.all(color: color.withValues(alpha: 0.4)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: color),
              const SizedBox(width: 5),
              Text(
                label,
                style: AdminTheme.sans(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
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
