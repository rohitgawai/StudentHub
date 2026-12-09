import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/post_model.dart';
import '../screens/registrants_screen.dart';
import '../screens/registration_stats_screen.dart';
import '../services/mock_data_service.dart';
import 'create_event_modal.dart';
import 'create_gallery_modal.dart';
import 'create_post_modal.dart';
import 'edit_post_dialog.dart';
import 'managed_post_card.dart';

enum _EventFilter { all, upcoming, past }

/// Shared, management-first dashboard for Faculty and Event Hosts.
///
/// Features a collapsible KPI summary card, sticky segmented tabs, in-tab
/// search & event status filters, pull-to-refresh, quick-create actions, and
/// integrated [ManagedPostCard] items.
class CreatorDashboardView extends StatefulWidget {
  final String title;
  final String roleSubtitle;
  final bool isFaculty;

  const CreatorDashboardView({
    super.key,
    required this.title,
    required this.roleSubtitle,
    required this.isFaculty,
  });

  @override
  State<CreatorDashboardView> createState() => _CreatorDashboardViewState();
}

class _CreatorDashboardViewState extends State<CreatorDashboardView>
    with SingleTickerProviderStateMixin {
  static const Color _accent = Color(0xFF312E81);

  late final TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  _EventFilter _eventFilter = _EventFilter.all;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
    _tabController.addListener(_onTabChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        context.read<MockDataService>().refreshFeed();
      }
    });
  }

  void _onTabChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _tabController.removeListener(_onTabChanged);
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _showEditDialog(
    BuildContext context,
    PostModel post,
  ) async {
    final updated = await showEditPostDialog(
      context,
      post: post,
      accent: _accent,
    );
    if (updated != null && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Post updated successfully!'),
          backgroundColor: Colors.green,
        ),
      );
    }
  }

  Future<void> _confirmDelete(
    BuildContext context,
    MockDataService dataService,
    PostModel post,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text('Delete Post?'),
        content: Text('"${post.title}" will be removed from the campus feed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.red.shade600,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    final deleted = await dataService.deletePost(post.id);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          deleted
              ? 'Post deleted successfully.'
              : 'Could not delete: only the author can delete a post.',
        ),
        backgroundColor: deleted ? Colors.green : Colors.red,
      ),
    );
  }

  void _openCreateDialog(Widget modal) {
    showDialog(
      context: context,
      builder: (_) => modal,
    );
  }

  void _showCreateSheet(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    showModalBottomSheet(
      context: context,
      backgroundColor: isDark ? const Color(0xFF1E293B) : Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  decoration: BoxDecoration(
                    color: isDark ? Colors.white24 : Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Create & Publish',
                style: TextStyle(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: isDark ? Colors.white : const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Choose what you want to share with the campus',
                style: TextStyle(
                  fontSize: 12.5,
                  color: isDark ? Colors.white60 : const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 16),
              _CreateOptionTile(
                icon: Icons.celebration_rounded,
                color: const Color(0xFF4F46E5),
                title: 'Event or Workshop',
                subtitle: 'Host sessions with seat limits & registration forms',
                isDark: isDark,
                onTap: () {
                  Navigator.of(ctx).pop();
                  _openCreateDialog(const CreateEventModal());
                },
              ),
              const SizedBox(height: 10),
              _CreateOptionTile(
                icon: Icons.campaign_rounded,
                color: const Color(0xFF0284C7),
                title: 'Notice or Announcement',
                subtitle: 'Share academic updates, deadlines & achievements',
                isDark: isDark,
                onTap: () {
                  Navigator.of(ctx).pop();
                  _openCreateDialog(const CreatePostModal());
                },
              ),
              const SizedBox(height: 10),
              _CreateOptionTile(
                icon: Icons.collections_rounded,
                color: const Color(0xFF059669),
                title: 'Photo Gallery',
                subtitle: 'Publish event highlights & campus photo albums',
                isDark: isDark,
                onTap: () {
                  Navigator.of(ctx).pop();
                  _openCreateDialog(const CreateGalleryModal());
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  int _registrationCountFor(MockDataService dataService, PostModel post) {
    final subCount = dataService.submissionsForPost(post.id).length;
    final regCount = post.registeredUserIds.length;
    return regCount > subCount ? regCount : subCount;
  }

  List<PostModel> _applySearch(List<PostModel> list) {
    final q = _searchQuery.trim().toLowerCase();
    if (q.isEmpty) return list;
    return list.where((p) {
      return p.title.toLowerCase().contains(q) ||
          p.description.toLowerCase().contains(q) ||
          (p.venue?.toLowerCase().contains(q) ?? false) ||
          p.department.toLowerCase().contains(q);
    }).toList();
  }

  List<PostModel> _applyEventFilter(List<PostModel> events) {
    final searched = _applySearch(events);
    if (_eventFilter == _EventFilter.all) return searched;
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    return searched.where((p) {
      final dt = p.eventDate;
      if (dt == null) return _eventFilter == _EventFilter.upcoming;
      final eventDay = DateTime(dt.year, dt.month, dt.day);
      final isPast = eventDay.isBefore(today);
      return _eventFilter == _EventFilter.past ? isPast : !isPast;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final dataService = Provider.of<MockDataService>(context);
    final user = dataService.currentUser;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final uName = user.name.trim().toLowerCase();
    final myPosts = dataService.posts
        .where(
          (p) =>
              p.authorId == user.id ||
              (uName.isNotEmpty &&
                  (p.authorName.trim().toLowerCase() == uName ||
                      p.authorName.toLowerCase().contains(uName))),
        )
        .toList();

    final myEvents = myPosts.where((p) => p.isEvent).toList();
    final myNotices = myPosts
        .where((p) => !p.isEvent && p.category != PostCategory.gallery)
        .toList();
    final myGalleries =
        myPosts.where((p) => p.category == PostCategory.gallery).toList();

    final totalRegistrations = myEvents.fold<int>(
      0,
      (sum, p) => sum + _registrationCountFor(dataService, p),
    );
    final totalEngagement = myPosts.fold<int>(
      0,
      (sum, p) => sum + p.likeCount + p.saveCount,
    );

    final filteredEvents = _applyEventFilter(myEvents);
    final filteredNotices = _applySearch(myNotices);
    final filteredGalleries = _applySearch(myGalleries);

    final scaffoldBg =
        isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC);

    return Scaffold(
      backgroundColor: scaffoldBg,
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: _accent,
        foregroundColor: Colors.white,
        onPressed: () => _showCreateSheet(context),
        icon: const Icon(Icons.add_rounded),
        label: const Text(
          'Create',
          style: TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          SliverAppBar(
            pinned: true,
            titleSpacing: 0,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.title,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 18,
                  ),
                ),
                Text(
                  widget.roleSubtitle,
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: isDark ? Colors.white60 : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
            actions: [
              IconButton(
                tooltip: 'Analytics & Export',
                icon: const Icon(Icons.analytics_outlined),
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => const RegistrationStatsScreen(),
                    ),
                  );
                },
              ),
              const SizedBox(width: 4),
            ],
          ),

          // Collapsible KPI Hero Card
          SliverToBoxAdapter(
            child: _KpiHeroCard(
              eventsCount: myEvents.length,
              totalRegistrations: totalRegistrations,
              thirdMetricValue: widget.isFaculty
                  ? myNotices.length + myGalleries.length
                  : totalEngagement,
              thirdMetricLabel:
                  widget.isFaculty ? 'Notices & Media' : 'Engagement',
              onOpenAnalytics: () {
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const RegistrationStatsScreen(),
                  ),
                );
              },
              onQuickCreate: () => _showCreateSheet(context),
            ),
          ),

          // Pinned Segmented TabBar
          SliverPersistentHeader(
            pinned: true,
            delegate: _StickyTabBarDelegate(
              backgroundColor: scaffoldBg,
              child: Container(
                margin: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF1E293B) : Colors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: isDark
                        ? const Color(0xFF334155)
                        : const Color(0xFFE2E8F0),
                  ),
                ),
                child: TabBar(
                  controller: _tabController,
                  dividerColor: Colors.transparent,
                  indicatorSize: TabBarIndicatorSize.tab,
                  indicator: BoxDecoration(
                    color: _accent,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  labelColor: Colors.white,
                  unselectedLabelColor:
                      isDark ? Colors.grey.shade400 : const Color(0xFF64748B),
                  labelStyle: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                  ),
                  unselectedLabelStyle: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 12,
                  ),
                  tabs: [
                    Tab(text: 'Events (${myEvents.length})'),
                    Tab(text: 'Notices (${myNotices.length})'),
                    Tab(text: 'Galleries (${myGalleries.length})'),
                  ],
                ),
              ),
            ),
          ),
        ],
        body: Column(
          children: [
            // Search & Event Status Filter Bar
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
              child: Column(
                children: [
                  SizedBox(
                    height: 40,
                    child: TextField(
                      controller: _searchController,
                      onChanged: (val) => setState(() => _searchQuery = val),
                      style: const TextStyle(fontSize: 13),
                      decoration: InputDecoration(
                        hintText: 'Search your posts by title or venue...',
                        hintStyle: TextStyle(
                          fontSize: 12.5,
                          color: isDark
                              ? Colors.white38
                              : const Color(0xFF94A3B8),
                        ),
                        prefixIcon: const Icon(Icons.search_rounded, size: 18),
                        suffixIcon: _searchQuery.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.close_rounded, size: 16),
                                onPressed: () {
                                  _searchController.clear();
                                  setState(() => _searchQuery = '');
                                },
                              )
                            : null,
                        filled: true,
                        fillColor:
                            isDark ? const Color(0xFF1E293B) : Colors.white,
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 0,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: isDark
                                ? const Color(0xFF334155)
                                : const Color(0xFFE2E8F0),
                          ),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: BorderSide(
                            color: isDark
                                ? const Color(0xFF334155)
                                : const Color(0xFFE2E8F0),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (_tabController.index == 0) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _FilterChipButton(
                          label: 'All',
                          selected: _eventFilter == _EventFilter.all,
                          isDark: isDark,
                          onTap: () =>
                              setState(() => _eventFilter = _EventFilter.all),
                        ),
                        const SizedBox(width: 8),
                        _FilterChipButton(
                          label: 'Upcoming',
                          selected: _eventFilter == _EventFilter.upcoming,
                          isDark: isDark,
                          onTap: () => setState(
                            () => _eventFilter = _EventFilter.upcoming,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _FilterChipButton(
                          label: 'Past',
                          selected: _eventFilter == _EventFilter.past,
                          isDark: isDark,
                          onTap: () =>
                              setState(() => _eventFilter = _EventFilter.past),
                        ),
                      ],
                    ),
                  ],
                ],
              ),
            ),

            Expanded(
              child: TabBarView(
                controller: _tabController,
                children: [
                  _buildList(
                    context: context,
                    dataService: dataService,
                    postsList: filteredEvents,
                    emptyIcon: Icons.event_available_outlined,
                    emptyTitle: _searchQuery.isNotEmpty ||
                            _eventFilter != _EventFilter.all
                        ? 'No matching events found'
                        : 'No events hosted yet',
                    emptySubtitle: _searchQuery.isNotEmpty ||
                            _eventFilter != _EventFilter.all
                        ? 'Try clearing your search or status filter.'
                        : 'Host hackathons, workshops, or seminars and track registrations here.',
                    emptyActionLabel: _searchQuery.isNotEmpty ||
                            _eventFilter != _EventFilter.all
                        ? null
                        : 'Host an Event',
                    onEmptyAction: () =>
                        _openCreateDialog(const CreateEventModal()),
                  ),
                  _buildList(
                    context: context,
                    dataService: dataService,
                    postsList: filteredNotices,
                    emptyIcon: Icons.campaign_outlined,
                    emptyTitle: _searchQuery.isNotEmpty
                        ? 'No matching notices found'
                        : 'No notices published yet',
                    emptySubtitle: _searchQuery.isNotEmpty
                        ? 'Try a different search keyword.'
                        : 'Share important campus announcements and academic updates.',
                    emptyActionLabel:
                        _searchQuery.isNotEmpty ? null : 'Publish a Notice',
                    onEmptyAction: () =>
                        _openCreateDialog(const CreatePostModal()),
                  ),
                  _buildList(
                    context: context,
                    dataService: dataService,
                    postsList: filteredGalleries,
                    emptyIcon: Icons.collections_outlined,
                    emptyTitle: _searchQuery.isNotEmpty
                        ? 'No matching galleries found'
                        : 'No galleries uploaded yet',
                    emptySubtitle: _searchQuery.isNotEmpty
                        ? 'Try a different search keyword.'
                        : 'Upload photo highlights from your recent campus events.',
                    emptyActionLabel:
                        _searchQuery.isNotEmpty ? null : 'Upload Gallery',
                    onEmptyAction: () =>
                        _openCreateDialog(const CreateGalleryModal()),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildList({
    required BuildContext context,
    required MockDataService dataService,
    required List<PostModel> postsList,
    required IconData emptyIcon,
    required String emptyTitle,
    required String emptySubtitle,
    String? emptyActionLabel,
    required VoidCallback onEmptyAction,
  }) {
    if (postsList.isEmpty) {
      final isDark = Theme.of(context).brightness == Brightness.dark;
      return RefreshIndicator(
        onRefresh: () => dataService.refreshFeed(),
        child: ListView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 48),
          children: [
            Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: _accent.withValues(alpha: isDark ? 0.25 : 0.08),
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    emptyIcon,
                    size: 36,
                    color: isDark ? const Color(0xFFA5B4FC) : _accent,
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  emptyTitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  emptySubtitle,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 12.5,
                    color: isDark ? Colors.white60 : const Color(0xFF64748B),
                  ),
                ),
                if (emptyActionLabel != null) ...[
                  const SizedBox(height: 16),
                  ElevatedButton.icon(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: _accent,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    onPressed: onEmptyAction,
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: Text(emptyActionLabel),
                  ),
                ],
              ],
            ),
          ],
        ),
      );
    }

    final user = dataService.currentUser;
    final config = dataService.config;

    return RefreshIndicator(
      onRefresh: () => dataService.refreshFeed(),
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(
          parent: BouncingScrollPhysics(),
        ),
        padding: const EdgeInsets.only(top: 4, bottom: 88),
        itemCount: postsList.length,
        itemBuilder: (ctx, idx) {
          final post = postsList[idx];
          final regCount = _registrationCountFor(dataService, post);
          return ManagedPostCard(
            post: post,
            config: config,
            registrationCount: regCount,
            isSaved: user.savedPostIds.contains(post.id),
            isRegistered: user.registeredEventIds.contains(post.id),
            isLiked: user.likedPostIds.contains(post.id),
            isCongratulated: user.congratulatedPostIds.contains(post.id),
            currentUserId: user.id,
            onEdit: () => _showEditDialog(context, post),
            onDelete: () => _confirmDelete(context, dataService, post),
            onViewRegistrants: post.isEvent
                ? () {
                    Navigator.of(context).push(
                      MaterialPageRoute(
                        builder: (_) => RegistrantsScreen(post: post),
                      ),
                    );
                  }
                : null,
          );
        },
      ),
    );
  }
}

