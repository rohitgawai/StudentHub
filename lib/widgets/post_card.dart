import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import '../config/app_config.dart';
import '../models/form_models.dart';
import '../models/post_model.dart';
import '../models/user_model.dart';
import '../services/mock_data_service.dart';
import '../screens/form_fill_screen.dart';
import '../utils/date_formatter.dart';
import '../utils/external_links.dart';
import 'role_badge.dart';
import 'pdf_viewer_modal.dart';
import 'app_image.dart';
import 'app_toast.dart';
import 'gallery_viewer_modal.dart';
import 'post_image_zoom_modal.dart';
import 'cancel_registration_dialog.dart';
import '../screens/user_profile_screen.dart';

/// A post card that stays decoupled from the data service, owning the
/// micro-interactions: press-lift, animated save/like/congratulate, balanced
/// campus-feed aspect ratio images, distinct category designs, and type-aware smart action bars.
class PostCard extends StatefulWidget {
  final PostModel post;
  final AppConfig config;
  final bool isSaved;
  final bool isRegistered;
  final bool isCongratulated;
  final bool isLiked;
  final String? currentUserId;
  final VoidCallback? onToggleSave;
  final VoidCallback? onToggleRegister;
  final VoidCallback? onToggleCongratulate;
  final VoidCallback? onToggleLike;

  /// When set, the owner's "N registered" chip becomes tappable and opens the
  /// registrant list (wired by the host/faculty dashboards).
  final VoidCallback? onViewRegistrants;

  const PostCard({
    super.key,
    required this.post,
    required this.config,
    required this.isSaved,
    required this.isRegistered,
    this.isCongratulated = false,
    this.isLiked = false,
    this.currentUserId,
    this.onToggleSave,
    this.onToggleRegister,
    this.onToggleCongratulate,
    this.onToggleLike,
    this.onViewRegistrants,
  });

  @override
  State<PostCard> createState() => _PostCardState();
}

