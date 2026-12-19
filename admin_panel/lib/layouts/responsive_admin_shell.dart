import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../theme/admin_theme.dart';
import '../widgets/admin_components.dart';
import '../services/admin_supabase_service.dart';
import '../services/admin_session.dart';
import '../screens/dashboard_screen.dart';
import '../screens/analytics_screen.dart';
import '../screens/online_users_screen.dart';
import '../screens/role_requests_screen.dart';
import '../screens/student_lookup_screen.dart';
import '../screens/user_directory_screen.dart';
import '../screens/admins_screen.dart';
import '../screens/content_moderation_screen.dart';
import '../screens/broadcast_screen.dart';
import '../screens/queries_screen.dart';
import '../screens/admin_releases_screen.dart';
import '../screens/admin_login_screen.dart';

enum AdminTab {
  dashboard,
  analytics,
  onlineUsers,
  roleRequests,
  studentLookup,
  userDirectory,
  admins,
  contentModeration,
  broadcast,
  queries,
  appReleases,
}

class _NavItemSpec {
  final AdminTab tab;
  final IconData icon;
  final String label;
  final int Function(AdminSupabaseService s)? badgeCount;
  final Color Function()? badgeColor;

  const _NavItemSpec({
    required this.tab,
    required this.icon,
    required this.label,
    this.badgeCount,
    this.badgeColor,
  });
}

class _NavGroupSpec {
  final String title;
  final List<_NavItemSpec> items;

  const _NavGroupSpec({required this.title, required this.items});
}

class ResponsiveAdminShell extends StatefulWidget {
  const ResponsiveAdminShell({
    super.key,
    this.adminUserId = '',
    this.adminName = 'Admin',
  });

  /// Verified server-side by the verify-admin edge function during login.
  final String adminUserId;
  final String adminName;

  @override
  State<ResponsiveAdminShell> createState() => _ResponsiveAdminShellState();
}

class _ResponsiveAdminShellState extends State<ResponsiveAdminShell> {
  AdminTab _currentTab = AdminTab.dashboard;
  bool _isCollapsed = false;

