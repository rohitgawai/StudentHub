import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config/app_config.dart';
import '../models/post_model.dart';
import '../models/user_model.dart';
import '../services/mock_data_service.dart';
import '../widgets/app_image.dart';
import '../widgets/app_toast.dart';
import '../widgets/post_card_skeleton.dart';
import '../widgets/role_badge.dart';
import 'department_feed_screen.dart';
import 'post_detail_screen.dart';
import 'search_screen.dart';
import 'user_profile_screen.dart';

class DiscoverScreen extends StatefulWidget {
  const DiscoverScreen({super.key});

  @override
  State<DiscoverScreen> createState() => _DiscoverScreenState();
}

class _DiscoverScreenState extends State<DiscoverScreen> {
  final ScrollController _scrollController = ScrollController();
  bool _isRefreshing = false;

  static const List<Color> _deptPalette = [
    Color(0xFF2563EB), // Blue
    Color(0xFF0D9488), // Teal
    Color(0xFFD97706), // Amber
    Color(0xFF7C3AED), // Violet
    Color(0xFF059669), // Emerald
    Color(0xFFE11D48), // Rose
  ];

  static const List<IconData> _deptIcons = [
    Icons.computer_rounded,
    Icons.memory_rounded,
    Icons.precision_manufacturing_rounded,
    Icons.architecture_rounded,
    Icons.business_center_rounded,
    Icons.school_outlined,
  ];

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void scrollToTop() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      );
    }
  }

  Future<void> _handleRefresh(MockDataService dataService) async {
    setState(() => _isRefreshing = true);
    final success = await dataService.refreshFeed();
    if (!mounted) return;
    setState(() => _isRefreshing = false);
    if (success) {
      AppToast.showSuccess(context, 'Discover feed refreshed');
    } else {
      AppToast.showWarning(context, 'No internet · Showing cached content');
    }
  }

  Color _deptColor(int index) => _deptPalette[index % _deptPalette.length];

  IconData _deptIcon(int index) => _deptIcons[index % _deptIcons.length];

  ({int posts, int faculty}) _deptStats(
    List<PostModel> eligiblePosts,
    String dept,
  ) {
    final deptPosts = eligiblePosts.where(
      (p) => MockDataService.isAllDepartments(p.department) || p.department == dept,
    );
    final postCount = deptPosts.length;
    final faculty = deptPosts
        .where((p) => p.authorRole == UserRole.faculty)
        .map((p) => p.authorName)
        .toSet()
        .length;
    return (posts: postCount, faculty: faculty);
  }

  int _engagementScore(PostModel p) =>
      p.likeCount + p.saveCount + p.congratulateCount;

  void _openDepartment(String dept, Color accentColor) {
    DepartmentFeedScreen.open(
      context,
      departmentName: dept,
      accentColor: accentColor,
    );
  }

  void _showAllDepartmentsSheet(
    BuildContext context,
    AppConfig cfg,
    List<PostModel> eligiblePosts,
  ) {
    final theme = Theme.of(context);
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) {
        return SafeArea(
          child: DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.6,
            minChildSize: 0.4,
            maxChildSize: 0.85,
            builder: (context, scrollController) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 4, 20, 12),
                    child: Text(
                      'All Academic Departments',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Expanded(
                    child: ListView.separated(
                      controller: scrollController,
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
                      itemCount: cfg.departments.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final dept = cfg.departments[index];
                        final color = _deptColor(index);
                        final icon = _deptIcon(index);
                        final stats = _deptStats(eligiblePosts, dept);
                        return Material(
                          color: theme.cardColor,
                          borderRadius: BorderRadius.circular(14),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(14),
                            onTap: () {
                              Navigator.pop(ctx);
                              _openDepartment(dept, color);
                            },
                            child: Container(
                              padding: const EdgeInsets.all(12),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: color.withValues(alpha: 0.28),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    width: 40,
                                    height: 40,
                                    decoration: BoxDecoration(
                                      color: color.withValues(alpha: 0.14),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Icon(icon, color: color, size: 20),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          dept,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          '${stats.posts} posts • ${stats.faculty} faculty',
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: theme
                                                .colorScheme.onSurfaceVariant,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  Icon(
                                    Icons.chevron_right_rounded,
                                    color: color,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              );
            },
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final dataService = context.watch<MockDataService>();
    final cfg = dataService.config;
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    final nonEventPosts = dataService.posts
        .where(
          (p) =>
              !dataService.isPostHidden(p.id) &&
              !p.isEvent &&
              dataService.matchesYear(p),
        )
        .toList(growable: false);

    final quickTopics = <({String label, String query, IconData icon, Color color})>[
      (
        label: 'Placements',
        query: PostCategory.placement.displayName,
        icon: Icons.work_outline_rounded,
        color: cfg.colorForCategory(PostCategory.placement),
      ),
      (
        label: 'Achievements',
        query: PostCategory.achievement.displayName,
        icon: Icons.emoji_events_outlined,
        color: cfg.colorForCategory(PostCategory.achievement),
      ),
      (
        label: 'Academic',
        query: PostCategory.academic.displayName,
        icon: Icons.school_outlined,
        color: cfg.colorForCategory(PostCategory.academic),
      ),
      (
        label: 'Gallery',
        query: PostCategory.gallery.displayName,
        icon: Icons.photo_library_outlined,
        color: cfg.colorForCategory(PostCategory.gallery),
      ),
      (
        label: 'Urgent',
        query: PostCategory.urgent.displayName,
        icon: Icons.notifications_active_outlined,
        color: cfg.colorForCategory(PostCategory.urgent),
      ),
      (
        label: 'Workshops',
        query: PostCategory.workshop.displayName,
        icon: Icons.handyman_outlined,
        color: cfg.colorForCategory(PostCategory.workshop),
      ),
    ];

    // Trending: top 3 by engagement
    final trending = [...nonEventPosts]
      ..sort((a, b) => _engagementScore(b).compareTo(_engagementScore(a)));
    final trendingTop = trending.take(3).toList(growable: false);

    // People: real faculty & event hosts from the feed
    final people = <({
      String authorId,
      String name,
      UserRole role,
      String dept,
      String? avatarUrl,
      int postCount,
    })>[];
    final seen = <String>{};
    for (final p in nonEventPosts) {
      if (p.authorRole == UserRole.student) continue;
      if (!seen.add(p.authorName)) continue;
      people.add((
        authorId: p.authorId,
        name: p.authorName,
        role: p.authorRole,
        dept: p.department,
        avatarUrl:
            dataService.getAuthorAvatar(p.authorId, p.authorName) ??
            p.authorAvatarUrl,
        postCount:
            nonEventPosts.where((x) => x.authorName == p.authorName).length,
      ));
    }
    people.sort((a, b) {
      if (a.role != b.role) return a.role == UserRole.faculty ? -1 : 1;
      return b.postCount.compareTo(a.postCount);
    });
    final peopleTop = people.take(4).toList(growable: false);

    return Scaffold(
      body: RefreshIndicator(
        onRefresh: () => _handleRefresh(dataService),
        child: (dataService.isLoading || _isRefreshing)
            ? const FeedSkeleton()
            : CustomScrollView(
          controller: _scrollController,
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            // Search trigger bar
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(16),
                  onTap: () => SearchScreen.open(context),
                  child: IgnorePointer(
                    child: TextField(
                      readOnly: true,
                      decoration: InputDecoration(
                        hintText: 'Search posts, events, scholarships...',
                        prefixIcon: const Icon(Icons.search_rounded),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 12,
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(color: theme.dividerColor),
                        ),
                        filled: true,
                      ),
                    ),
                  ),
                ),
              ),
            ),

            // Quick-explore category pills
            SliverToBoxAdapter(
              child: SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: quickTopics.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final item = quickTopics[index];
                    return Material(
                      color: theme.cardColor,
                      borderRadius: BorderRadius.circular(18),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(18),
                        onTap: () => SearchScreen.open(
                          context,
                          initialQuery: item.query,
                        ),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 11),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(
                              color: isDark
                                  ? theme.dividerColor
                                  : item.color.withValues(alpha: 0.25),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 20,
                                height: 20,
                                decoration: BoxDecoration(
                                  color: item.color.withValues(
                                    alpha: isDark ? 0.2 : 0.12,
                                  ),
                                  shape: BoxShape.circle,
                                ),
                                child: Icon(
                                  item.icon,
                                  size: 12,
                                  color: item.color,
                                ),
                              ),
                              const SizedBox(width: 7),
                              Text(
                                item.label,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: theme.colorScheme.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),

            // Academic Departments — compact horizontal carousel
            const SliverToBoxAdapter(child: SizedBox(height: 18)),
            SliverToBoxAdapter(
              child: _SectionHeader(
                icon: Icons.school_outlined,
                iconColor: cfg.primaryColor,
                title: 'Academic Departments',
                trailingLabel: 'See all',
                onTrailingTap: () =>
                    _showAllDepartmentsSheet(context, cfg, nonEventPosts),
              ),
            ),
            const SliverToBoxAdapter(child: SizedBox(height: 10)),
            SliverToBoxAdapter(
              child: SizedBox(
                height: 112,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: cfg.departments.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 10),
                  itemBuilder: (context, index) {
                    final dept = cfg.departments[index];
                    final color = _deptColor(index);
                    final icon = _deptIcon(index);
                    final stats = _deptStats(nonEventPosts, dept);
                    return _DepartmentCard(
                      department: dept,
                      postCount: stats.posts,
                      facultyCount: stats.faculty,
                      accentColor: color,
                      icon: icon,
                      onTap: () => _openDepartment(dept, color),
                    );
                  },
                ),
              ),
            ),

            // Trending at Campus — horizontal ranked highlight carousel
            if (trendingTop.isNotEmpty) ...[
              const SliverToBoxAdapter(child: SizedBox(height: 22)),
              SliverToBoxAdapter(
                child: _SectionHeader(
                  icon: Icons.local_fire_department_rounded,
                  iconColor: const Color(0xFFF59E0B),
                  title: 'Trending at Campus',
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 10)),
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 214,
                  child: ListView.separated(
                    scrollDirection: Axis.horizontal,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    itemCount: trendingTop.length,
                    separatorBuilder: (_, _) => const SizedBox(width: 12),
                    itemBuilder: (context, index) {
                      final post = trendingTop[index];
                      return _TrendingHighlightCard(
                        rank: index + 1,
                        post: post,
                        categoryColor: cfg.colorForCategory(post.category),
                        onTap: () =>
                            PostDetailScreen.navigateTo(context, post.id),
                      );
                    },
                  ),
                ),
              ),
            ],

            // People to Know
            if (peopleTop.isNotEmpty) ...[
              const SliverToBoxAdapter(child: SizedBox(height: 22)),
              SliverToBoxAdapter(
                child: _SectionHeader(
                  icon: Icons.people_outline_rounded,
                  iconColor: cfg.achievementColor,
                  title: 'People to Know',
                ),
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 10)),
              ...peopleTop.map(
                (person) => SliverToBoxAdapter(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: _PersonCard(
                      name: person.name,
                      department: person.dept,
                      postCount: person.postCount,
                      role: person.role,
                      avatarUrl: person.avatarUrl,
                      onTap: () {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (c) => UserProfileScreen(
                              authorId: person.authorId,
                              authorName: person.name,
                              authorRole: person.role,
                              authorAvatarUrl: person.avatarUrl,
                              department: person.dept,
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],

            const SliverToBoxAdapter(child: SizedBox(height: 32)),
          ],
        ),
      ),
    );
  }
}

