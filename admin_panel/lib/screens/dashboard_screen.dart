import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../theme/admin_theme.dart';
import '../widgets/admin_components.dart';
import '../services/admin_supabase_service.dart';
import '../layouts/responsive_admin_shell.dart';

class DashboardScreen extends StatelessWidget {
  final Function(AdminTab) onNavigate;

  const DashboardScreen({super.key, required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    final service = Provider.of<AdminSupabaseService>(context);
    final width = MediaQuery.of(context).size.width;
    final isDesktop = width >= 1000;
    final isMobile = width < 640;

    final pendingRoles =
        service.roleRequests.where((r) => r.status == 'pending').length;
    final pendingReports =
        service.reportedPosts.where((r) => r.status == 'pending').length;
    final pendingQueries = service.pendingQueriesCount;
    final activeUsers = service.allUsers.where((u) => !u.isDeleted).toList();
    final verifiedCount =
        activeUsers.where((u) => u.isVerifiedStudent).length;

    return SingleChildScrollView(
      padding: EdgeInsets.all(isDesktop ? 28 : 16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1280),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Atmospheric hero band (purple radial glow reserved for hero scale)
              Container(
                width: double.infinity,
                padding: EdgeInsets.symmetric(
                  horizontal: isDesktop ? 36 : 20,
                  vertical: isDesktop ? 32 : 24,
                ),
                decoration: BoxDecoration(
                  color: AdminTheme.canvas,
                  gradient: AdminTheme.heroGlowGradient,
                  borderRadius: BorderRadius.circular(AdminTheme.radiusCard),
                  border: Border.all(color: AdminTheme.hairline),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    AdminStatusBadge(
                      label: '${service.onlineUsers.length} students live now',
                      color: AdminTheme.statusOnline,
                      dot: true,
                    ),
                    const SizedBox(height: 14),
                    Text(
                      'Everything you need to run StudentHub',
                      style: AdminTheme.sans(
                        fontSize: isDesktop ? 32 : 22,
                        fontWeight: FontWeight.w600,
                        color: AdminTheme.ink,
                        height: 1.25,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 640),
                      child: Text(
                        'Monitor live activity, review role applications, moderate campus posts, and broadcast notices from one place.',
                        style: AdminTheme.sans(
                          fontSize: 15,
                          color: AdminTheme.body,
                          height: 1.5,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Wrap(
                      spacing: 12,
                      runSpacing: 10,
                      children: [
                        ElevatedButton.icon(
                          onPressed: () => onNavigate(AdminTab.broadcast),
                          icon: const Icon(Icons.campaign_outlined, size: 18),
                          label: const Text('New announcement'),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => onNavigate(AdminTab.analytics),
                          icon: const Icon(Icons.insights_outlined, size: 18),
                          label: const Text('View analytics'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),

              // KPI Grid (4-up desktop, 2-up tablet, 1-up mobile)
              LayoutBuilder(
                builder: (context, constraints) {
                  final cols = constraints.maxWidth >= 960
                      ? 4
                      : (constraints.maxWidth >= 560 ? 2 : 1);
                  const spacing = 14.0;
                  final itemWidth =
                      (constraints.maxWidth - spacing * (cols - 1)) / cols;

                  final items = [
                    _KpiSpec(
                      title: 'Online right now',
                      value: '${service.onlineUsers.length}',
                      meta: 'Live app presence',
                      linkLabel: 'Inspect sessions',
                      icon: Icons.sensors_rounded,
                      iconBg: AdminTheme.statusOnline.withValues(alpha: 0.18),
                      iconColor: AdminTheme.statusOnline,
                      onTap: () => onNavigate(AdminTab.onlineUsers),
                    ),
                    _KpiSpec(
                      title: 'Total students',
                      value: '${activeUsers.length}',
                      meta: '$verifiedCount verified',
                      linkLabel: 'Open directory',
                      icon: Icons.people_outline_rounded,
                      iconBg: AdminTheme.purpleIconBg,
                      iconColor: AdminTheme.ink,
                      onTap: () => onNavigate(AdminTab.userDirectory),
                    ),
                    _KpiSpec(
                      title: 'Pending role requests',
                      value: '$pendingRoles',
                      meta: pendingRoles > 0
                          ? 'Awaiting review'
                          : 'All caught up',
                      linkLabel: 'Review queue',
                      icon: Icons.verified_user_outlined,
                      iconBg: AdminTheme.statusPending.withValues(alpha: 0.18),
                      iconColor: AdminTheme.statusPending,
                      onTap: () => onNavigate(AdminTab.roleRequests),
                    ),
                    _KpiSpec(
                      title: 'Reported content',
                      value: '$pendingReports',
                      meta: pendingQueries > 0
                          ? '$pendingQueries open queries'
                          : 'No open queries',
                      linkLabel: 'Open moderation',
                      icon: Icons.gavel_outlined,
                      iconBg: AdminTheme.statusDanger.withValues(alpha: 0.18),
                      iconColor: AdminTheme.statusDanger,
                      onTap: () => onNavigate(AdminTab.contentModeration),
                    ),
                  ];

                  return Wrap(
                    spacing: spacing,
                    runSpacing: spacing,
                    children: [
                      for (final item in items)
                        SizedBox(
                          width: itemWidth,
                          child: _buildKpiCard(item),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 28),

              // Quick Actions + Status Snapshot
              if (isMobile) ...[
                _buildQuickActionsCard(),
                const SizedBox(height: 16),
                _buildPendingSummaryCard(
                  pendingRoles: pendingRoles,
                  pendingReports: pendingReports,
                  pendingQueries: pendingQueries,
                  adminCount: service.admins.length,
                ),
              ] else
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: _buildQuickActionsCard()),
                    const SizedBox(width: 16),
                    Expanded(
                      flex: 2,
                      child: _buildPendingSummaryCard(
                        pendingRoles: pendingRoles,
                        pendingReports: pendingReports,
                        pendingQueries: pendingQueries,
                        adminCount: service.admins.length,
                      ),
                    ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildKpiCard(_KpiSpec spec) {
    return AdminSurfaceCard(
      onTap: spec.onTap,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              AdminIconBadge(
                icon: spec.icon,
                backgroundColor: spec.iconBg,
                iconColor: spec.iconColor,
                size: 36,
                iconSize: 18,
              ),
              const Spacer(),
              const Icon(
                Icons.arrow_forward_rounded,
                size: 16,
                color: AdminTheme.mute,
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            spec.value,
            style: AdminTheme.sans(
              fontSize: 30,
              fontWeight: FontWeight.w600,
              color: AdminTheme.ink,
              height: 1.1,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            spec.title,
            style: AdminTheme.sans(
              fontSize: 14,
              fontWeight: FontWeight.w500,
              color: AdminTheme.body,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            spec.meta,
            style: AdminTheme.sans(fontSize: 12, color: AdminTheme.mute),
          ),
          const SizedBox(height: 12),
          Text(
            spec.linkLabel,
            style: AdminTheme.sans(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AdminTheme.link,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionsCard() {
    final actions = [
      (
        icon: Icons.badge_outlined,
        label: 'Student lookup',
        desc: 'Verify enrollment, branch, and account details',
        tab: AdminTab.studentLookup,
      ),
      (
        icon: Icons.people_outline_rounded,
        label: 'User directory & roles',
        desc: 'Manage student, host, and faculty permissions',
        tab: AdminTab.userDirectory,
      ),
      (
        icon: Icons.support_agent_outlined,
        label: 'Queries & direct messages',
        desc: 'Reply to student issues and send targeted alerts',
        tab: AdminTab.queries,
      ),
      (
        icon: Icons.system_update_outlined,
        label: 'App releases',
        desc: 'Upload split APKs and publish in-app updates',
        tab: AdminTab.appReleases,
      ),
    ];

    return AdminSurfaceCard(
      color: AdminTheme.canvasSoft,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Quick actions',
            style: AdminTheme.sans(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AdminTheme.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Jump directly into common administrative workflows',
            style: AdminTheme.sans(fontSize: 12, color: AdminTheme.mute),
          ),
          const SizedBox(height: 14),
          for (int i = 0; i < actions.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AdminTheme.hairline),
            InkWell(
              onTap: () => onNavigate(actions[i].tab),
              borderRadius: BorderRadius.circular(AdminTheme.radiusButton),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 4),
                child: Row(
                  children: [
                    AdminIconBadge(
                      icon: actions[i].icon,
                      backgroundColor: AdminTheme.canvasRaised,
                      iconColor: AdminTheme.link,
                      size: 34,
                      iconSize: 17,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            actions[i].label,
                            style: AdminTheme.sans(
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              color: AdminTheme.ink,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            actions[i].desc,
                            style: AdminTheme.sans(
                              fontSize: 12,
                              color: AdminTheme.mute,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(
                      Icons.chevron_right_rounded,
                      size: 18,
                      color: AdminTheme.mute,
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPendingSummaryCard({
    required int pendingRoles,
    required int pendingReports,
    required int pendingQueries,
    required int adminCount,
  }) {
    return AdminSurfaceCard(
      color: AdminTheme.canvasSoft,
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Action queue',
            style: AdminTheme.sans(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: AdminTheme.ink,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Live status across moderation and support',
            style: AdminTheme.sans(fontSize: 12, color: AdminTheme.mute),
          ),
          const SizedBox(height: 16),
          _queueRow(
            label: 'Role applications',
            count: pendingRoles,
            color: AdminTheme.statusPending,
            onTap: () => onNavigate(AdminTab.roleRequests),
          ),
          const SizedBox(height: 10),
          _queueRow(
            label: 'Reported posts',
            count: pendingReports,
            color: AdminTheme.statusDanger,
            onTap: () => onNavigate(AdminTab.contentModeration),
          ),
          const SizedBox(height: 10),
          _queueRow(
            label: 'Support queries',
            count: pendingQueries,
            color: AdminTheme.statusDanger,
            onTap: () => onNavigate(AdminTab.queries),
          ),
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 14),
            child: Divider(height: 1, color: AdminTheme.hairline),
          ),
          Row(
            children: [
              const Icon(
                Icons.shield_outlined,
                size: 16,
                color: AdminTheme.mute,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Active admin accounts',
                  style: AdminTheme.sans(fontSize: 13, color: AdminTheme.body),
                ),
              ),
              Text(
                '$adminCount',
                style: AdminTheme.mono(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AdminTheme.ink,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _queueRow({
    required String label,
    required int count,
    required Color color,
    required VoidCallback onTap,
  }) {
    final badgeColor = count > 0 ? color : AdminTheme.statusOnline;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(AdminTheme.radiusButton),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: AdminTheme.canvas,
          borderRadius: BorderRadius.circular(AdminTheme.radiusButton),
          border: Border.all(color: AdminTheme.hairline),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                label,
                style: AdminTheme.sans(fontSize: 13, color: AdminTheme.body),
              ),
            ),
            AdminStatusBadge(
              label: count > 0 ? '$count pending' : 'Clear',
              color: badgeColor,
              dot: count > 0,
            ),
          ],
        ),
      ),
    );
  }
}

class _KpiSpec {
  final String title;
  final String value;
  final String meta;
  final String linkLabel;
  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final VoidCallback onTap;

  const _KpiSpec({
    required this.title,
    required this.value,
    required this.meta,
    required this.linkLabel,
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.onTap,
  });
}
