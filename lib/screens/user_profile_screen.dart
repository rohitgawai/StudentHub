import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../models/post_model.dart';
import '../models/user_model.dart';
import '../services/mock_data_service.dart';
import '../utils/security_service.dart';
import '../widgets/app_image.dart';
import '../widgets/post_card.dart';
import '../widgets/role_badge.dart';

/// Public Creator / User Profile Screen opened when tapping an author's
/// avatar or name on any post, event, or gallery item.
///
/// Features:
/// - Creator details (Name, Role, Department, Academic Year, Email, MIT ID, Verified badge)
/// - Excludes private mobile numbers and administrative dashboard controls
/// - Interactive Animated Profile Like / Appreciate Button with live count synced to server
/// - Bottom section displaying Liked Posts and Saved Posts
/// - OS-level Anti-Screenshot Protection (FLAG_SECURE like WhatsApp/Banking apps)
class UserProfileScreen extends StatefulWidget {
  final String authorId;
  final String authorName;
  final UserRole authorRole;
  final String? authorAvatarUrl;
  final String? department;
  final String? year;
  final String? email;
  final String? studentOrEmployeeId;

  const UserProfileScreen({
    super.key,
    required this.authorId,
    required this.authorName,
    required this.authorRole,
    this.authorAvatarUrl,
    this.department,
    this.year,
    this.email,
    this.studentOrEmployeeId,
  });

  @override
  State<UserProfileScreen> createState() => _UserProfileScreenState();
}