  static final List<_NavGroupSpec> _navGroups = [
    _NavGroupSpec(
      title: 'Overview',
      items: [
        const _NavItemSpec(
          tab: AdminTab.dashboard,
          icon: Icons.dashboard_outlined,
          label: 'Dashboard',
        ),
        const _NavItemSpec(
          tab: AdminTab.analytics,
          icon: Icons.insights_outlined,
          label: 'Analytics',
        ),
        _NavItemSpec(
          tab: AdminTab.onlineUsers,
          icon: Icons.sensors_rounded,
          label: 'Online users',
          badgeCount: (s) => s.onlineUsers.length,
          badgeColor: () => AdminTheme.statusOnline,
        ),
      ],
    ),
    _NavGroupSpec(
      title: 'People & Roles',
      items: [
        _NavItemSpec(
          tab: AdminTab.roleRequests,
          icon: Icons.verified_user_outlined,
          label: 'Role requests',
          badgeCount: (s) =>
              s.roleRequests.where((r) => r.status == 'pending').length,
          badgeColor: () => AdminTheme.statusPending,
        ),
        const _NavItemSpec(
          tab: AdminTab.studentLookup,
          icon: Icons.badge_outlined,
          label: 'Student lookup',
        ),
        const _NavItemSpec(
          tab: AdminTab.userDirectory,
          icon: Icons.people_outline_rounded,
          label: 'User directory',
        ),
        _NavItemSpec(
          tab: AdminTab.admins,
          icon: Icons.admin_panel_settings_outlined,
          label: 'Admins',
          badgeCount: (s) => s.admins.length,
          badgeColor: () => AdminTheme.hairlineStrong,
        ),
      ],
    ),
    _NavGroupSpec(
      title: 'Safety & Comms',
      items: [
        _NavItemSpec(
          tab: AdminTab.contentModeration,
          icon: Icons.gavel_outlined,
          label: 'Moderation',
          badgeCount: (s) =>
              s.reportedPosts.where((r) => r.status == 'pending').length,
          badgeColor: () => AdminTheme.statusDanger,
        ),
        const _NavItemSpec(
          tab: AdminTab.broadcast,
          icon: Icons.campaign_outlined,
          label: 'Broadcasts',
        ),
        _NavItemSpec(
          tab: AdminTab.queries,
          icon: Icons.support_agent_outlined,
          label: 'Queries',
          badgeCount: (s) => s.pendingQueriesCount,
          badgeColor: () => AdminTheme.statusDanger,
        ),
      ],
    ),
    const _NavGroupSpec(
      title: 'System',
      items: [
        _NavItemSpec(
          tab: AdminTab.appReleases,
          icon: Icons.system_update_outlined,
          label: 'App releases',
        ),
      ],
    ),
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final service = Provider.of<AdminSupabaseService>(context, listen: false);
      service.adminUserId = widget.adminUserId;
      service.fetchUsers();
      service.fetchAdmins();
      service.fetchRoleRequests();
      service.fetchReportedContent();
      service.fetchSupportQueries();
    });
  }

  void _logout() {
    AdminSession.clear();
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const AdminLoginScreen()),
      (route) => false,
    );
  }

  void _refreshAll(AdminSupabaseService service) {
    service.refreshOnlinePresence();
    service.fetchUsers();
    service.fetchAdmins();
    service.fetchRoleRequests();
    service.fetchReportedContent();
    service.fetchSupportQueries();
  }

  Widget _buildTabScreen() {
    switch (_currentTab) {
      case AdminTab.dashboard:
        return DashboardScreen(
          onNavigate: (tab) => setState(() => _currentTab = tab),
        );
      case AdminTab.analytics:
        return const AnalyticsScreen();
      case AdminTab.onlineUsers:
        return const OnlineUsersScreen();
      case AdminTab.roleRequests:
        return const RoleRequestsScreen();
      case AdminTab.studentLookup:
        return const StudentLookupScreen();
      case AdminTab.userDirectory:
        return const UserDirectoryScreen();
      case AdminTab.admins:
        return const AdminsScreen();
      case AdminTab.contentModeration:
        return const ContentModerationScreen();
      case AdminTab.broadcast:
        return const BroadcastScreen();
      case AdminTab.queries:
        return const QueriesScreen();
      case AdminTab.appReleases:
        return const AdminReleasesScreen();
    }
  }

  String _getTabTitle(AdminTab tab) {
    switch (tab) {
      case AdminTab.dashboard:
        return 'Dashboard overview';
      case AdminTab.analytics:
        return 'Campus analytics';
      case AdminTab.onlineUsers:
        return 'Live online users';
      case AdminTab.roleRequests:
        return 'Role applications';
      case AdminTab.studentLookup:
        return 'Student lookup';
      case AdminTab.userDirectory:
        return 'User directory';
      case AdminTab.admins:
        return 'Admin accounts';
      case AdminTab.contentModeration:
        return 'Content moderation';
      case AdminTab.broadcast:
        return 'Broadcast announcements';
      case AdminTab.queries:
        return 'Queries & direct messages';
      case AdminTab.appReleases:
        return 'App releases';
    }
  }

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;
    final isDesktop = width >= 900;
    final adminService = Provider.of<AdminSupabaseService>(context);

    return Scaffold(
      backgroundColor: AdminTheme.canvas,
      drawer: isDesktop ? null : _buildDrawer(adminService),
      body: Row(
        children: [
          if (isDesktop) _buildSidebar(adminService),
          Expanded(
            child: Column(
              children: [
                _buildTopBar(isDesktop, width < 480, adminService),
                Expanded(
                  child: AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    child: KeyedSubtree(
                      key: ValueKey(_currentTab),
                      child: _buildTabScreen(),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTopBar(
    bool isDesktop,
    bool isNarrow,
    AdminSupabaseService service,
  ) {
    return Container(
      height: 64,
      padding: EdgeInsets.symmetric(horizontal: isDesktop ? 24 : 12),
      decoration: const BoxDecoration(
        color: AdminTheme.canvas,
        border: Border(bottom: BorderSide(color: AdminTheme.hairline)),
      ),
      child: Row(
        children: [
          if (!isDesktop)
            Builder(
              builder: (ctx) => IconButton(
                icon: const Icon(Icons.menu_rounded, color: AdminTheme.ink, size: 22),
                tooltip: 'Open navigation',
                onPressed: () => Scaffold.of(ctx).openDrawer(),
              ),
            )
          else
            IconButton(
              icon: Icon(
                _isCollapsed
                    ? Icons.chevron_right_rounded
                    : Icons.menu_open_rounded,
                color: AdminTheme.mute,
                size: 20,
              ),
              tooltip: _isCollapsed ? 'Expand sidebar' : 'Collapse sidebar',
              onPressed: () => setState(() => _isCollapsed = !_isCollapsed),
            ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              _getTabTitle(_currentTab),
              style: AdminTheme.sans(
                fontSize: isDesktop ? 18 : 16,
                fontWeight: FontWeight.w600,
                color: AdminTheme.ink,
              ),
              overflow: TextOverflow.ellipsis,
              maxLines: 1,
            ),
          ),
          // Live Online Pill
          InkWell(
            onTap: () => setState(() => _currentTab = AdminTab.onlineUsers),
            borderRadius: BorderRadius.circular(AdminTheme.radiusButton),
            child: Container(
              padding: EdgeInsets.symmetric(
                horizontal: isNarrow ? 8 : 10,
                vertical: 5,
              ),
              decoration: BoxDecoration(
                color: AdminTheme.statusOnline.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(AdminTheme.radiusButton),
                border: Border.all(
                  color: AdminTheme.statusOnline.withValues(alpha: 0.35),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: AdminTheme.statusOnline,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    isNarrow
                        ? '${service.onlineUsers.length}'
                        : '${service.onlineUsers.length} online',
                    style: AdminTheme.sans(
                      color: AdminTheme.statusOnline,
                      fontWeight: FontWeight.w500,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 6),
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: AdminTheme.mute, size: 20),
            tooltip: 'Refresh data',
            onPressed: () => _refreshAll(service),
          ),
        ],
      ),
    );
  }

  Widget _buildSidebar(AdminSupabaseService service) {
    final width = _isCollapsed ? 68.0 : 248.0;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeOutCubic,
      width: width,
      decoration: const BoxDecoration(
        color: AdminTheme.canvasSoft,
        border: Border(right: BorderSide(color: AdminTheme.hairline)),
      ),
      child: Column(
        children: [
          // Brand Header
          SizedBox(
            height: 64,
            child: Padding(
              padding: EdgeInsets.symmetric(horizontal: _isCollapsed ? 14 : 18),
              child: Row(
                mainAxisAlignment: _isCollapsed
                    ? MainAxisAlignment.center
                    : MainAxisAlignment.start,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AdminTheme.radiusCard),
                    child: Image.asset(
                      'assets/images/app_logo.png',
                      width: 30,
                      height: 30,
                      fit: BoxFit.cover,
                    ),
                  ),
                  if (!_isCollapsed) ...[
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.center,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'StudentHub',
                            style: AdminTheme.sans(
                              fontSize: 15,
                              fontWeight: FontWeight.w600,
                              color: AdminTheme.ink,
                              height: 1.15,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          Text(
                            'ADMIN',
                            style: AdminTheme.sans(
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.9,
                              color: AdminTheme.link,
                              height: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          const Divider(height: 1, color: AdminTheme.hairline),

          // Grouped Nav List
          Expanded(
            child: ListView(
              padding: EdgeInsets.symmetric(
                horizontal: _isCollapsed ? 10 : 10,
                vertical: 8,
              ),
              children: [
                for (final group in _navGroups) ...[
                  if (!_isCollapsed)
                    AdminSectionLabel(group.title)
                  else
                    const SizedBox(height: 10),
                  for (final item in group.items)
                    _buildNavRow(item, service, collapsed: _isCollapsed, inDrawer: false),
                ],
              ],
            ),
          ),

          // Footer Profile Card
          const Divider(height: 1, color: AdminTheme.hairline),
          Container(
            padding: EdgeInsets.symmetric(
              horizontal: _isCollapsed ? 10 : 14,
              vertical: 12,
            ),
            color: AdminTheme.blackDeep,
            child: _isCollapsed
                ? Tooltip(
                    message: '${widget.adminName} · Sign out',
                    child: InkWell(
                      borderRadius: BorderRadius.circular(AdminTheme.radiusButton),
                      onTap: _logout,
                      child: const Center(
                        child: CircleAvatar(
                          radius: 16,
                          backgroundColor: AdminTheme.canvasRaised,
                          child: Icon(Icons.person_outline,
                              color: AdminTheme.ink, size: 18),
                        ),
                      ),
                    ),
                  )
                : Row(
                    children: [
                      const CircleAvatar(
                        radius: 16,
                        backgroundColor: AdminTheme.canvasRaised,
                        child: Icon(Icons.person_outline,
                            color: AdminTheme.ink, size: 18),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              widget.adminName.isEmpty
                                  ? 'Admin'
                                  : widget.adminName,
                              style: AdminTheme.sans(
                                fontWeight: FontWeight.w500,
                                color: AdminTheme.ink,
                                fontSize: 13,
                              ),
                              overflow: TextOverflow.ellipsis,
                              maxLines: 1,
                            ),
                            Text(
                              'Administrator',
                              style: AdminTheme.sans(
                                color: AdminTheme.mute,
                                fontSize: 11,
                              ),
                            ),
                          ],
                        ),
                      ),
                      IconButton(
                        icon: const Icon(
                          Icons.logout_rounded,
                          color: AdminTheme.mute,
                          size: 18,
                        ),
                        tooltip: 'Sign out',
                        onPressed: _logout,
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildDrawer(AdminSupabaseService service) {
    return Drawer(
      width: 272,
      backgroundColor: AdminTheme.canvasSoft,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
      child: SafeArea(
        child: Column(
          children: [
            Container(
              height: 64,
              padding: const EdgeInsets.symmetric(horizontal: 18),
              decoration: const BoxDecoration(
                color: AdminTheme.canvas,
                border: Border(bottom: BorderSide(color: AdminTheme.hairline)),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(AdminTheme.radiusCard),
                    child: Image.asset(
                      'assets/images/app_logo.png',
                      width: 30,
                      height: 30,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'StudentHub',
                          style: AdminTheme.sans(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AdminTheme.ink,
                          ),
                        ),
                        Text(
                          'ADMIN CONSOLE',
                          style: AdminTheme.sans(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            letterSpacing: 0.9,
                            color: AdminTheme.link,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close_rounded,
                        color: AdminTheme.mute, size: 20),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                children: [
                  for (final group in _navGroups) ...[
                    AdminSectionLabel(group.title),
                    for (final item in group.items)
                      _buildNavRow(item, service, collapsed: false, inDrawer: true),
                  ],
                ],
              ),
            ),
            const Divider(height: 1, color: AdminTheme.hairline),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              color: AdminTheme.blackDeep,
              child: Row(
                children: [
                  const CircleAvatar(
                    radius: 16,
                    backgroundColor: AdminTheme.canvasRaised,
                    child: Icon(Icons.person_outline,
                        color: AdminTheme.ink, size: 18),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      widget.adminName.isEmpty ? 'Admin' : widget.adminName,
                      style: AdminTheme.sans(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: AdminTheme.ink,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  TextButton(
                    onPressed: _logout,
                    child: Text(
                      'Sign out',
                      style: AdminTheme.sans(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AdminTheme.statusDanger,
                      ),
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

  Widget _buildNavRow(
    _NavItemSpec item,
    AdminSupabaseService service, {
    required bool collapsed,
    required bool inDrawer,
  }) {
    final isSelected = _currentTab == item.tab;
    final count = item.badgeCount?.call(service) ?? 0;
    final bColor = item.badgeColor?.call() ?? AdminTheme.mute;

    final row = Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(AdminTheme.radiusButton),
        onTap: () {
          setState(() => _currentTab = item.tab);
          if (inDrawer && Navigator.canPop(context)) {
            Navigator.pop(context);
          }
        },
        child: Container(
          height: 38,
          margin: const EdgeInsets.only(bottom: 2),
          decoration: BoxDecoration(
            color: isSelected ? AdminTheme.canvasRaised : Colors.transparent,
            borderRadius: BorderRadius.circular(AdminTheme.radiusButton),
          ),
          child: Row(
            children: [
              // Left-edge cobalt active indicator (`ex-app-shell-row`)
              AnimatedContainer(
                duration: const Duration(milliseconds: 160),
                width: 3,
                height: isSelected ? 20 : 0,
                margin: const EdgeInsets.only(right: 9),
                decoration: BoxDecoration(
                  color: AdminTheme.primary,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Icon(
                item.icon,
                size: 18,
                color: isSelected ? AdminTheme.ink : AdminTheme.mute,
              ),
              if (!collapsed) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    item.label,
                    style: AdminTheme.sans(
                      fontSize: 13.5,
                      fontWeight:
                          isSelected ? FontWeight.w500 : FontWeight.w400,
                      color: isSelected ? AdminTheme.ink : AdminTheme.body,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (count > 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    margin: const EdgeInsets.only(right: 8),
                    decoration: BoxDecoration(
                      color: bColor.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    child: Text(
                      '$count',
                      style: AdminTheme.sans(
                        color: bColor == AdminTheme.hairlineStrong
                            ? AdminTheme.ink
                            : bColor,
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ],
          ),
        ),
      ),
    );

    if (collapsed) {
      return Tooltip(
        message: count > 0 ? '${item.label} ($count)' : item.label,
        waitDuration: const Duration(milliseconds: 250),
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            row,
            if (count > 0)
              Positioned(
                right: 6,
                top: 6,
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: bColor,
                    shape: BoxShape.circle,
                  ),
                ),
              ),
          ],
        ),
      );
    }

    return row;
  }
}
