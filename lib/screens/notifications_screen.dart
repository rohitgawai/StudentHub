import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/notification_model.dart';
import '../models/post_model.dart';
import '../services/mock_data_service.dart';
import '../services/update_service.dart';
import '../widgets/post_detail_modal.dart';
import '../widgets/app_image.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  String selectedCat = 'All';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<MockDataService>().syncNow();
      }
    });
  }

  bool _isAppUpdateNotif(NotificationModel n) {
    final id = n.id.toLowerCase();
    final title = n.title.toLowerCase();
    final isExplicitUpdateId = id.contains('announcement_update_') ||
        id.startsWith('notif_app_update_') ||
        id.startsWith('notif_admin_broadcast_announcement_update_');

    if (isExplicitUpdateId) return true;

    if (n.relatedPostId == 'app_update') {
      return title.startsWith('🚀 app update') ||
          title.startsWith('app update:') ||
          title.contains('studenthub v') ||
          title.contains('update available');
    }

    return false;
  }

  bool _isUpdateInstalled(NotificationModel n) {
    if (!_isAppUpdateNotif(n)) return false;

    // 1. Check version code from ID (e.g., announcement_update_43)
    final codeMatch = RegExp(r'update_(\d+)').firstMatch(n.id);
    if (codeMatch != null) {
      final code = int.tryParse(codeMatch.group(1)!);
      if (code != null && code > 0) {
        return UpdateService.currentVersionCode >= code;
      }
    }

    // 2. Check semantic version string from title or body (e.g. "v1.4.10")
    final versionMatch = RegExp(r'v?(\d+\.\d+(?:\.\d+)?)', caseSensitive: false)
        .firstMatch('${n.title} ${n.body}');
    if (versionMatch != null) {
      final notifVer = versionMatch.group(1)!;
      return UpdateService.compareVersions(UpdateService.currentVersionName, notifVer) >= 0;
    }

    return true;
  }

  String _extractNotificationVersion(NotificationModel n) {
    final versionMatch = RegExp(r'v?(\d+\.\d+(?:\.\d+)?)', caseSensitive: false)
        .firstMatch('${n.title} ${n.body}');
    if (versionMatch != null) {
      return versionMatch.group(1)!;
    }
    return UpdateService.currentVersionName;
  }

  void _handleNotificationTap(BuildContext context, NotificationModel n) {
    final dataService = context.read<MockDataService>();
    if (!n.isRead) {
      dataService.markNotificationRead(n.id);
    }

    if (_isAppUpdateNotif(n)) {
      UpdateService.instance.checkForUpdate(context, silent: false, forceShow: true);
      return;
    }

    // Role decisions, admin broadcasts, and app updates must never deep-link into a post detail modal.
    if (n.relatedPostId != null &&
        n.relatedPostId!.isNotEmpty &&
        !_isRoleNotif(n) &&
        !_isAdminAnnouncement(n, dataService)) {
      // Direct deep link to post / event / gallery detail page!
      PostDetailModal.show(context, n.relatedPostId!);
    } else {
      _showNotificationDetail(context, n);
    }
  }

  /// True for role-related notifications (approved / rejected / removed /
  /// expired): their relatedPostId holds a role-request id ('req_...'), not a
  /// post id, so they must not render a "view post" hint or deep-link.
  bool _isRoleNotif(NotificationModel n) {
    final ref = n.relatedPostId ?? '';
    if (ref.startsWith('req_')) return true;
    return n.title.toLowerCase().contains('role');
  }

  bool _isAdminAnnouncement(NotificationModel n, MockDataService dataService) {
    if (n.id.startsWith('notif_admin_broadcast_') ||
        n.id.startsWith('announcement_update_') ||
        n.relatedPostId == 'app_update') {
      return true;
    }
    // If the notification references an actual post on campus, it is a real post!
    if (n.relatedPostId != null && n.relatedPostId!.isNotEmpty) {
      final hasRealPost = dataService.posts.any((p) => p.id == n.relatedPostId);
      if (hasRealPost) return false;
    }
    if ((n.title.toLowerCase().contains('admin broadcast') ||
            n.body.toLowerCase().contains('by admin')) &&
        (n.relatedPostId == null || n.relatedPostId!.isEmpty)) {
      return true;
    }
    return false;
  }

  /// True for action/activity notifications that have their own message
  /// (registration confirmed, new registrant, milestones, congratulations, etc.)
  /// rather than bare new-post/event broadcast cards (which have an empty body).
  bool _isActivityNotif(NotificationModel n) => n.body.trim().isNotEmpty;

  String _activityBadgeLabel(NotificationModel n) {
    final t = n.title.toLowerCase();
    if (t.contains('registration confirmed')) return 'REGISTERED';
    if (t.contains('new event registration') || t.contains('new registration')) {
      return 'NEW REGISTRANT';
    }
    if (t.contains('registrations closed')) return 'CLOSED';
    if (t.contains('milestone')) return 'MILESTONE';
    if (t.contains('congratulat')) return 'CONGRATULATION';
    return 'UPDATE';
  }

  Color _activityBadgeColor(NotificationModel n, Color fallback) {
    final t = n.title.toLowerCase();
    if (t.contains('registration confirmed')) return const Color(0xFF059669);
    if (t.contains('new event registration') || t.contains('new registration')) {
      return const Color(0xFF4F46E5);
    }
    if (t.contains('registrations closed')) return const Color(0xFFDC2626);
    if (t.contains('milestone') || t.contains('congratulat')) {
      return const Color(0xFFE11D48);
    }
    return fallback;
  }

  IconData _activityIcon(NotificationModel n) {
    final t = n.title.toLowerCase();
    if (t.contains('registration confirmed')) return Icons.how_to_reg_rounded;
    if (t.contains('new event registration') || t.contains('new registration')) {
      return Icons.person_add_alt_1_rounded;
    }
    if (t.contains('registrations closed')) return Icons.event_busy_rounded;
    if (t.contains('save milestone')) return Icons.bookmark_added_rounded;
    if (t.contains('milestone')) return Icons.local_fire_department_rounded;
    if (t.contains('congratulat')) return Icons.celebration_rounded;
    return _getNotificationIcon(n);
  }

  void _showNotificationDetail(BuildContext context, NotificationModel n) {
    final isActivity = _isActivityNotif(n);
    final catColor = isActivity
        ? _activityBadgeColor(n, _getCatColor(n.category))
        : _getCatColor(n.category);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final dataService = context.read<MockDataService>();
    final post = (n.relatedPostId != null &&
            n.relatedPostId!.isNotEmpty &&
            !_isRoleNotif(n) &&
            !_isAppUpdateNotif(n))
        ? dataService.posts.cast<PostModel?>().firstWhere(
            (p) => p?.id == n.relatedPostId,
            orElse: () => null,
          )
        : null;
    final firstImage = post != null
        ? ((post.imageUrl != null && post.imageUrl!.isNotEmpty)
            ? post.imageUrl!
            : (post.imageUrls.isNotEmpty ? post.imageUrls.first : ''))
        : '';

    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: isDark ? const Color(0xFF18181B) : Colors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(22),
          side: BorderSide(
            color: isDark ? const Color(0xFF2E2E38) : const Color(0xFFE2E8F0),
            width: 1.2,
          ),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Designed decorative header banner with ambient gradient
              Container(
                padding: const EdgeInsets.fromLTRB(20, 18, 14, 16),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: isDark
                        ? [
                            catColor.withValues(alpha: 0.24),
                            const Color(0xFF18181B),
                          ]
                        : [
                            catColor.withValues(alpha: 0.12),
                            Colors.white,
                          ],
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                  ),
                ),
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: catColor.withValues(alpha: isDark ? 0.3 : 0.15),
                        shape: BoxShape.circle,
                      ),
                      child: Icon(
                        isActivity ? _activityIcon(n) : _getNotificationIcon(n),
                        color: catColor,
                        size: 22,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            post != null
                                ? (isActivity
                                    ? _activityBadgeLabel(n)
                                    : (post.isEvent ? 'CAMPUS EVENT' : post.category.displayName.toUpperCase()))
                                : n.category.displayName.toUpperCase(),
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w900,
                              letterSpacing: 0.8,
                              color: catColor,
                            ),
                          ),
                          Text(
                            _formatFullDateTime(n.timestamp),
                            style: TextStyle(
                              fontSize: 11,
                              color: isDark ? const Color(0xFF71717A) : Colors.grey,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: Icon(
                        Icons.close,
                        size: 20,
                        color: isDark ? Colors.white70 : Colors.black87,
                      ),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: isDark ? const Color(0xFF262626) : Colors.grey.shade200),
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (post != null) ...[
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                            decoration: BoxDecoration(
                              color: (isActivity
                                      ? catColor
                                      : (post.isEvent ? Colors.purple : catColor))
                                  .withValues(alpha: isDark ? 0.25 : 0.12),
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              isActivity
                                  ? _activityBadgeLabel(n)
                                  : (post.isEvent ? 'EVENT' : post.category.displayName.toUpperCase()),
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w900,
                                color: isActivity
                                    ? catColor
                                    : (post.isEvent ? (isDark ? Colors.purple.shade200 : Colors.purple) : catColor),
                              ),
                            ),
                          ),
                          if (post.authorName.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                isActivity
                                    ? post.title
                                    : 'By ${post.displayAuthorName} • ${post.department}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                                ),
                              ),
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 10),
                    ],

                    SelectableText(
                      (post != null && !isActivity) ? post.title : n.title,
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.bold,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 12),

                    if (firstImage.isNotEmpty) ...[
                      ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: AspectRatio(
                          aspectRatio: 16 / 9,
                          child: AppImage(
                            source: firstImage,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    if (post != null && post.isEvent && (post.eventDate != null || (post.venue != null && post.venue!.isNotEmpty))) ...[
                      Container(
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: isDark ? const Color(0xFF1E1E28) : const Color(0xFFF3E8FF),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          children: [
                            if (post.eventDate != null) ...[
                              Icon(Icons.calendar_month, size: 14, color: isDark ? Colors.purple.shade200 : Colors.purple),
                              const SizedBox(width: 4),
                              Text(
                                '${post.eventDate!.day}/${post.eventDate!.month}/${post.eventDate!.year}',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold,
                                  color: isDark ? Colors.grey.shade200 : const Color(0xFF334155),
                                ),
                              ),
                              const SizedBox(width: 12),
                            ],
                            if (post.venue != null && post.venue!.isNotEmpty) ...[
                              Icon(Icons.location_on, size: 14, color: isDark ? Colors.purple.shade200 : Colors.purple),
                              const SizedBox(width: 4),
                              Expanded(
                                child: Text(
                                  post.venue!,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: isDark ? Colors.grey.shade300 : const Color(0xFF334155),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(height: 12),
                    ],

                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: isDark ? const Color(0xFF0A0A0A) : const Color(0xFFF8FAFC),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: isDark ? const Color(0xFF262626) : Colors.grey.shade200,
                        ),
                      ),
                      child: SelectableText(
                        post != null && post.description.isNotEmpty ? post.description : n.body,
                        style: TextStyle(
                          fontSize: 14,
                          height: 1.5,
                          color: isDark ? const Color(0xFFE4E4E7) : const Color(0xFF334155),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),

                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        if (post != null) ...[
                          ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: catColor,
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                              ),
                            ),
                            icon: const Icon(Icons.open_in_new_rounded, size: 15),
                            label: const Text('View Full Post'),
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              PostDetailModal.show(context, post.id);
                            },
                          ),
                          const SizedBox(width: 8),
                        ],
                  if (_isAppUpdateNotif(n)) ...[
                    Builder(
                      builder: (context) {
                        final isInstalled = _isUpdateInstalled(n);
                        final btnColor = isInstalled
                            ? const Color(0xFF10B981)
                            : const Color(0xFF2563EB);
                        return OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(
                            foregroundColor: btnColor,
                            side: BorderSide(color: btnColor),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: Icon(
                            isInstalled
                                ? Icons.verified_rounded
                                : Icons.system_update_rounded,
                            size: 16,
                          ),
                          label: Text(
                            isInstalled ? 'View Release Notes' : 'Update Now',
                          ),
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            UpdateService.instance.checkForUpdate(
                              context,
                              silent: false,
                              forceShow: true,
                            );
                          },
                        );
                      },
                    ),
                    const SizedBox(width: 10),
                  ],
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: catColor,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    onPressed: () => Navigator.of(ctx).pop(),
                    child: const Text('Close'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  ),
),
);
}

  @override
  Widget build(BuildContext context) {
    final dataService = context.read<MockDataService>();
    final notifs = context.select((MockDataService s) => s.notifications);
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final filtered = selectedCat == 'All'
        ? notifs
        : notifs
            .where(
              (n) =>
                  n.category.displayName.toLowerCase() ==
                  selectedCat.toLowerCase(),
            )
            .toList();

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppBar(
        backgroundColor: isDark ? const Color(0xFF000000) : Colors.white,
        foregroundColor: isDark ? Colors.white : const Color(0xFF0F172A),
        elevation: 0,
        scrolledUnderElevation: 1,
        title: Text(
          'Notifications',
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 20,
            color: isDark ? Colors.white : const Color(0xFF0F172A),
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.done_all_rounded),
            tooltip: 'Mark All as Read',
            onPressed: notifs.isEmpty
                ? null
                : () {
                    dataService.markAllNotificationsRead();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('All notifications marked as read.'),
                        behavior: SnackBarBehavior.floating,
                        duration: Duration(seconds: 1),
                      ),
                    );
                  },
          ),
          IconButton(
            icon: const Icon(Icons.delete_sweep_outlined),
            tooltip: 'Clear All Notifications',
            onPressed: notifs.isEmpty
                ? null
                : () {
                    showDialog(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        backgroundColor: isDark ? const Color(0xFF18181B) : Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(
                            color: isDark ? const Color(0xFF262626) : Colors.transparent,
                          ),
                        ),
                        title: Text(
                          'Clear All Notifications?',
                          style: TextStyle(color: isDark ? Colors.white : Colors.black87),
                        ),
                        content: Text(
                          'Are you sure you want to clear all campus notifications?',
                          style: TextStyle(color: isDark ? const Color(0xFFCBD5E1) : Colors.black54),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            child: const Text('Cancel'),
                          ),
                          ElevatedButton(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: Colors.red,
                              foregroundColor: Colors.white,
                            ),
                            onPressed: () {
                              Navigator.of(ctx).pop();
                              dataService.clearAllNotifications();
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Notifications cleared.'),
                                  behavior: SnackBarBehavior.floating,
                                ),
                              );
                            },
                            child: const Text('Clear All'),
                          ),
                        ],
                      ),
                    );
                  },
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: Column(
        children: [
          // Sleek Minimal Filter Pills
          Container(
            color: isDark ? const Color(0xFF121212) : Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              physics: const BouncingScrollPhysics(),
              child: Row(
                children: ['All', 'Academic', 'Events', 'General', 'Personal']
                    .map((cat) {
                      final isSelected = selectedCat == cat;
                      return Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(cat),
                          selected: isSelected,
                          selectedColor: isDark ? const Color(0xFF3B82F6) : const Color(0xFF0F172A),
                          backgroundColor: isDark ? const Color(0xFF1E1E24) : const Color(0xFFF1F5F9),
                          labelStyle: TextStyle(
                            color: isSelected
                                ? Colors.white
                                : (isDark ? const Color(0xFFA1A1AA) : const Color(0xFF475569)),
                            fontWeight: isSelected ? FontWeight.bold : FontWeight.w600,
                            fontSize: 12.5,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(20),
                            side: BorderSide.none,
                          ),
                          onSelected: (sel) => setState(() => selectedCat = cat),
                        ),
                      );
                    })
                    .toList(),
              ),
            ),
          ),
          Divider(height: 1, color: isDark ? const Color(0xFF262626) : const Color(0xFFE2E8F0)),

          // Dynamic Modern Social Feed List
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => dataService.syncNow(),
              child: filtered.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        SizedBox(
                          height: MediaQuery.of(context).size.height * 0.45,
                          child: Center(
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(
                                  Icons.notifications_none_rounded,
                                  size: 64,
                                  color: isDark ? const Color(0xFF52525B) : Colors.grey.shade400,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'No notifications in $selectedCat',
                                  style: TextStyle(
                                    color: isDark ? const Color(0xFFA1A1AA) : Colors.grey.shade600,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsets.symmetric(vertical: 8),
                      itemCount: filtered.length,
                      separatorBuilder: (context, index) => Divider(
                        height: 1,
                        indent: 72,
                        endIndent: 16,
                        color: isDark ? const Color(0xFF262626) : const Color(0xFFF1F5F9),
                      ),
                      itemBuilder: (context, index) {
                        final n = filtered[index];
                        final isUpdate = _isAppUpdateNotif(n);
                        final isInstalled = isUpdate && _isUpdateInstalled(n);
                        final catColor = isUpdate
                            ? (isInstalled
                                ? const Color(0xFF10B981)
                                : const Color(0xFF2563EB))
                            : _getCatColor(n.category);
                        final isUnread = !n.isRead;
                        final isAdminAnnounce = _isAdminAnnouncement(n, dataService);
                        final hasPost = n.relatedPostId != null &&
                            n.relatedPostId!.isNotEmpty &&
                            !_isRoleNotif(n);
                        final post = (hasPost && !isAdminAnnounce && !isUpdate)
                            ? dataService.posts.cast<PostModel?>().firstWhere(
                                  (p) => p?.id == n.relatedPostId,
                                  orElse: () => null,
                                )
                            : null;
                        final isActivity = post != null && _isActivityNotif(n);
                        final effectiveCatColor = isActivity
                            ? _activityBadgeColor(n, catColor)
                            : catColor;
                        final isSelfLiveNotif = post != null &&
                            !isActivity &&
                            n.category != NotificationCategory.personal &&
                            (post.authorId == dataService.currentUser.id ||
                                n.title.toLowerCase().contains('is live'));
                        final firstImage = post != null
                            ? ((post.imageUrl != null && post.imageUrl!.isNotEmpty)
                                ? post.imageUrl!
                                : (post.imageUrls.isNotEmpty ? post.imageUrls.first : ''))
                            : '';

                        return Dismissible(
                          key: ValueKey(n.id),
                          direction: DismissDirection.endToStart,
                          background: Container(
                            alignment: Alignment.centerRight,
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            color: Colors.red.shade600,
                            child: const Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                Icon(Icons.delete_outline_rounded, color: Colors.white, size: 22),
                                SizedBox(width: 6),
                                Text(
                                  'Delete',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold,
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          onDismissed: (_) {
                            dataService.deleteNotification(n.id);
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Notification removed.'),
                                duration: Duration(seconds: 1),
                                behavior: SnackBarBehavior.floating,
                              ),
                            );
                          },
                          child: InkWell(
                            onTap: () => _handleNotificationTap(context, n),
                          child: Container(
                            color: isUnread
                                ? (isDark ? const Color(0xFF1E1E28) : const Color(0xFFF0F9FF))
                                : Colors.transparent,
                            padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 12,
                              ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Avatar Badge with Category Icon
                                Stack(
                                  alignment: Alignment.bottomRight,
                                  children: [
                                    CircleAvatar(
                                      radius: 22,
                                      backgroundColor: effectiveCatColor.withValues(alpha: isDark ? 0.25 : 0.12),
                                      child: Icon(
                                        isActivity
                                            ? _activityIcon(n)
                                            : (post != null
                                                ? _getPostNotificationIcon(post)
                                                : _getNotificationIcon(n)),
                                        color: effectiveCatColor,
                                        size: 22,
                                      ),
                                    ),
                                    if (isUnread)
                                      Positioned(
                                        top: 0,
                                        right: 0,
                                        child: Container(
                                          width: 10,
                                          height: 10,
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF2563EB),
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: isDark ? const Color(0xFF121212) : Colors.white,
                                              width: 1.5,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(width: 12),

                                // Notification Text Content
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      // If associated with a campus post: show post type chip & author details
                                      if (post != null) ...[
                                        Row(
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 6,
                                                vertical: 2,
                                              ),
                                              decoration: BoxDecoration(
                                                color: (isActivity
                                                        ? effectiveCatColor
                                                        : (post.isEvent ? Colors.purple : catColor))
                                                    .withValues(alpha: isDark ? 0.25 : 0.12),
                                                borderRadius: BorderRadius.circular(4),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    isActivity
                                                        ? _activityIcon(n)
                                                        : _getPostNotificationIcon(post),
                                                    size: 11,
                                                    color: isActivity
                                                        ? effectiveCatColor
                                                        : (post.isEvent
                                                            ? (isDark ? Colors.purple.shade200 : Colors.purple)
                                                            : catColor),
                                                  ),
                                                  const SizedBox(width: 4),
                                                  Text(
                                                    isActivity
                                                        ? _activityBadgeLabel(n)
                                                        : (isSelfLiveNotif
                                                            ? (post.category == PostCategory.workshop
                                                                ? 'WORKSHOP LIVE'
                                                                : post.isEvent
                                                                    ? 'EVENT LIVE'
                                                                    : post.category == PostCategory.gallery
                                                                        ? 'GALLERY LIVE'
                                                                        : 'POST LIVE')
                                                            : (post.isEvent
                                                                ? 'EVENT'
                                                                : post.category.displayName.toUpperCase())),
                                                    style: TextStyle(
                                                      fontSize: 9.5,
                                                      fontWeight: FontWeight.w800,
                                                      letterSpacing: 0.5,
                                                      color: isActivity
                                                          ? effectiveCatColor
                                                          : (post.isEvent
                                                              ? (isDark ? Colors.purple.shade200 : Colors.purple)
                                                              : catColor),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            if (isActivity) ...[
                                              const SizedBox(width: 6),
                                              Expanded(
                                                child: Text(
                                                  _truncateWords(post.title, maxWords: 5),
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                                                  ),
                                                ),
                                              ),
                                            ] else if (isSelfLiveNotif) ...[
                                              const SizedBox(width: 6),
                                              Expanded(
                                                child: Text(
                                                  'Published by you',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    color: isDark ? Colors.green.shade300 : Colors.green.shade700,
                                                  ),
                                                ),
                                              ),
                                            ] else if (post.authorName.isNotEmpty) ...[
                                              const SizedBox(width: 6),
                                              Expanded(
                                                child: Text(
                                                  '${post.displayAuthorName} • ${post.department.isNotEmpty ? post.department : "Campus"}',
                                                  maxLines: 1,
                                                  overflow: TextOverflow.ellipsis,
                                                  style: TextStyle(
                                                    fontSize: 11,
                                                    fontWeight: FontWeight.w600,
                                                    color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                        const SizedBox(height: 4),
                                      ],

                                      Row(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Expanded(
                                            child: Text(
                                              (post != null && !isActivity)
                                                  ? _truncateWords(post.title)
                                                  : n.title,
                                              style: TextStyle(
                                                fontWeight: isUnread
                                                    ? FontWeight.w800
                                                    : FontWeight.w600,
                                                fontSize: 14,
                                                color: isDark ? Colors.white : const Color(0xFF0F172A),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Text(
                                            _formatTime(n.timestamp),
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: isUnread
                                                  ? const Color(0xFF3B82F6)
                                                  : (isDark ? const Color(0xFF71717A) : Colors.grey.shade500),
                                              fontWeight: isUnread
                                                  ? FontWeight.w700
                                                  : FontWeight.w500,
                                            ),
                                          ),
                                        ],
                                      ),
                                      if ((post == null || isActivity) && n.body.isNotEmpty) ...[
                                        const SizedBox(height: 4),
                                        Text(
                                          n.body,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 13,
                                            height: 1.35,
                                            color: isUnread
                                                ? (isDark ? const Color(0xFFE4E4E7) : const Color(0xFF1E293B))
                                                : (isDark ? const Color(0xFFA1A1AA) : const Color(0xFF64748B)),
                                            fontWeight: isUnread
                                                ? FontWeight.w500
                                                : FontWeight.normal,
                                          ),
                                        ),
                                      ],

                                      if (isUpdate) ...[
                                        const SizedBox(height: 8),
                                        Row(
                                          children: [
                                            Container(
                                              padding: const EdgeInsets.symmetric(
                                                horizontal: 10,
                                                vertical: 4,
                                              ),
                                              decoration: BoxDecoration(
                                                color: (isInstalled
                                                        ? const Color(0xFF10B981)
                                                        : const Color(0xFF2563EB))
                                                    .withValues(
                                                      alpha: isDark ? 0.25 : 0.12,
                                                    ),
                                                borderRadius: BorderRadius.circular(8),
                                                border: Border.all(
                                                  color: (isInstalled
                                                          ? const Color(0xFF10B981)
                                                          : const Color(0xFF2563EB))
                                                      .withValues(alpha: 0.4),
                                                  width: 1,
                                                ),
                                              ),
                                              child: Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Icon(
                                                    isInstalled
                                                        ? Icons.check_circle_rounded
                                                        : Icons.rocket_launch_rounded,
                                                    size: 13,
                                                    color: isInstalled
                                                        ? const Color(0xFF10B981)
                                                        : const Color(0xFF2563EB),
                                                  ),
                                                  const SizedBox(width: 5),
                                                  Text(
                                                    isInstalled
                                                        ? '✓ Installed (v${_extractNotificationVersion(n)}) • Up to date'
                                                        : 'App Update • Tap to view & install',
                                                    style: TextStyle(
                                                      fontSize: 11.5,
                                                      fontWeight: FontWeight.w700,
                                                      color: isInstalled
                                                          ? (isDark
                                                              ? const Color(0xFF34D399)
                                                              : const Color(0xFF059669))
                                                          : (isDark
                                                              ? const Color(0xFF60A5FA)
                                                              : const Color(0xFF1D4ED8)),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ],
                                        ),
                                      ] else if (hasPost && !isAdminAnnounce) ...[
                                        const SizedBox(height: 6),
                                        Row(
                                          children: [
                                            Icon(
                                              Icons.open_in_new_rounded,
                                              size: 12,
                                              color: catColor,
                                            ),
                                            const SizedBox(width: 4),
                                            Text(
                                              post?.isEvent == true ? 'Tap to view event details' : 'Tap to view post',
                                              style: TextStyle(
                                                fontSize: 11.5,
                                                fontWeight: FontWeight.w700,
                                                color: catColor,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ],
                                    ],
                                  ),
                                ),

                                // Image Thumbnail Preview on the Right (if post has images)
                                if (firstImage.isNotEmpty) ...[
                                  const SizedBox(width: 10),
                                  ClipRRect(
                                    borderRadius: BorderRadius.circular(10),
                                    child: Container(
                                      width: 54,
                                      height: 54,
                                      decoration: BoxDecoration(
                                        color: isDark ? const Color(0xFF24242A) : Colors.grey.shade100,
                                        borderRadius: BorderRadius.circular(10),
                                        border: Border.all(
                                          color: isDark ? const Color(0xFF33333E) : Colors.grey.shade200,
                                          width: 0.8,
                                        ),
                                      ),
                                      child: AppImage(
                                        source: firstImage,
                                        width: 54,
                                        height: 54,
                                        fit: BoxFit.cover,
                                        errorChild: Icon(
                                          post != null
                                              ? _getPostNotificationIcon(post)
                                              : Icons.image_rounded,
                                          size: 22,
                                          color: isDark ? Colors.grey.shade600 : Colors.grey.shade400,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      );
                      },
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Color _getCatColor(NotificationCategory cat) {
    switch (cat) {
      case NotificationCategory.academic:
        return const Color(0xFF2563EB); // Modern Indigo/Blue
      case NotificationCategory.events:
        return const Color(0xFFEA580C); // Modern Orange
      case NotificationCategory.general:
        return const Color(0xFF0D9488); // Modern Teal
      case NotificationCategory.personal:
        return const Color(0xFFE11D48); // Modern Rose/Pink
    }
  }

  String _truncateWords(String text, {int maxWords = 8}) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return '';
    final words = trimmed.split(RegExp(r'\s+'));
    if (words.length <= maxWords) return trimmed;
    return '${words.take(maxWords).join(' ')}...';
  }

  IconData _getPostNotificationIcon(PostModel post) {
    switch (post.category) {
      case PostCategory.workshop:
        return Icons.handyman_rounded;
      case PostCategory.event:
        return Icons.event_available_rounded;
      case PostCategory.gallery:
        return Icons.photo_library_rounded;
      case PostCategory.urgent:
        return Icons.priority_high_rounded;
      case PostCategory.announcement:
        return Icons.campaign_rounded;
      case PostCategory.academic:
        return Icons.school_rounded;
      case PostCategory.achievement:
        return Icons.emoji_events_rounded;
      case PostCategory.placement:
        return Icons.work_rounded;
    }
  }

  IconData _getNotificationIcon(NotificationModel n) {
    if (_isAppUpdateNotif(n)) {
      return _isUpdateInstalled(n)
          ? Icons.check_circle_rounded
          : Icons.rocket_launch_rounded;
    }
    if (_isRoleNotif(n)) {
      final t = n.title.toLowerCase();
      if (t.contains('rejected') || t.contains('removed')) {
        return Icons.gpp_bad_rounded; // Shield with X — denial
      }
      if (t.contains('approved') || t.contains('granted')) {
        return Icons.workspace_premium_rounded; // Medal — granted role
      }
      return Icons.shield_rounded; // Generic role/account alert
    }
    switch (n.category) {
      case NotificationCategory.academic:
        return Icons.school_rounded;
      case NotificationCategory.events:
        return Icons.event_available_rounded;
      case NotificationCategory.general:
        return Icons.campaign_rounded;
      case NotificationCategory.personal:
        return Icons.favorite_rounded;
    }
  }

  String _formatTime(DateTime dt) {
    final diff = DateTime.now().difference(dt);
    if (diff.inMinutes < 1) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes}m';
    if (diff.inHours < 24) return '${diff.inHours}h';
    if (diff.inDays < 7) return '${diff.inDays}d';
    return '${dt.day}/${dt.month}';
  }

  String _formatFullDateTime(DateTime dt) {
    return '${dt.day}/${dt.month}/${dt.year} at ${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }
}
