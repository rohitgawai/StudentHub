import '../utils/name_formatter.dart';
import 'form_models.dart';
import 'user_model.dart';

enum PostCategory {
  announcement,
  event,
  academic,
  workshop,
  achievement,
  gallery,
  placement,
  urgent,
}

extension PostCategoryExtension on PostCategory {
  String get displayName {
    switch (this) {
      case PostCategory.announcement:
        return 'Announcement';
      case PostCategory.event:
        return 'Event';
      case PostCategory.academic:
        return 'Academic';
      case PostCategory.workshop:
        return 'Workshop';
      case PostCategory.achievement:
        return 'Achievement';
      case PostCategory.gallery:
        return 'Gallery';
      case PostCategory.placement:
        return 'Placement';
      case PostCategory.urgent:
        return 'Urgent';
    }
  }
}

class PostAttachment {
  final String title;
  final String fileType; // pdf, image, doc
  final String url;
  final String fileSize;

  PostAttachment({
    required this.title,
    required this.fileType,
    required this.url,
    required this.fileSize,
  });
}

class PostModel {
  final String id;
  final String title;
  final String description;
  final PostCategory category;
  final String department;
  final String? targetYear; // null means all years
  final String authorName;

  /// First and last name only for display on posts, events, and workshops.
  String get displayAuthorName => formatFirstLastName(authorName);
  final UserRole authorRole;
  final String authorId;
  final String? authorAvatarUrl;
  final DateTime timestamp;
  final DateTime? repostedAt;
  final String? imageUrl;
  final String? originalImageUrl;
  final List<String> imageUrls; // gallery posts: 3-6 images
  final List<PostAttachment> attachments;
  final bool isUrgent;
  final bool isPinned;
  final int saveCount;
  final int congratulateCount;
  final int likeCount;
  final int viewCount;
  final int notifiedLikeMilestone;
  final int notifiedSaveMilestone;
  final List<String> congratulatedUserIds;
  final List<String> likedUserIds;
  final List<String> savedUserIds;
  final List<String> viewedUserIds;
  
  // Optional Event/Workshop details
  final String? venue;
  final DateTime? eventDate;
  final DateTime? registrationDeadline;
  final int? maxParticipants;
  final List<String> registeredUserIds;

  // Links & registration form attached by host/faculty
  final List<PostLink> links;
  final FormDefinition? form;

  PostModel({
    required this.id,
    required this.title,
    required this.description,
    required this.category,
    required this.department,
    this.targetYear,
    required this.authorName,
    required this.authorRole,
    required this.authorId,
    this.authorAvatarUrl,
    required this.timestamp,
    this.repostedAt,
    this.imageUrl,
    this.originalImageUrl,
    this.imageUrls = const [],
    this.attachments = const [],
    this.isUrgent = false,
    this.isPinned = false,
    this.saveCount = 0,
    this.congratulateCount = 0,
    this.likeCount = 0,
    this.viewCount = 0,
    this.notifiedLikeMilestone = 0,
    this.notifiedSaveMilestone = 0,
    this.congratulatedUserIds = const [],
    this.likedUserIds = const [],
    this.savedUserIds = const [],
    this.viewedUserIds = const [],
    this.venue,
    this.eventDate,
    this.registrationDeadline,
    this.maxParticipants,
    this.registeredUserIds = const [],
    this.links = const [],
    this.form,
  });

  bool get isEvent => category == PostCategory.event || category == PostCategory.workshop;
  DateTime get feedTimestamp => repostedAt ?? timestamp;
  int get currentRegistrations => registeredUserIds.length;
  bool get isRegistrationFull => maxParticipants != null && currentRegistrations >= maxParticipants!;
  int get effectiveViewCount =>
      viewCount > viewedUserIds.length ? viewCount : viewedUserIds.length;

  PostModel copyWith({
    String? id,
    String? title,
    String? description,
    PostCategory? category,
    String? department,
    String? targetYear,
    bool clearTargetYear = false,
    String? authorName,
    UserRole? authorRole,
    String? authorId,
    String? authorAvatarUrl,
    DateTime? timestamp,
    DateTime? repostedAt,
    bool clearRepostedAt = false,
    String? imageUrl,
    String? originalImageUrl,
    List<String>? imageUrls,
    List<PostAttachment>? attachments,
    bool? isUrgent,
    bool? isPinned,
    int? saveCount,
    int? congratulateCount,
    int? likeCount,
    int? viewCount,
    int? notifiedLikeMilestone,
    int? notifiedSaveMilestone,
    List<String>? congratulatedUserIds,
    List<String>? likedUserIds,
    List<String>? savedUserIds,
    List<String>? viewedUserIds,
    String? venue,
    DateTime? eventDate,
    DateTime? registrationDeadline,
    int? maxParticipants,
    List<String>? registeredUserIds,
    List<PostLink>? links,
    FormDefinition? form,
  }) {
    return PostModel(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      category: category ?? this.category,
      department: department ?? this.department,
      targetYear: clearTargetYear ? null : (targetYear ?? this.targetYear),
      authorName: authorName ?? this.authorName,
      authorRole: authorRole ?? this.authorRole,
      authorId: authorId ?? this.authorId,
      authorAvatarUrl: authorAvatarUrl ?? this.authorAvatarUrl,
      timestamp: timestamp ?? this.timestamp,
      repostedAt: clearRepostedAt ? null : (repostedAt ?? this.repostedAt),
      imageUrl: imageUrl ?? this.imageUrl,
      originalImageUrl: originalImageUrl ?? this.originalImageUrl,
      imageUrls: imageUrls ?? this.imageUrls,
      attachments: attachments ?? this.attachments,
      isUrgent: isUrgent ?? this.isUrgent,
      isPinned: isPinned ?? this.isPinned,
      saveCount: saveCount ?? this.saveCount,
      congratulateCount: congratulateCount ?? this.congratulateCount,
      likeCount: likeCount ?? this.likeCount,
      viewCount: viewCount ?? this.viewCount,
      notifiedLikeMilestone:
          notifiedLikeMilestone ?? this.notifiedLikeMilestone,
      notifiedSaveMilestone:
          notifiedSaveMilestone ?? this.notifiedSaveMilestone,
      congratulatedUserIds:
          congratulatedUserIds ?? this.congratulatedUserIds,
      likedUserIds: likedUserIds ?? this.likedUserIds,
      savedUserIds: savedUserIds ?? this.savedUserIds,
      viewedUserIds: viewedUserIds ?? this.viewedUserIds,
      venue: venue ?? this.venue,
      eventDate: eventDate ?? this.eventDate,
      registrationDeadline: registrationDeadline ?? this.registrationDeadline,
      maxParticipants: maxParticipants ?? this.maxParticipants,
      registeredUserIds: registeredUserIds ?? this.registeredUserIds,
      links: links ?? this.links,
      form: form ?? this.form,
    );
  }
}
