import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/post_model.dart';
import '../models/user_model.dart';
import '../services/mock_data_service.dart';
import '../widgets/app_toast.dart';
import '../widgets/post_card.dart';

/// Dedicated full-page feed for a single academic department.
/// Deliberately omits any search bar to keep the view focused on browsing
/// that department's posts and category filters.
class DepartmentFeedScreen extends StatefulWidget {
  final String departmentName;
  final Color? accentColor;

  const DepartmentFeedScreen({
    super.key,
    required this.departmentName,
    this.accentColor,
  });

  static Future<void> open(
    BuildContext context, {
    required String departmentName,
    Color? accentColor,
  }) {
    return Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => DepartmentFeedScreen(
          departmentName: departmentName,
          accentColor: accentColor,
        ),
      ),
    );
  }

  @override
  State<DepartmentFeedScreen> createState() => _DepartmentFeedScreenState();
}

class _DepartmentFeedScreenState extends State<DepartmentFeedScreen> {
  PostCategory? _selectedCategory;

  static const List<PostCategory> _filterCategories = [
    PostCategory.academic,
    PostCategory.placement,
    PostCategory.achievement,
    PostCategory.announcement,
    PostCategory.workshop,
    PostCategory.urgent,
  ];

  Future<void> _handleRefresh(MockDataService dataService) async {
    final success = await dataService.refreshFeed();
    if (!mounted) return;
    if (success) {
      AppToast.showSuccess(context, '${widget.departmentName} refreshed');
    } else {
      AppToast.showWarning(context, 'No internet · Showing cached posts');
    }
  }

  @override
  Widget build(BuildContext context) {
    final dataService = context.watch<MockDataService>();
    final cfg = dataService.config;
    final user = dataService.currentUser;
    final theme = Theme.of(context);
    final accent =
        widget.accentColor ?? cfg.colorForCategory(PostCategory.academic);

    final basePosts = dataService.posts.where((p) {
      if (dataService.isPostHidden(p.id) || p.isEvent || !dataService.matchesYear(p)) {
        return false;
      }
      return MockDataService.normalizeDepartment(p.department) ==
              MockDataService.normalizeDepartment(widget.departmentName) ||
          MockDataService.isAllDepartments(p.department);
    }).toList()
      ..sort((a, b) => b.feedTimestamp.compareTo(a.feedTimestamp));

    final facultyCount = basePosts
        .where((p) => p.authorRole == UserRole.faculty)
        .map((p) => p.authorName)
        .toSet()
        .length;

    final visiblePosts = _selectedCategory == null
        ? basePosts
        : basePosts
            .where((p) => p.category == _selectedCategory)
            .toList(growable: false);

    final savedIds = user.savedPostIds.toSet();
    final registeredIds = user.registeredEventIds.toSet();
    final congratulatedIds = user.congratulatedPostIds.toSet();
    final likedIds = user.likedPostIds.toSet();

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              widget.departmentName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16.5, fontWeight: FontWeight.w700),
            ),
            Text(
              '${basePosts.length} posts • $facultyCount faculty',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w500,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => _handleRefresh(dataService),
        child: CustomScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          slivers: [
            const SliverToBoxAdapter(child: SizedBox(height: 10)),

            // Category filter chips
            SliverToBoxAdapter(
              child: SizedBox(
                height: 44,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
                  children: [
                    _CategoryFilterChip(
                      label: 'All',
                      selected: _selectedCategory == null,
                      accent: accent,
                      onTap: () => setState(() => _selectedCategory = null),
                    ),
                    ..._filterCategories.map((cat) {
                      final catColor = cfg.colorForCategory(cat);
                      return Padding(
                        padding: const EdgeInsets.only(left: 8),
                        child: _CategoryFilterChip(
                          label: cat.displayName,
                          selected: _selectedCategory == cat,
                          accent: catColor,
                          onTap: () => setState(() {
                            _selectedCategory =
                                _selectedCategory == cat ? null : cat;
                          }),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),

            const SliverToBoxAdapter(child: SizedBox(height: 6)),

            if (visiblePosts.isEmpty)
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 48),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.inbox_outlined,
                          size: 44,
                          color: theme.colorScheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          _selectedCategory == null
                              ? 'No posts from this department yet'
                              : 'No ${_selectedCategory!.displayName.toLowerCase()} posts here',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: theme.colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (_selectedCategory != null) ...[
                          const SizedBox(height: 12),
                          TextButton(
                            onPressed: () =>
                                setState(() => _selectedCategory = null),
                            child: const Text('Reset filter'),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              )
            else
              SliverList.builder(
                itemCount: visiblePosts.length,
                itemBuilder: (context, index) {
                  final post = visiblePosts[index];
                  return PostCard(
                    post: post,
                    config: cfg,
                    isSaved: savedIds.contains(post.id),
                    isRegistered: registeredIds.contains(post.id),
                    isCongratulated: congratulatedIds.contains(post.id),
                    isLiked: likedIds.contains(post.id),
                    currentUserId: user.id,
                    onToggleSave: () => dataService.toggleSavePost(post.id),
                    onToggleRegister: () =>
                        dataService.toggleEventRegistration(post.id),
                    onToggleCongratulate: () =>
                        dataService.toggleCongratulate(post.id),
                    onToggleLike: () => dataService.toggleLikePost(post.id),
                  );
                },
              ),

            const SliverToBoxAdapter(child: SizedBox(height: 24)),
          ],
        ),
      ),
    );
  }
}

class _CategoryFilterChip extends StatelessWidget {
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;

  const _CategoryFilterChip({
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: selected ? accent.withValues(alpha: 0.14) : theme.cardColor,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        borderRadius: BorderRadius.circular(20),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? accent : theme.dividerColor,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
              color: selected ? accent : theme.colorScheme.onSurface,
            ),
          ),
        ),
      ),
    );
  }
}