class _UserProfileScreenState extends State<UserProfileScreen>
    with TickerProviderStateMixin {
  late TabController _tabController;
  late AnimationController _likeAnimController;
  late Animation<double> _likeScaleAnim;

  @override
  void initState() {
    super.initState();
    // Enforce OS-level screenshot restriction (FLAG_SECURE like WhatsApp)
    SecurityService.enableSecureScreen();

    _tabController = TabController(length: 2, vsync: this);
    _likeAnimController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 350),
    );
    // Pull the authoritative appreciation count from the server so it is
    // correct even if the live broadcast was missed while offline/closed.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        final ds = context.read<MockDataService>();
        ds.refreshProfileLikesFor(widget.authorId);
        ds.fetchProfileForCreator(widget.authorId, widget.authorName);
      }
    });
    _likeScaleAnim = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.0, end: 1.25)
            .chain(CurveTween(curve: Curves.easeOut)),
        weight: 40,
      ),
      TweenSequenceItem(
        tween: Tween<double>(begin: 1.25, end: 1.0)
            .chain(CurveTween(curve: Curves.easeIn)),
        weight: 60,
      ),
    ]).animate(_likeAnimController);
  }

  @override
  void dispose() {
    // Release screenshot lock when leaving creator profile
    SecurityService.disableSecureScreen();
    _tabController.dispose();
    _likeAnimController.dispose();
    super.dispose();
  }

  void _onLikeTapped(MockDataService dataService) {
    if (widget.authorId == dataService.currentUser.id ||
        (widget.authorName.isNotEmpty &&
            widget.authorName.trim().toLowerCase() ==
                dataService.currentUser.name.trim().toLowerCase())) {
      return;
    }
    _likeAnimController.forward(from: 0.0);
    dataService.toggleLikeProfile(widget.authorId, widget.authorName);
  }

  void _showAvatarZoomDialog(BuildContext context, String avatarUrl) {
    SecurityService.enableSecureScreen();
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: Container(
          decoration: BoxDecoration(
            color: const Color(0xFF0F172A),
            borderRadius: BorderRadius.circular(24),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.7),
                blurRadius: 24,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                color: const Color(0xFF1E293B),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back, color: Colors.white, size: 20),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        widget.authorName,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.amber.shade900.withValues(alpha: 0.4),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(color: Colors.amber.shade700, width: 0.8),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Icon(Icons.shield_outlined, color: Colors.amber, size: 14),
                          SizedBox(width: 4),
                          Text(
                            'Protected',
                            style: TextStyle(
                              color: Colors.amber,
                              fontSize: 11,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),

              // Image Area with Screenshot Warning / Privacy Overlay
              Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox(
                    width: double.infinity,
                    height: 320,
                    child: avatarUrl.isNotEmpty
                        ? AppImage(
                            source: avatarUrl,
                            fit: BoxFit.cover,
                            errorChild: Container(
                              color: const Color(0xFF334155),
                              child: Center(
                                child: Text(
                                  widget.authorName.isNotEmpty
                                      ? widget.authorName.substring(0, 1).toUpperCase()
                                      : '?',
                                  style: const TextStyle(
                                    fontSize: 80,
                                    fontWeight: FontWeight.w900,
                                    color: Colors.white70,
                                  ),
                                ),
                              ),
                            ),
                          )
                        : Container(
                            color: const Color(0xFF334155),
                            child: Center(
                              child: Text(
                                widget.authorName.isNotEmpty
                                    ? widget.authorName.substring(0, 1).toUpperCase()
                                    : '?',
                                style: const TextStyle(
                                  fontSize: 80,
                                  fontWeight: FontWeight.w900,
                                  color: Colors.white70,
                                ),
                              ),
                            ),
                          ),
                  ),

                  // Watermark Overlay to prevent photo recording
                  Positioned.fill(
                    child: IgnorePointer(
                      child: Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: [
                              Colors.transparent,
                              Colors.black.withValues(alpha: 0.25),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),

              // Anti-Screenshot Alert Banner
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                color: const Color(0xFF0F172A),
                child: Column(
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: const [
                        Icon(Icons.no_photography_outlined, color: Colors.redAccent, size: 18),
                        SizedBox(width: 8),
                        Text(
                          'Screenshots restricted for privacy',
                          style: TextStyle(
                            color: Colors.white70,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'StudentHub enforces hardware screenshot protection for all campus members.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Colors.grey.shade500,
                        fontSize: 11,
                      ),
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
    final dataService = context.watch<MockDataService>();
    final cfg = dataService.config;
    final isMe = widget.authorId == dataService.currentUser.id ||
        (widget.authorName.isNotEmpty &&
            widget.authorName.trim().toLowerCase() ==
                dataService.currentUser.name.trim().toLowerCase());

    final isLiked = dataService.isProfileLiked(widget.authorId);
    final profileLikesCount = dataService.getProfileLikes(widget.authorId);

    final knownProfile = isMe
        ? dataService.currentUser
        : dataService.getKnownProfile(widget.authorId, widget.authorName);

    final fullName = (knownProfile != null && knownProfile.name.trim().isNotEmpty)
        ? knownProfile.name.trim()
        : widget.authorName;

    // Resolve avatar URL
    final resolvedDynamicAvatar = isMe
        ? dataService.currentUser.avatarUrl
        : (dataService.getAuthorAvatar(widget.authorId, widget.authorName) ?? '');
    final avatar = resolvedDynamicAvatar.isNotEmpty
        ? resolvedDynamicAvatar
        : (widget.authorAvatarUrl ?? '');

    // Resolve department, academic year (excluded for faculty), email & ID
    final dept = (knownProfile != null && knownProfile.department.trim().isNotEmpty)
        ? knownProfile.department.trim()
        : ((widget.department != null && widget.department!.trim().isNotEmpty)
            ? widget.department!.trim()
            : 'Department Member');

    String sanitizeYear(String? raw) {
      final y = (raw ?? '').trim();
      final lower = y.toLowerCase();
      if (y.isEmpty ||
          y == 'N/A' ||
          lower == 'all' ||
          lower == 'all academic years' ||
          lower == 'campus student') {
        return '';
      }
      return y;
    }

    final academicYear = widget.authorRole == UserRole.faculty
        ? ''
        : (sanitizeYear(knownProfile?.year).isNotEmpty
            ? sanitizeYear(knownProfile?.year)
            : sanitizeYear(widget.year));

    final email = (knownProfile != null && knownProfile.email.trim().isNotEmpty)
        ? knownProfile.email.trim()
        : (widget.email ?? '');
    final studentId =
        (knownProfile != null && knownProfile.studentOrEmployeeId.trim().isNotEmpty)
            ? knownProfile.studentOrEmployeeId.trim()
            : (widget.studentOrEmployeeId ?? '');

    // Creator's posts & events
    final allPosts = dataService.posts;
    bool isAuthorMatch(PostModel p) {
      if (widget.authorId.isNotEmpty && p.authorId == widget.authorId) return true;
      if (widget.authorName.trim().isNotEmpty &&
          p.authorName.trim().toLowerCase() == widget.authorName.trim().toLowerCase()) {
        return true;
      }
      return false;
    }
    final creatorPosts = allPosts.where((p) => isAuthorMatch(p) && !p.isEvent).toList();
    final creatorEvents = allPosts.where((p) => isAuthorMatch(p) && p.isEvent).toList();

    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_rounded),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: const Text(
          'Creator Profile',
          style: TextStyle(
            fontWeight: FontWeight.w800,
            fontSize: 18,
          ),
        ),
      ),
      body: NestedScrollView(
        headerSliverBuilder: (context, innerBoxIsScrolled) => [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 6),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                decoration: BoxDecoration(
                  color: isDark ? const Color(0xFF121212) : Colors.white,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: isDark ? const Color(0xFF262626) : Colors.grey.shade200,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: isDark ? 0.25 : 0.04),
                      blurRadius: 10,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  children: [
                    // Avatar with Zoom Tap & Verified Badge
                    Stack(
                      alignment: Alignment.bottomRight,
                      children: [
                        GestureDetector(
                          onTap: () {
                            _showAvatarZoomDialog(context, avatar);
                          },
                          child: Container(
                            padding: const EdgeInsets.all(2.5),
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: cfg.primaryColor.withValues(alpha: 0.4),
                                width: 2,
                              ),
                            ),
                            child: CircleAvatar(
                              radius: 36,
                              backgroundColor: isDark
                                  ? const Color(0xFF18181B)
                                  : const Color(0xFFF1F5F9),
                              child: ClipOval(
                                child: avatar.isNotEmpty
                                    ? AppImage(
                                        source: avatar,
                                        fit: BoxFit.cover,
                                        width: 72,
                                        height: 72,
                                        errorChild: Text(
                                          widget.authorName.isNotEmpty
                                              ? widget.authorName.substring(0, 1).toUpperCase()
                                              : '?',
                                          style: TextStyle(
                                            fontSize: 26,
                                            fontWeight: FontWeight.w900,
                                            color: isDark ? Colors.white70 : const Color(0xFF334155),
                                          ),
                                        ),
                                      )
                                    : Text(
                                        widget.authorName.isNotEmpty
                                            ? widget.authorName.substring(0, 1).toUpperCase()
                                            : '?',
                                        style: TextStyle(
                                          fontSize: 26,
                                          fontWeight: FontWeight.w900,
                                          color: isDark ? Colors.white70 : const Color(0xFF334155),
                                        ),
                                      ),
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          bottom: 1,
                          right: 1,
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: const Color(0xFF2563EB),
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: isDark ? const Color(0xFF121212) : Colors.white,
                                width: 1.5,
                              ),
                            ),
                            child: const Icon(
                              Icons.verified_rounded,
                              size: 13,
                              color: Colors.white,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),

                    // Name (always full entered name on creator profile)
                    Text(
                      fullName,
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w900,
                        color: isDark ? Colors.white : const Color(0xFF0F172A),
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 4),

                    // Role Badge
                    RoleBadge(role: widget.authorRole),
                    const SizedBox(height: 8),

                    // Department & Year Tag Pills
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      alignment: WrapAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: isDark ? const Color(0xFF18181B) : const Color(0xFFF1F5F9),
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isDark ? const Color(0xFF262626) : const Color(0xFFE2E8F0),
                              width: 0.8,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(Icons.school_rounded,
                                  size: 13,
                                  color: isDark ? const Color(0xFFA1A1AA) : const Color(0xFF475569)),
                              const SizedBox(width: 4),
                              Text(
                                dept,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: isDark ? const Color(0xFFE4E4E7) : const Color(0xFF334155),
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (academicYear.isNotEmpty &&
                            academicYear != 'N/A' &&
                            academicYear.toLowerCase() != 'all' &&
                            academicYear.toLowerCase() != 'all academic years' &&
                            academicYear.toLowerCase() != 'campus student')
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: isDark ? const Color(0xFF18181B) : const Color(0xFFF1F5F9),
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: isDark ? const Color(0xFF262626) : const Color(0xFFE2E8F0),
                                width: 0.8,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.calendar_month_outlined,
                                    size: 13,
                                    color: isDark ? Colors.grey.shade400 : const Color(0xFF475569)),
                                const SizedBox(width: 4),
                                Text(
                                  academicYear,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: isDark ? Colors.grey.shade300 : const Color(0xFF334155),
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),

                    if (studentId.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        'ID: $studentId',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w600,
                          color: isDark ? Colors.grey.shade400 : Colors.grey.shade600,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ],

                    if (email.isNotEmpty) ...[
                      const SizedBox(height: 3),
                      Text(
                        email,
                        style: TextStyle(
                          fontSize: 11.5,
                          color: isDark ? Colors.grey.shade400 : Colors.grey.shade500,
                        ),
                      ),
                    ],

                    const SizedBox(height: 12),

                    // If viewing own profile: show dedicated read-only Appreciations Count badge
                    // If viewing another creator's profile: show interactive animated Appreciate button
                    if (isMe) ...[
                      Container(
                        width: double.infinity,
                        constraints: const BoxConstraints(maxWidth: 260),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          color: isDark
                              ? const Color(0xFFE11D48).withValues(alpha: 0.15)
                              : const Color(0xFFFFF1F2),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: isDark
                                ? const Color(0xFFE11D48).withValues(alpha: 0.4)
                                : const Color(0xFFFDA4AF),
                            width: 1.2,
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.favorite_rounded,
                              color: Color(0xFFE11D48),
                              size: 16,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                '$profileLikesCount Appreciations',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFFE11D48),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ] else ...[
                      // Animated Profile Like / Appreciate Button
                      ScaleTransition(
                        scale: _likeScaleAnim,
                        child: Container(
                          width: double.infinity,
                          constraints: const BoxConstraints(maxWidth: 260),
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                              backgroundColor: isLiked
                                  ? (isDark
                                      ? const Color(0xFFE11D48).withValues(alpha: 0.2)
                                      : const Color(0xFFFFF1F2))
                                  : cfg.primaryColor,
                              foregroundColor: isLiked ? const Color(0xFFE11D48) : Colors.white,
                              elevation: isLiked ? 0 : 2,
                              side: isLiked
                                  ? BorderSide(
                                      color: isDark
                                          ? const Color(0xFFE11D48).withValues(alpha: 0.5)
                                          : const Color(0xFFFDA4AF),
                                      width: 1.2,
                                    )
                                  : BorderSide.none,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(14),
                              ),
                            ),
                            onPressed: () => _onLikeTapped(dataService),
                            icon: Icon(
                              isLiked ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                              color: isLiked ? const Color(0xFFE11D48) : Colors.white,
                              size: 18,
                            ),
                            label: Text(
                              isLiked
                                  ? 'Appreciated ($profileLikesCount)'
                                  : 'Appreciate ($profileLikesCount)',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: isLiked ? const Color(0xFFE11D48) : Colors.white,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),

          // Pinned Tab Bar for Creator Posts & Events
          SliverPersistentHeader(
            pinned: true,
            delegate: _CreatorTabBarDelegate(
              tabBar: TabBar(
                controller: _tabController,
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                indicator: BoxDecoration(
                  color: cfg.primaryColor.withValues(alpha: isDark ? 0.2 : 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: cfg.primaryColor.withValues(alpha: isDark ? 0.5 : 0.25),
                    width: 1,
                  ),
                ),
                labelColor: cfg.primaryColor,
                unselectedLabelColor: isDark ? Colors.grey.shade400 : const Color(0xFF64748B),
                labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
                unselectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                tabs: [
                  Tab(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.grid_view_rounded, size: 15),
                        const SizedBox(width: 7),
                        Text('Posts (${creatorPosts.length})'),
                      ],
                    ),
                  ),
                  Tab(
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.event_available_rounded, size: 15),
                        const SizedBox(width: 7),
                        Text('Events (${creatorEvents.length})'),
                      ],
                    ),
                  ),
                ],
              ),
              isDark: isDark,
            ),
          ),
        ],
        body: TabBarView(
          controller: _tabController,
          children: [
            // Creator's Posts Tab
            _buildPostList(
              context,
              posts: creatorPosts,
              cfg: cfg,
              dataService: dataService,
              emptyMessage: 'No posts published yet.',
              emptyIcon: Icons.article_outlined,
            ),

            // Creator's Events Tab
            _buildPostList(
              context,
              posts: creatorEvents,
              cfg: cfg,
              dataService: dataService,
              emptyMessage: 'No events hosted yet.',
              emptyIcon: Icons.event_seat_outlined,
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPostList(
    BuildContext context, {
    required List<PostModel> posts,
    required dynamic cfg,
    required MockDataService dataService,
    required String emptyMessage,
    required IconData emptyIcon,
  }) {
    if (posts.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(emptyIcon, size: 48, color: Colors.grey.shade400),
            const SizedBox(height: 10),
            Text(
              emptyMessage,
              style: TextStyle(fontSize: 13, color: Colors.grey.shade600),
            ),
          ],
        ),
      );
    }

    return ListView.builder(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.only(top: 4, bottom: 24),
      itemCount: posts.length,
      itemBuilder: (context, index) {
        final post = posts[index];
        final user = dataService.currentUser;
        return PostCard(
          post: post,
          config: cfg,
          isSaved: user.savedPostIds.contains(post.id),
          isRegistered: user.registeredEventIds.contains(post.id),
          isCongratulated: user.congratulatedPostIds.contains(post.id),
          isLiked: user.likedPostIds.contains(post.id),
          currentUserId: user.id,
          onToggleSave: () => dataService.toggleSavePost(post.id),
          onToggleRegister: () => dataService.toggleEventRegistration(post.id),
          onToggleCongratulate: () => dataService.toggleCongratulate(post.id),
          onToggleLike: () => dataService.toggleLikePost(post.id),
        );
      },
    );
  }
}

class _CreatorTabBarDelegate extends SliverPersistentHeaderDelegate {
  final TabBar tabBar;
  final bool isDark;

  _CreatorTabBarDelegate({required this.tabBar, required this.isDark});

  @override
  double get minExtent => 52;

  @override
  double get maxExtent => 52;

  @override
  Widget build(BuildContext context, double shrinkOffset, bool overlapsContent) {
    return Container(
      color: Theme.of(context).scaffoldBackgroundColor,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      child: Container(
        padding: const EdgeInsets.fromLTRB(4, 2, 4, 2),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF1E293B) : Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(
            color: isDark ? const Color(0xFF334155) : Colors.grey.shade200,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: isDark ? 0.2 : 0.03),
              blurRadius: 4,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: tabBar,
      ),
    );
  }

  @override
  bool shouldRebuild(covariant _CreatorTabBarDelegate oldDelegate) {
    return oldDelegate.tabBar != tabBar || oldDelegate.isDark != isDark;
  }
}