class _PostCardState extends State<PostCard> {
  bool _pressed = false;
  bool _resourcesExpanded = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      try {
        context.read<MockDataService>().recordPostView(widget.post.id);
      } catch (_) {}
    });
  }

  Color get _categoryColor =>
      widget.config.colorForCategory(widget.post.category);

  bool get _isEvent => widget.post.isEvent;
  bool get _isWorkshop => widget.post.category == PostCategory.workshop;
  bool get _isGallery => widget.post.category == PostCategory.gallery;
  bool get _isAchievement => widget.post.category == PostCategory.achievement;

  void _copyPostLink(BuildContext context) {
    final link = AppConfig.postShareUrl(
      widget.post.id,
      isEvent: _isEvent,
      isGallery: _isGallery,
    );
    Clipboard.setData(ClipboardData(text: link));
    _showActionFeedback(
      context,
      'Link copied to clipboard',
      Icons.link_rounded,
      const Color(0xFF4F46E5),
    );
  }

  void _toggleHidePost(BuildContext context) {
    final dataService = context.read<MockDataService>();
    final postId = widget.post.id;
    final wasHidden = dataService.isPostHidden(postId);

    if (wasHidden) {
      dataService.unhidePost(postId);
      _showActionFeedback(
        context,
        'Post unhidden and restored to feed',
        Icons.visibility_outlined,
        const Color(0xFF059669),
      );
      return;
    }

    dataService.hidePost(postId);
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: const Row(
          children: [
            Icon(Icons.visibility_off_outlined, color: Colors.white, size: 18),
            SizedBox(width: 10),
            Expanded(
              child: Text(
                'Post hidden from your feed',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF1E293B),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 4),
        action: SnackBarAction(
          label: 'Undo',
          textColor: const Color(0xFF818CF8),
          onPressed: () {
            dataService.unhidePost(postId);
          },
        ),
      ),
    );
  }

  void _showReportPostDialog(BuildContext context) {
    const reasons = [
      'Spam or misleading',
      'Inappropriate or offensive content',
      'Harassment or hate speech',
      'Misinformation / fake notice',
      'Other',
    ];
    String selectedReason = reasons.first;
    final detailsController = TextEditingController();
    bool submitting = false;

    showDialog(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          return AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
            title: const Row(
              children: [
                Icon(Icons.flag_rounded, color: Color(0xFFE11D48), size: 22),
                SizedBox(width: 8),
                Text(
                  'Report Post',
                  style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
                ),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Why are you reporting this post?',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 8),
                  RadioGroup<String>(
                    groupValue: selectedReason,
                    onChanged: (val) {
                      if (!submitting && val != null) {
                        setDialogState(() => selectedReason = val);
                      }
                    },
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: reasons
                          .map(
                            (reason) => RadioListTile<String>(
                              value: reason,
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              title: Text(
                                reason,
                                style: const TextStyle(fontSize: 13),
                              ),
                            ),
                          )
                          .toList(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: detailsController,
                    enabled: !submitting,
                    maxLines: 2,
                    decoration: InputDecoration(
                      hintText: 'Additional details (optional)',
                      hintStyle: const TextStyle(fontSize: 12.5),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: submitting ? null : () => Navigator.of(dialogCtx).pop(),
                child: const Text('Cancel'),
              ),
              ElevatedButton(
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFE11D48),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
                onPressed: submitting
                    ? null
                    : () async {
                        setDialogState(() => submitting = true);
                        final extra = detailsController.text.trim();
                        final fullReason = extra.isEmpty
                            ? selectedReason
                            : '$selectedReason — $extra';
                        final dataService = context.read<MockDataService>();
                        final ok = await dataService.reportPost(
                          widget.post,
                          fullReason,
                        );
                        if (dialogCtx.mounted) {
                          Navigator.of(dialogCtx).pop();
                        }
                        if (context.mounted) {
                          final now = DateTime.now();
                          final dateStr =
                              '${now.day}/${now.month}/${now.year}';
                          final rawTitle = widget.post.title.trim();
                          final shortTitle = rawTitle.length > 36
                              ? '${rawTitle.substring(0, 36).trim()}...'
                              : (rawTitle.isEmpty ? 'Post' : rawTitle);
                          _showActionFeedback(
                            context,
                            ok
                                ? 'Reported "$shortTitle" ($dateStr) for admin review'
                                : 'Could not submit report. Try again.',
                            ok ? Icons.flag_rounded : Icons.error_outline,
                            ok ? const Color(0xFF059669) : const Color(0xFFE11D48),
                          );
                        }
                      },
                child: submitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Text(
                        'Submit Report',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
              ),
            ],
          );
        },
      ),
    );
  }

  void _showPostOptionsSheet(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final dataService = context.read<MockDataService>();
    final isHidden = dataService.isPostHidden(widget.post.id);
    final isAuthor =
        widget.post.authorId.isNotEmpty &&
        widget.post.authorId == dataService.currentUser.id;

    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Theme.of(context).cardColor,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 10),
                  decoration: BoxDecoration(
                    color: isDark ? Colors.grey.shade700 : Colors.grey.shade300,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                if (isAuthor)
                  ListTile(
                    leading: Icon(
                      Icons.repeat_rounded,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                    title: const Text(
                      'Repost',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                    ),
                    subtitle: const Text(
                      'Bring this post back to the top of the feed',
                      style: TextStyle(fontSize: 12),
                    ),
                    onTap: () async {
                      Navigator.of(sheetCtx).pop();
                      final ok = await dataService.repostPost(widget.post.id);
                      if (ok && context.mounted) {
                        AppToast.showSuccess(context, 'Reposted to top of feed');
                      }
                    },
                  ),
                if (_isEvent)
                  ListTile(
                    leading: Icon(
                      Icons.ios_share_rounded,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                    title: const Text(
                      'Share Post',
                      style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                    ),
                    subtitle: const Text(
                      'Share this post with others',
                      style: TextStyle(fontSize: 12),
                    ),
                    onTap: () {
                      Navigator.of(sheetCtx).pop();
                      _sharePostDynamic(context);
                    },
                  ),
                ListTile(
                  leading: Icon(
                    Icons.link_rounded,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                  title: const Text(
                    'Copy Link',
                    style: TextStyle(fontWeight: FontWeight.w600, fontSize: 15),
                  ),
                  subtitle: const Text(
                    'Copy post link to clipboard',
                    style: TextStyle(fontSize: 12),
                  ),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _copyPostLink(context);
                  },
                ),
                ListTile(
                  leading: Icon(
                    isHidden
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    color: isDark ? Colors.white : const Color(0xFF0F172A),
                  ),
                  title: Text(
                    isHidden ? 'Unhide Post' : 'Hide Post',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                    ),
                  ),
                  subtitle: Text(
                    isHidden
                        ? 'Restore this post back to your feed'
                        : 'You can unhide it anytime from Profile → Hidden Posts',
                    style: const TextStyle(fontSize: 12),
                  ),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _toggleHidePost(context);
                  },
                ),
                ListTile(
                  leading: const Icon(
                    Icons.flag_outlined,
                    color: Color(0xFFE11D48),
                  ),
                  title: const Text(
                    'Report Post',
                    style: TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      color: Color(0xFFE11D48),
                    ),
                  ),
                  subtitle: const Text(
                    'Flag inappropriate or misleading content for admin review',
                    style: TextStyle(fontSize: 12),
                  ),
                  onTap: () {
                    Navigator.of(sheetCtx).pop();
                    _showReportPostDialog(context);
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  void _sharePostDynamic(BuildContext context) {
    final post = widget.post;
    final shareUrl = AppConfig.postShareUrl(
      post.id,
      isEvent: post.isEvent,
      isGallery: _isGallery,
    );
    final String shareText = '''
📢 ${post.title}

${post.description}

🏫 Department: ${post.department}
${post.isEvent && post.venue != null ? "📍 Venue: ${post.venue}\n" : ""}${post.isEvent && post.eventDate != null ? "📅 Event Date: ${_formatEventDate(post.eventDate!)}\n" : ""}
📲 Open on StudentHub: $shareUrl
''';

    Share.share(shareText, subject: post.title);
  }

  void _showActionFeedback(BuildContext context, String message, IconData icon, Color color) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            Icon(icon, color: Colors.white, size: 18),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                message,
                style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
              ),
            ),
          ],
        ),
        backgroundColor: color,
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final post = widget.post;
    final categoryColor = _categoryColor;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0.0, end: 1.0),
      duration: const Duration(milliseconds: 280),
      curve: Curves.easeOut,
      builder: (context, opacity, child) => Opacity(
        opacity: opacity,
        child: child,
      ),
      child: RepaintBoundary(
      child: Listener(
        onPointerDown: (_) => setState(() => _pressed = true),
        onPointerUp: (_) => setState(() => _pressed = false),
        onPointerCancel: (_) => setState(() => _pressed = false),
        child: AnimatedScale(
          scale: _pressed ? 0.985 : 1.0,
          duration: const Duration(milliseconds: 130),
          curve: Curves.easeOut,
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 130),
            margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
            decoration: BoxDecoration(
              color: Theme.of(context).cardColor,
              borderRadius: BorderRadius.circular(20),
              boxShadow: [
                BoxShadow(
                  color: post.isUrgent
                      ? widget.config.urgentColor.withValues(
                          alpha: _pressed ? 0.35 : 0.2,
                        )
                      : (_isAchievement
                          ? const Color(0xFFF59E0B).withValues(alpha: 0.18)
                          : (_isGallery
                              ? const Color(0xFF0284C7).withValues(alpha: 0.14)
                              : Colors.black.withValues(
                                  alpha: _pressed ? (isDark ? 0.3 : 0.08) : (isDark ? 0.2 : 0.035),
                                ))),
                  blurRadius: post.isUrgent ? 16 : (_pressed ? 16 : 12),
                  offset: const Offset(0, 3),
                ),
              ],
              border: Border.all(
                color: isDark
                    ? (_isAchievement
                        ? const Color(0xFFF59E0B).withValues(alpha: 0.5)
                        : (_isGallery
                            ? const Color(0xFF0284C7).withValues(alpha: 0.5)
                            : (_isWorkshop
                                ? const Color(0xFF6366F1).withValues(alpha: 0.5)
                                : const Color(0xFF334155))))
                    : (_isAchievement
                        ? const Color(0xFFFDE68A)
                        : (_isGallery
                            ? const Color(0xFFBAE6FD)
                            : (_isWorkshop
                                ? const Color(0xFFE0E7FF)
                                : Colors.grey.shade200))),
                width: (_isAchievement || _isGallery) ? 1.5 : 1,
              ),
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Author Info Header
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            GestureDetector(
                              onTap: () {
                                Navigator.push(
                                  context,
                                  MaterialPageRoute(
                                    builder: (c) => UserProfileScreen(
                                      authorId: post.authorId,
                                      authorName: post.displayAuthorName,
                                      authorRole: post.authorRole,
                                      authorAvatarUrl: post.authorAvatarUrl,
                                      department: post.department,
                                      year: post.targetYear,
                                    ),
                                  ),
                                );
                              },
                              child: CircleAvatar(
                                radius: 19,
                                backgroundColor: isDark
                                    ? const Color(0xFF334155)
                                    : const Color(0xFFF1F5F9),
                                child: ClipOval(
                                  child: Builder(
                                    builder: (context) {
                                      final dataService = Provider.of<MockDataService>(context, listen: true);
                                      final authorAvatar = dataService.getAuthorAvatar(post.authorId, post.authorName);
                                      final avatarUrl = (authorAvatar != null && authorAvatar.isNotEmpty)
                                          ? authorAvatar
                                          : (post.authorAvatarUrl ?? '');

                                      if (avatarUrl.isNotEmpty) {
                                        return AppImage(
                                          key: ValueKey(avatarUrl),
                                          source: avatarUrl,
                                          fit: BoxFit.cover,
                                          width: 38,
                                          height: 38,
                                          errorChild: Text(
                                            post.authorName.isNotEmpty
                                                ? post.authorName.substring(0, 1).toUpperCase()
                                                : '?',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              color: isDark ? Colors.white : const Color(0xFF334155),
                                              fontSize: 13,
                                            ),
                                          ),
                                        );
                                      }
                                      return Text(
                                        post.authorName.isNotEmpty
                                            ? post.authorName.substring(0, 1).toUpperCase()
                                            : '?',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: isDark ? Colors.white : const Color(0xFF334155),
                                          fontSize: 13,
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: GestureDetector(
                                onTap: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (c) => UserProfileScreen(
                                        authorId: post.authorId,
                                        authorName: post.displayAuthorName,
                                        authorRole: post.authorRole,
                                        authorAvatarUrl: post.authorAvatarUrl,
                                        department: post.department,
                                        year: post.targetYear,
                                      ),
                                    ),
                                  );
                                },
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            post.displayAuthorName,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w500,
                                              fontSize: 13.5,
                                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                                              height: 1.2,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (post.authorRole != UserRole.student) ...[
                                          const SizedBox(width: 4),
                                          RoleBadge(
                                            role: post.authorRole,
                                            isCompact: true,
                                          ),
                                        ],
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      children: [
                                        Flexible(
                                          child: Text(
                                            '${post.department} • ${_formatTimestamp(post.timestamp)}',
                                            style: TextStyle(
                                              fontSize: 11.5,
                                              color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
                                              fontWeight: FontWeight.w400,
                                              height: 1.2,
                                            ),
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                        if (post.repostedAt != null) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 6,
                                              vertical: 1.5,
                                            ),
                                            decoration: BoxDecoration(
                                              color: isDark
                                                  ? const Color(0xFF1E293B)
                                                  : const Color(0xFFEFF6FF),
                                              borderRadius: BorderRadius.circular(6),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Icon(
                                                  Icons.repeat_rounded,
                                                  size: 11,
                                                  color: isDark
                                                      ? const Color(0xFF93C5FD)
                                                      : const Color(0xFF2563EB),
                                                ),
                                                const SizedBox(width: 3),
                                                Text(
                                                  'Reposted',
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w600,
                                                    color: isDark
                                                        ? const Color(0xFF93C5FD)
                                                        : const Color(0xFF2563EB),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            IconButton(
                              icon: Icon(
                                Icons.more_vert_rounded,
                                size: 20,
                                color: isDark
                                    ? const Color(0xFF94A3B8)
                                    : const Color(0xFF64748B),
                              ),
                              tooltip: 'Post options',
                              padding: EdgeInsets.zero,
                              constraints: const BoxConstraints(
                                minWidth: 32,
                                minHeight: 32,
                              ),
                              onPressed: () => _showPostOptionsSheet(context),
                            ),
                          ],
                        ),

                        const SizedBox(height: 8),

                        // Post Title
                        if (post.title.isNotEmpty) ...[
                          Text(
                            post.title,
                            style: TextStyle(
                              fontSize: 14.0,
                              fontWeight: FontWeight.w600,
                              color: isDark ? Colors.white : const Color(0xFF0F172A),
                              height: 1.25,
                            ),
                          ),
                        ],

                        // Post Description
                        if (post.description.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          _ExpandableDescription(text: post.description),
                        ],

                        // Gallery & Cover Images — Render both remote URLs and local/data URIs immediately
                        Builder(
                          builder: (context) {
                            final validGallery = post.imageUrls
                                .where((u) => u.trim().isNotEmpty)
                                .toList();
                            final hasValidCover = post.imageUrl != null &&
                                post.imageUrl!.trim().isNotEmpty;

                            if (_isGallery && validGallery.isNotEmpty) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 10),
                                  _GalleryCarousel(images: validGallery),
                                ],
                              );
                            } else if (hasValidCover) {
                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const SizedBox(height: 10),
                                  GestureDetector(
                                    onTap: () {
                                      final fullImage =
                                          (post.originalImageUrl != null &&
                                                  post.originalImageUrl!
                                                      .trim()
                                                      .isNotEmpty)
                                              ? post.originalImageUrl!
                                              : post.imageUrl!;
                                      showPostImageZoomModal(
                                        context,
                                        imageUrl: fullImage,
                                        title: post.title,
                                        category: post.category,
                                        authorName: post.displayAuthorName,
                                        department: post.department,
                                      );
                                    },
                                    child: LayoutBuilder(
                                      builder: (context, constraints) {
                                        final mediaHeight = _isEvent
                                            ? math.min(
                                                constraints.maxWidth / 2.8,
                                                165.0,
                                              )
                                            : math.min(
                                                constraints.maxWidth / (16 / 10),
                                                220.0,
                                              );
                                        return SizedBox(
                                          width: double.infinity,
                                          height: mediaHeight,
                                          child: Container(
                                            decoration: BoxDecoration(
                                              borderRadius: BorderRadius.circular(14),
                                              color: const Color(0xFFF1F5F9),
                                            ),
                                            clipBehavior: Clip.antiAlias,
                                            child: Stack(
                                              fit: StackFit.expand,
                                              children: [
                                                AppImage(
                                                  source: post.imageUrl!,
                                                  height: double.infinity,
                                                  width: double.infinity,
                                                  fit: BoxFit.cover,
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ),
                                ],
                              );
                            }
                            return const SizedBox.shrink();
                          },
                        ),

                        // Event & Workshop Details Box
                        if (post.isEvent) ...[
                          const SizedBox(height: 10),
                          _buildEventDetailsBox(post, categoryColor, isDark),
                        ],

                        // Compact Additional Resources (PDFs & external links).
                        // For events, links only appear alongside a registration
                        // form (the form takes priority on Register); link-only
                        // events surface their link through the Register button.
                        if (post.attachments.isNotEmpty ||
                            (post.links.isNotEmpty &&
                                (!_isEvent || post.form != null))) ...[
                          const SizedBox(height: 10),
                          _buildAdditionalResourcesSection(
                            context,
                            post.attachments,
                            (!_isEvent || post.form != null)
                                ? post.links
                                : const <PostLink>[],
                            post.category == PostCategory.urgent
                                ? widget.config.urgentColor
                                : widget.config.eventColor,
                            isDark,
                          ),
                        ],

                        // Response form attached to a post
                        if (!_isEvent && post.form != null && post.form!.title.trim().isNotEmpty && post.form!.fields.isNotEmpty) ...[
                          const SizedBox(height: 10),
                          InkWell(
                            onTap: () => openRegistrationForm(context, post),
                            borderRadius: BorderRadius.circular(14),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 12,
                              ),
                              decoration: BoxDecoration(
                                color: isDark
                                    ? const Color(0xFF0A0A0A)
                                    : categoryColor.withValues(alpha: 0.08),
                                borderRadius: BorderRadius.circular(14),
                                border: Border.all(
                                  color: isDark
                                      ? const Color(0xFF262626)
                                      : categoryColor.withValues(alpha: 0.3),
                                ),
                              ),
                              child: Row(
                                children: [
                                  Container(
                                    padding: const EdgeInsets.all(8),
                                    decoration: BoxDecoration(
                                      color: categoryColor.withValues(alpha: isDark ? 0.25 : 0.15),
                                      shape: BoxShape.circle,
                                    ),
                                    child: Icon(
                                      Icons.assignment_outlined,
                                      size: 20,
                                      color: categoryColor,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          post.form!.title,
                                          style: TextStyle(
                                            fontSize: 13.5,
                                            fontWeight: FontWeight.bold,
                                            color: categoryColor,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          'Tap to open response form',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: isDark ? const Color(0xFF71717A) : Colors.grey.shade700,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: categoryColor,
                                      borderRadius: BorderRadius.circular(20),
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Text(
                                          'Fill Form',
                                          style: TextStyle(
                                            color: Colors.white,
                                            fontSize: 11,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                        SizedBox(width: 4),
                                        Icon(
                                          Icons.arrow_forward_rounded,
                                          size: 12,
                                          color: Colors.white,
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],

                        const SizedBox(height: 10),
                        const Divider(height: 1),
                        const SizedBox(height: 6),

                        _buildSmartActionBar(context),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
    );
  }

  Widget _buildAdditionalResourcesSection(
    BuildContext context,
    List<PostAttachment> attachments,
    List<PostLink> links,
    Color categoryColor,
    bool isDark,
  ) {
    final pdfCount = attachments.length;
    final linkCount = links.length;
    final totalCount = pdfCount + linkCount;

    final subtitleParts = <String>[
      if (pdfCount > 0) '$pdfCount ${pdfCount == 1 ? 'PDF' : 'PDFs'}',
      if (linkCount > 0) '$linkCount ${linkCount == 1 ? 'Link' : 'Links'}',
    ];
    final subtitle = subtitleParts.join(' • ');

    return Container(
      decoration: BoxDecoration(
        color: isDark
            ? categoryColor.withValues(alpha: 0.08)
            : categoryColor.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: categoryColor.withValues(alpha: isDark ? 0.30 : 0.22),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          InkWell(
            onTap: () => setState(() => _resourcesExpanded = !_resourcesExpanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: categoryColor.withValues(
                        alpha: isDark ? 0.20 : 0.12,
                      ),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.attach_file_rounded,
                      size: 18,
                      color: categoryColor,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          'Additional Resources ($totalCount)',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: isDark
                                ? Colors.white
                                : const Color(0xFF0F172A),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          subtitle,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11.5,
                            fontWeight: FontWeight.w500,
                            color: isDark
                                ? const Color(0xFF94A3B8)
                                : const Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    width: 30,
                    height: 30,
                    decoration: BoxDecoration(
                      color: categoryColor.withValues(
                        alpha: isDark ? 0.20 : 0.10,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: AnimatedRotation(
                      turns: _resourcesExpanded ? 0.5 : 0.0,
                      duration: const Duration(milliseconds: 200),
                      curve: Curves.easeInOut,
                      child: Icon(
                        Icons.keyboard_arrow_down_rounded,
                        size: 20,
                        color: categoryColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          AnimatedCrossFade(
            firstChild: const SizedBox(width: double.infinity, height: 0),
            secondChild: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Divider(
                  height: 1,
                  thickness: 1,
                  color: categoryColor.withValues(alpha: isDark ? 0.22 : 0.14),
                ),
                Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (int i = 0; i < attachments.length; i++) ...[
                        if (i > 0) const SizedBox(height: 6),
                        _buildPdfAttachmentTile(
                          context,
                          attachments[i],
                          categoryColor,
                          isDark,
                        ),
                      ],
                      if (attachments.isNotEmpty && links.isNotEmpty)
                        const SizedBox(height: 8),
                      if (links.isNotEmpty)
                        _buildLinksContainer(
                          context,
                          links,
                          categoryColor,
                          isDark,
                        ),
                    ],
                  ),
                ),
              ],
            ),
            crossFadeState: _resourcesExpanded
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            duration: const Duration(milliseconds: 200),
            sizeCurve: Curves.easeInOut,
          ),
        ],
      ),
    );
  }

  Widget _buildPdfAttachmentTile(
    BuildContext context,
    PostAttachment att,
    Color categoryColor,
    bool isDark,
  ) {
    return InkWell(
      onTap: () {
        showDialog(
          context: context,
          builder: (ctx) => PdfViewerModal(attachment: att),
        );
      },
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isDark ? const Color(0xFF0A0A0A) : Colors.white,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isDark
                ? const Color(0xFF262626)
                : categoryColor.withValues(alpha: 0.18),
          ),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.red.shade900.withValues(
                  alpha: isDark ? 0.3 : 0.1,
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: const Icon(
                Icons.picture_as_pdf_rounded,
                color: Colors.redAccent,
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    att.title,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.bold,
                      color: isDark ? Colors.white : const Color(0xFF0F172A),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'Tap to view • ${att.fileSize}',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: isDark
                          ? const Color(0xFF71717A)
                          : Colors.grey.shade600,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: categoryColor,
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Text(
                'View',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildLinksContainer(
    BuildContext context,
    List<PostLink> links,
    Color categoryColor,
    bool isDark,
  ) {
    return Container(
      decoration: BoxDecoration(
        color: isDark ? const Color(0xFF0A0A0A) : Colors.white,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isDark
              ? const Color(0xFF262626)
              : categoryColor.withValues(alpha: 0.18),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (int i = 0; i < links.length; i++) ...[
            if (i > 0)
              Divider(
                height: 1,
                thickness: 1,
                color: isDark
                    ? const Color(0xFF262626)
                    : categoryColor.withValues(alpha: 0.14),
              ),
            Builder(
              builder: (context) {
                final link = links[i];
                final host = Uri.tryParse(link.url)?.host ?? '';
                final cleanHost =
                    host.startsWith('www.') ? host.substring(4) : host;
                return InkWell(
                  onTap: () => openExternalLink(context, link.url),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(5),
                          decoration: BoxDecoration(
                            color: categoryColor.withValues(
                              alpha: isDark ? 0.2 : 0.12,
                            ),
                            borderRadius: BorderRadius.circular(7),
                          ),
                          child: Icon(
                            Icons.link_rounded,
                            size: 15,
                            color: categoryColor,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                link.label.isEmpty ? 'Open link' : link.label,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: isDark
                                      ? Colors.white
                                      : const Color(0xFF0F172A),
                                ),
                              ),
                              if (cleanHost.isNotEmpty)
                                Text(
                                  cleanHost,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 10,
                                    color: isDark
                                        ? const Color(0xFF94A3B8)
                                        : const Color(0xFF64748B),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          Icons.open_in_new_rounded,
                          size: 14,
                          color: categoryColor,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildEventDetailsBox(
    PostModel post,
    Color categoryColor, [
    bool isDark = false,
  ]) {
    final eventDate = post.eventDate;
    final maxSeats = post.maxParticipants;
    final count = post.currentRegistrations;

    final dividerColor =
        isDark ? const Color(0xFF27272A) : const Color(0xFFD8E0EC);
    final surfaceColor =
        isDark ? const Color(0xFF141417) : const Color(0xFFF3F6FA);
    final borderColor =
        isDark ? const Color(0xFF262626) : const Color(0xFFE2E8F0);
    final primaryText = isDark ? Colors.white : const Color(0xFF0F172A);
    final mutedText =
        isDark ? const Color(0xFF94A3B8) : const Color(0xFF475569);

    final fillRatio =
        (maxSeats != null && maxSeats > 0) ? (count / maxSeats).clamp(0.0, 1.0) : 0.0;
    final Color seatColor;
    final String seatLabel;
    if (post.isRegistrationFull) {
      seatColor = Colors.redAccent;
      seatLabel = 'Seats Full';
    } else if (fillRatio >= 0.85) {
      seatColor = isDark ? const Color(0xFFFBBF24) : const Color(0xFFD97706);
      seatLabel = 'Few Left';
    } else {
      seatColor = isDark ? const Color(0xFF34D399) : const Color(0xFF059669);
      seatLabel = 'Seats Available';
    }

    Widget buildDivider() => Container(
          width: 1,
          margin: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
          color: dividerColor,
        );

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      decoration: BoxDecoration(
        color: surfaceColor,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: borderColor),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (eventDate != null) ...[
              Expanded(
                flex: 10,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.calendar_today_rounded,
                      size: 15,
                      color: mutedText,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            formatCompactEventDate(eventDate),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w700,
                              color: primaryText,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            formatCompactEventTime(eventDate),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: mutedText,
                              height: 1.2,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              buildDivider(),
            ],
            Expanded(
              flex: 11,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.location_on_rounded,
                    size: 16,
                    color: isDark
                        ? const Color(0xFF818CF8)
                        : const Color(0xFF4F46E5),
                  ),
                  const SizedBox(width: 5),
                  Flexible(
                    child: Text(
                      post.venue ?? 'Campus Auditorium',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: primaryText,
                        height: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            if (maxSeats != null) ...[
              buildDivider(),
              Expanded(
                flex: 10,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Icon(
                      Icons.people_outline_rounded,
                      size: 16,
                      color: mutedText,
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '$count / $maxSeats',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w800,
                              color: seatColor,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            seatLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: seatColor,
                              height: 1.2,
                            ),
                          ),
                          const SizedBox(height: 3),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(2),
                            child: LinearProgressIndicator(
                              value: fillRatio,
                              minHeight: 2.5,
                              backgroundColor:
                                  seatColor.withValues(alpha: 0.16),
                              valueColor: AlwaysStoppedAnimation<Color>(
                                seatColor,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSmartActionBar(BuildContext context) {
    final post = widget.post;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final List<Widget> actions = [];

    // Like is available on every post
    actions.add(
      _SmartAction(
        icon: Icons.favorite_border_rounded,
        activeIcon: Icons.favorite_rounded,
        active: widget.isLiked,
        label: widget.isLiked ? 'Liked' : 'Like',
        count: '${post.likeCount}',
        color: const Color(0xFFE11D48),
        burstOnActivate: true,
        onTap: () {
          widget.onToggleLike?.call();
        },
      ),
    );

    if (_isAchievement) {
      actions.add(
        _SmartAction(
          icon: Icons.celebration_outlined,
          activeIcon: Icons.celebration_rounded,
          active: widget.isCongratulated,
          label: widget.isCongratulated ? 'Congratulated' : 'Congratulate',
          count: '${post.congratulateCount}',
          color: const Color(0xFFD97706),
          burstOnActivate: true,
          burstStyle: _BurstStyle.confetti,
          onTap: () {
            widget.onToggleCongratulate?.call();
          },
        ),
      );
    } else {
      actions.add(
        _SmartAction(
          icon: Icons.bookmark_border_rounded,
          activeIcon: Icons.bookmark_rounded,
          active: widget.isSaved,
          label: widget.isSaved ? 'Saved' : 'Save',
          count: '${post.saveCount}',
          color: isDark ? const Color(0xFF818CF8) : const Color(0xFF4F46E5),
          burstOnActivate: true,
          burstIcon: Icons.bookmark_added_rounded,
          onTap: () {
            widget.onToggleSave?.call();
          },
        ),
      );
    }

    if (!_isEvent) {
      actions.add(
        _SmartAction(
          icon: Icons.ios_share_rounded,
          activeIcon: Icons.ios_share_rounded,
          active: true,
          label: 'Share',
          color: isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B),
          onTap: () => _sharePostDynamic(context),
        ),
      );

      return Row(
        children: actions
            .map((a) => Expanded(child: Center(child: a)))
            .toList(),
      );
    }

    return Row(
      children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: actions
                  .map(
                    (a) => Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: a,
                    ),
                  )
                  .toList(),
            ),
          ),
        ),
        const SizedBox(width: 6),
        if (_isEvent) ...[
          if (widget.currentUserId != null &&
              widget.post.authorId == widget.currentUserId)
            InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: widget.onViewRegistrants,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: isDark
                      ? const Color(0xFF4F46E5).withValues(alpha: 0.2)
                      : const Color(0xFF4F46E5).withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(
                    color: const Color(0xFF4F46E5).withValues(alpha: 0.4),
                  ),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.people_alt_rounded,
                      size: 15,
                      color: Color(0xFF818CF8),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      '${post.currentRegistrations} registered',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF818CF8),
                      ),
                    ),
                    if (widget.onViewRegistrants != null) ...[
                      const SizedBox(width: 3),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 14,
                        color: Color(0xFF818CF8),
                      ),
                    ],
                  ],
                ),
              ),
            )
          else
            _RegisterButton(
              config: widget.config,
              isRegistered: widget.isRegistered,
              isFull: post.isRegistrationFull && !widget.isRegistered,
              onPressed: (widget.post.isRegistrationFull ||
                          _isRegistrationClosed(widget.post)) &&
                      !widget.isRegistered
                  ? null
                  : () => _handleRegisterPress(context),
            ),
        ],
      ],
    );
  }

  Future<void> _handleRegisterPress(BuildContext context) async {
    final dataService = context.read<MockDataService>();
    final post = widget.post;

    if (widget.isRegistered) {
      final confirmed = await showCancelRegistrationDialog(context);
      if (confirmed && context.mounted) {
        dataService.cancelRegistrationPermanently(post.id);
        _showActionFeedback(
          context,
          'Registration cancelled',
          Icons.cancel_outlined,
          const Color(0xFFE11D48),
        );
      }
    } else {
      if (dataService.currentUser.cancelledEventIds.contains(post.id)) {
        showDialog(
          context: context,
          builder: (dialogCtx) => AlertDialog(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
            title: const Row(
              children: [
                Icon(Icons.block, color: Colors.red, size: 24),
                SizedBox(width: 8),
                Text('Cannot Register', style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold)),
              ],
            ),
            content: const Text(
              'You have previously cancelled your registration for this event and cannot re-register.',
              style: TextStyle(fontSize: 14, height: 1.4),
            ),
            actions: [
              ElevatedButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: const Text('OK'),
              ),
            ],
          ),
        );
        return;
      }

      if (post.form != null && post.form!.fields.isNotEmpty) {
        openRegistrationForm(context, post);
      } else {
        dataService.toggleEventRegistration(post.id);
        _showActionFeedback(context, '🎉 Registered successfully!', Icons.check_circle_rounded, const Color(0xFF059669));
        // Link-only events: registration is counted like a no-form event AND
        // the first attached link opens in the browser as usual.
        if (_isEvent && post.links.isNotEmpty) {
          openExternalLink(context, post.links.first.url);
        }
      }
    }
  }

  bool _isRegistrationClosed(PostModel post) {
    if (post.registrationDeadline != null &&
        DateTime.now().isAfter(post.registrationDeadline!)) {
      return true;
    }
    return false;
  }

  String _formatTimestamp(DateTime dt) => formatTimeAgo(dt);
  String _formatEventDate(DateTime dt) => formatEventDateTime(dt);
}

class _ExpandableDescription extends StatefulWidget {
  final String text;

  const _ExpandableDescription({required this.text});

  @override
  State<_ExpandableDescription> createState() => _ExpandableDescriptionState();
}

class _ExpandableDescriptionState extends State<_ExpandableDescription> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    if (widget.text.isEmpty) return const SizedBox.shrink();

    final isLong = widget.text.length > 140;
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: isLong ? () => setState(() => _expanded = !_expanded) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AnimatedCrossFade(
            duration: const Duration(milliseconds: 180),
            crossFadeState: _expanded || !isLong
                ? CrossFadeState.showSecond
                : CrossFadeState.showFirst,
            firstChild: Text(
              widget.text,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 13.0,
                color: isDark ? const Color(0xFFE4E4E7) : const Color(0xFF334155),
                fontWeight: FontWeight.w400,
                height: 1.35,
              ),
            ),
            secondChild: Text(
              widget.text,
              style: TextStyle(
                fontSize: 13.0,
                color: isDark ? const Color(0xFFE4E4E7) : const Color(0xFF334155),
                fontWeight: FontWeight.w400,
                height: 1.35,
              ),
            ),
          ),
          if (isLong)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                _expanded ? 'Show less' : 'Read more',
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: isDark ? const Color(0xFF818CF8) : const Color(0xFF4F46E5),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Balanced 4:3 swipeable slider for gallery posts.
class _GalleryCarousel extends StatefulWidget {
  final List<String> images;

  const _GalleryCarousel({required this.images});

  @override
  State<_GalleryCarousel> createState() => _GalleryCarouselState();
}

class _GalleryCarouselState extends State<_GalleryCarousel> {
  final _controller = PageController();
  int _current = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final images = widget.images;

    return GestureDetector(
      onTap: () =>
          showGalleryViewer(context, images: images, initialIndex: _current),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Stack(
          alignment: Alignment.bottomCenter,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final galleryHeight = math.min(
                  constraints.maxWidth / (4 / 3),
                  255.0,
                );
                return SizedBox(
                  width: double.infinity,
                  height: galleryHeight,
                  child: PageView.builder(
                    controller: _controller,
                    itemCount: images.length,
                    onPageChanged: (i) => setState(() => _current = i),
                    itemBuilder: (context, index) => AppImage(
                      source: images[index],
                      height: double.infinity,
                      width: double.infinity,
                      fit: BoxFit.cover,
                    ),
                  ),
                );
              },
            ),
            if (images.length > 1)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(images.length, (i) {
                    final active = i == _current;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 200),
                      margin: const EdgeInsets.symmetric(horizontal: 3),
                      width: active ? 18 : 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: active ? Colors.white : Colors.white54,
                        borderRadius: BorderRadius.circular(4),
                      ),
                    );
                  }),
                ),
              ),
            if (images.length > 1)
              Positioned(
                right: 12,
                top: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Text(
                    '${_current + 1}/${images.length}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
            Positioned(
              right: 10,
              bottom: 10,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 8,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.55),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.zoom_in_rounded,
                      size: 13,
                      color: Colors.white,
                    ),
                    SizedBox(width: 4),
                    Text(
                      'Zoom',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

enum _BurstStyle { single, confetti }

const List<String> _confettiEmojis = ['🎉', '👏', '⭐', '🎊', '🏅'];

class _ConfettiParticle {
  final double angle;
  final double span;
  final double size;
  final double spin;
  final double delay;
  final String? emoji;
  final IconData? icon;

  const _ConfettiParticle({
    required this.angle,
    required this.span,
    required this.size,
    required this.spin,
    required this.delay,
    this.emoji,
    this.icon,
  });
}

/// A labeled action chip with spring elastic bounce animation
class _SmartAction extends StatefulWidget {
  final IconData icon;
  final IconData activeIcon;
  final String label;
  final String? count;
  final Color color;
  final bool active;
  final bool burstOnActivate;
  final IconData burstIcon;
  final _BurstStyle burstStyle;
  final VoidCallback? onTap;

  const _SmartAction({
    required this.icon,
    required this.activeIcon,
    required this.label,
    this.count,
    required this.color,
    required this.active,
    this.burstOnActivate = false,
    this.burstIcon = Icons.favorite,
    this.burstStyle = _BurstStyle.single,
    this.onTap,
  });

  @override
  State<_SmartAction> createState() => _SmartActionState();
}

class _SmartActionState extends State<_SmartAction>
    with TickerProviderStateMixin {
  late final AnimationController _pop = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 320),
    value: 1,
  );
  late final AnimationController _burst = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 600),
  );

  late final Animation<double> _popCurve = CurvedAnimation(
    parent: _pop,
    curve: Curves.elasticOut,
  );

  List<_ConfettiParticle> _particles = const [];

  @override
  void didUpdateWidget(_SmartAction old) {
    super.didUpdateWidget(old);
    if (!old.active && widget.active) {
      _pop.forward(from: 0.0);
      if (widget.burstOnActivate) {
        _spawnParticles();
        _burst.forward(from: 0.0);
      }
    }
  }

  void _spawnParticles() {
    final rng = math.Random();
    if (widget.burstStyle == _BurstStyle.confetti) {
      _particles = List.generate(8, (i) {
        final angle = (i / 8) * 2 * math.pi + (rng.nextDouble() - 0.5) * 0.4;
        return _ConfettiParticle(
          angle: angle,
          span: 24.0 + rng.nextDouble() * 20.0,
          size: 11.0 + rng.nextDouble() * 4.0,
          spin: (rng.nextDouble() - 0.5) * 3.0,
          delay: rng.nextDouble() * 0.15,
          emoji: _confettiEmojis[rng.nextInt(_confettiEmojis.length)],
        );
      });
    } else {
      _particles = [
        _ConfettiParticle(
          angle: -math.pi / 2,
          span: 28.0,
          size: 16.0,
          spin: 0,
          delay: 0,
          icon: widget.burstIcon,
        ),
      ];
    }
  }

  @override
  void dispose() {
    _pop.dispose();
    _burst.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final active = widget.active;
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final color = active
        ? widget.color
        : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B));

    return InkWell(
      borderRadius: BorderRadius.circular(12),
      onTap: () {
        _pop.forward(from: 0.0);
        if (!active && widget.burstOnActivate) {
          _spawnParticles();
          _burst.forward(from: 0.0);
        }
        widget.onTap?.call();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Stack(
              alignment: Alignment.center,
              clipBehavior: Clip.none,
              children: [
                ScaleTransition(
                  scale: _popCurve,
                  child: Icon(
                    active ? widget.activeIcon : widget.icon,
                    size: 19,
                    color: color,
                  ),
                ),
                if (widget.burstOnActivate)
                  AnimatedBuilder(
                    animation: _burst,
                    builder: (context, _) {
                      if (!_burst.isAnimating) return const SizedBox.shrink();
                      final t = _burst.value;
                      if (widget.burstStyle == _BurstStyle.confetti) {
                        return Positioned.fill(
                          child: Stack(
                            alignment: Alignment.center,
                            clipBehavior: Clip.none,
                            children: _particles.map((p) {
                              final pt = ((t - p.delay) / (1 - p.delay)).clamp(0.0, 1.0);
                              final dx = math.cos(p.angle) * p.span * pt;
                              final dy = math.sin(p.angle) * p.span * pt - (pt * pt * 10);
                              final opacity = (1.0 - pt).clamp(0.0, 1.0);
                              return Transform.translate(
                                offset: Offset(dx, dy),
                                child: Transform.rotate(
                                  angle: p.spin * pt,
                                  child: Opacity(
                                    opacity: opacity,
                                    child: Text(
                                      p.emoji ?? '🎉',
                                      style: TextStyle(fontSize: p.size),
                                    ),
                                  ),
                                ),
                              );
                            }).toList(),
                          ),
                        );
                      }
                      return Positioned(
                        bottom: 8 + t * 30,
                        child: Opacity(
                          opacity: (1 - t) * 0.9,
                          child: Icon(
                            widget.burstIcon,
                            size: 14 + t * 10,
                            color: widget.color,
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
            if (widget.label.isNotEmpty) ...[
              const SizedBox(width: 6),
              Text(
                widget.label,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
            ],
            if (widget.count != null && widget.count != '0') ...[
              SizedBox(width: widget.label.isNotEmpty ? 4 : 5),
              Text(
                widget.count!,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: active
                      ? widget.color
                      : (isDark ? const Color(0xFF94A3B8) : const Color(0xFF64748B)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Fresh Modern Register button: Vibrant Indigo CTA when active, Fresh Emerald badge when registered
class _RegisterButton extends StatelessWidget {
  final AppConfig config;
  final bool isRegistered;
  final bool isFull;
  final VoidCallback? onPressed;

  const _RegisterButton({
    required this.config,
    required this.isRegistered,
    required this.isFull,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    if (isRegistered) {
      return Material(
        color: Colors.transparent,
        child: Ink(
          height: 36,
          decoration: BoxDecoration(
            color: isDark ? const Color(0xFF064E3B) : const Color(0xFFECFDF5),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isDark ? const Color(0xFF059669) : const Color(0xFFA7F3D0),
              width: 1.2,
            ),
          ),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onPressed,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.check_circle_rounded,
                    size: 16,
                    color: isDark ? const Color(0xFF34D399) : const Color(0xFF059669),
                  ),
                  const SizedBox(width: 5),
                  Text(
                    'Registered',
                    style: TextStyle(
                      color: isDark ? const Color(0xFF34D399) : const Color(0xFF059669),
                      fontWeight: FontWeight.w800,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 36,
      decoration: BoxDecoration(
        gradient: isFull
            ? null
            : const LinearGradient(
                colors: [Color(0xFF4F46E5), Color(0xFF6366F1)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
        color: isFull ? (isDark ? const Color(0xFF27272A) : Colors.grey.shade300) : null,
        borderRadius: BorderRadius.circular(20),
        boxShadow: isFull
            ? null
            : [
                BoxShadow(
                  color: const Color(0xFF4F46E5).withValues(alpha: 0.3),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  isFull ? Icons.lock_clock_outlined : Icons.how_to_reg_rounded,
                  size: 16,
                  color: isFull ? (isDark ? const Color(0xFF71717A) : Colors.grey.shade600) : Colors.white,
                ),
                const SizedBox(width: 5),
                Text(
                  isFull ? 'Seats Full' : 'Register Now',
                  style: TextStyle(
                    color: isFull ? (isDark ? const Color(0xFF71717A) : Colors.grey.shade700) : Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