class _SectionHeader extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String title;
  final String? trailingLabel;
  final VoidCallback? onTrailingTap;

  const _SectionHeader({
    required this.icon,
    required this.iconColor,
    required this.title,
    this.trailingLabel,
    this.onTrailingTap,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Container(
            width: 28,
            height: 28,
            decoration: BoxDecoration(
              color: iconColor.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 16, color: iconColor),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          if (trailingLabel != null && onTrailingTap != null)
            InkWell(
              borderRadius: BorderRadius.circular(8),
              onTap: onTrailingTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
                child: Text(
                  trailingLabel!,
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

class _DepartmentCard extends StatelessWidget {
  final String department;
  final int postCount;
  final int facultyCount;
  final Color accentColor;
  final IconData icon;
  final VoidCallback onTap;

  const _DepartmentCard({
    required this.department,
    required this.postCount,
    required this.facultyCount,
    required this.accentColor,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;

    return Material(
      color: isDark
          ? accentColor.withValues(alpha: 0.12)
          : theme.cardColor,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          width: 174,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: accentColor.withValues(alpha: 0.28)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: accentColor.withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: Icon(icon, size: 17, color: accentColor),
                  ),
                  const Spacer(),
                  Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: accentColor,
                  ),
                ],
              ),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    department,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    '$postCount posts • $facultyCount faculty',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11,
                      color: theme.colorScheme.onSurfaceVariant,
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
}

class _TrendingHighlightCard extends StatelessWidget {
  final int rank;
  final PostModel post;
  final Color categoryColor;
  final VoidCallback onTap;

  const _TrendingHighlightCard({
    required this.rank,
    required this.post,
    required this.categoryColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final rankColors = [
      const Color(0xFFF5A300),
      const Color(0xFF9AA3AC),
      const Color(0xFFB08D57),
    ];
    final rankColor = rankColors[(rank - 1).clamp(0, rankColors.length - 1)];

    return Material(
      color: theme.cardColor,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: onTap,
        child: Container(
          width: 248,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: theme.dividerColor),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  SizedBox(
                    height: 110,
                    width: double.infinity,
                    child: post.imageUrl != null
                        ? AppImage(
                            source: post.imageUrl,
                            width: double.infinity,
                            height: 110,
                            fit: BoxFit.cover,
                          )
                        : Container(
                            color: categoryColor.withValues(alpha: 0.12),
                            child: Center(
                              child: Icon(
                                Icons.auto_awesome_rounded,
                                size: 32,
                                color: categoryColor,
                              ),
                            ),
                          ),
                  ),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: theme.cardColor.withValues(alpha: 0.94),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: rankColor.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.emoji_events_rounded,
                            size: 13,
                            color: rankColor,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '#$rank',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w800,
                              color: rankColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            post.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            '${post.displayAuthorName} • ${post.department}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Icon(
                            Icons.favorite_border_rounded,
                            size: 13,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${post.likeCount}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Icon(
                            Icons.bookmark_border_rounded,
                            size: 13,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${post.saveCount}',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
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
}

class _PersonCard extends StatelessWidget {
  final String name;
  final String department;
  final int postCount;
  final UserRole role;
  final String? avatarUrl;
  final VoidCallback onTap;

  const _PersonCard({
    required this.name,
    required this.department,
    required this.postCount,
    required this.role,
    required this.avatarUrl,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final isFaculty = role == UserRole.faculty;
    final roleAccent =
        isFaculty ? const Color(0xFFAF52DE) : const Color(0xFF4F46E5);

    return Material(
      color: theme.cardColor,
      borderRadius: BorderRadius.circular(14),
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: theme.dividerColor),
          ),
          child: Row(
            children: [
              ClipOval(
                child: avatarUrl != null && avatarUrl!.isNotEmpty
                    ? AppImage(
                        source: avatarUrl,
                        width: 42,
                        height: 42,
                        fit: BoxFit.cover,
                      )
                    : Container(
                        width: 42,
                        height: 42,
                        color: roleAccent.withValues(
                          alpha: isDark ? 0.2 : 0.12,
                        ),
                        child: Icon(
                          isFaculty
                              ? Icons.school_rounded
                              : Icons.event_available_rounded,
                          size: 20,
                          color: roleAccent,
                        ),
                      ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$department • $postCount post${postCount == 1 ? '' : 's'}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              RoleBadge(role: role, isCompact: true),
              const SizedBox(width: 4),
              Icon(
                Icons.chevron_right_rounded,
                size: 18,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