class _KpiHeroCard extends StatelessWidget {
  final int eventsCount;
  final int totalRegistrations;
  final int thirdMetricValue;
  final String thirdMetricLabel;
  final VoidCallback onOpenAnalytics;
  final VoidCallback onQuickCreate;

  const _KpiHeroCard({
    required this.eventsCount,
    required this.totalRegistrations,
    required this.thirdMetricValue,
    required this.thirdMetricLabel,
    required this.onOpenAnalytics,
    required this.onQuickCreate,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 10),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF0F172A), Color(0xFF1E1B4B), Color(0xFF312E81)],
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF1E1B4B).withValues(alpha: 0.28),
            blurRadius: 12,
            offset: const Offset(0, 5),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: _KpiTile(
                  value: '$eventsCount',
                  label: 'Hosted Events',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _KpiTile(
                  value: '$totalRegistrations',
                  label: 'Registrations',
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _KpiTile(
                  value: '$thirdMetricValue',
                  label: thirdMetricLabel,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: onOpenAnalytics,
                    child: Ink(
                      padding: const EdgeInsets.symmetric(
                        vertical: 10,
                        horizontal: 12,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(
                          color: Colors.white.withValues(alpha: 0.2),
                        ),
                      ),
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.analytics_outlined,
                            color: Colors.white,
                            size: 16,
                          ),
                          SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              'Analytics & Export',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: onQuickCreate,
                  child: Ink(
                    padding: const EdgeInsets.symmetric(
                      vertical: 10,
                      horizontal: 14,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.add_rounded,
                          color: Color(0xFF1E1B4B),
                          size: 16,
                        ),
                        SizedBox(width: 4),
                        Text(
                          'New Post',
                          style: TextStyle(
                            color: Color(0xFF1E1B4B),
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _KpiTile extends StatelessWidget {
  final String value;
  final String label;

  const _KpiTile({required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 10),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w900,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white70,
              fontSize: 10.5,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}

class _StickyTabBarDelegate extends SliverPersistentHeaderDelegate {
  final Widget child;
  final Color backgroundColor;

  const _StickyTabBarDelegate({
    required this.child,
    required this.backgroundColor,
  });

  @override
  double get minExtent => 56;

  @override
  double get maxExtent => 56;

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return Container(
      color: backgroundColor,
      alignment: Alignment.center,
      child: child,
    );
  }

  @override
  bool shouldRebuild(covariant _StickyTabBarDelegate oldDelegate) {
    return oldDelegate.backgroundColor != backgroundColor ||
        oldDelegate.child != child;
  }
}

class _FilterChipButton extends StatelessWidget {
  final String label;
  final bool selected;
  final bool isDark;
  final VoidCallback onTap;

  const _FilterChipButton({
    required this.label,
    required this.selected,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(20),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFF312E81)
              : (isDark ? const Color(0xFF1E293B) : Colors.white),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: selected
                ? const Color(0xFF312E81)
                : (isDark ? const Color(0xFF334155) : const Color(0xFFE2E8F0)),
          ),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: selected
                ? Colors.white
                : (isDark ? Colors.white70 : const Color(0xFF475569)),
          ),
        ),
      ),
    );
  }
}

class _CreateOptionTile extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final bool isDark;
  final VoidCallback onTap;

  const _CreateOptionTile({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.isDark,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: isDark ? const Color(0xFF0F172A) : const Color(0xFFF8FAFC),
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: color.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: color, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: TextStyle(
                        fontSize: 12,
                        color:
                            isDark ? Colors.white60 : const Color(0xFF64748B),
                      ),
                    ),
                  ],
                ),
              ),
              Icon(
                Icons.chevron_right_rounded,
                color: isDark ? Colors.white38 : const Color(0xFF94A3B8),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
