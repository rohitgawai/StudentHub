import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_hub/models/post_model.dart';
import 'package:student_hub/models/user_model.dart';
import 'package:student_hub/services/mock_data_service.dart';

void main() {
  test('crossedEngagementMilestone returns expected thresholds without repeats', () {
    expect(MockDataService.crossedEngagementMilestone(0, 0), isNull);
    expect(MockDataService.crossedEngagementMilestone(9, 0), isNull);
    expect(MockDataService.crossedEngagementMilestone(10, 0), equals(10));
    expect(MockDataService.crossedEngagementMilestone(10, 10), isNull);
    expect(MockDataService.crossedEngagementMilestone(24, 10), isNull);
    expect(MockDataService.crossedEngagementMilestone(25, 10), equals(25));
    expect(MockDataService.crossedEngagementMilestone(50, 25), equals(50));
    expect(MockDataService.crossedEngagementMilestone(105, 0), equals(100));
    expect(MockDataService.crossedEngagementMilestone(1000, 500), equals(1000));
    expect(MockDataService.crossedEngagementMilestone(1001, 1000), isNull);
  });

  testWidgets('Self likes/saves do not trigger milestones; other users crossing 10+ do once', (
    WidgetTester tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final service = MockDataService();
    while (service.isLoading) {
      await tester.pump(const Duration(milliseconds: 50));
    }

    // Post authored by currentUser at 9 likes and 9 saves
    final ownPost = PostModel(
      id: 'pst_own_milestone_test',
      title: 'My Own Post',
      description: 'Testing self-action exclusion',
      category: PostCategory.academic,
      department: 'CSE',
      authorName: service.currentUser.name,
      authorRole: service.activeRole,
      authorId: service.currentUser.id,
      timestamp: DateTime.now(),
      likeCount: 9,
      saveCount: 9,
    );
    service.addPost(ownPost);

    service.toggleLikePost(ownPost.id);
    service.toggleSavePost(ownPost.id);

    final updatedOwn = service.posts.firstWhere((p) => p.id == ownPost.id);
    expect(updatedOwn.likeCount, equals(10));
    expect(updatedOwn.saveCount, equals(10));
    expect(updatedOwn.notifiedLikeMilestone, equals(0));
    expect(updatedOwn.notifiedSaveMilestone, equals(0));

    // Post authored by someone else at 9 likes and 9 saves
    final otherPost = PostModel(
      id: 'pst_other_milestone_test',
      title: 'Other Creator Post',
      description: 'Testing 10+ milestone',
      category: PostCategory.academic,
      department: 'CSE',
      authorName: 'Other Creator',
      authorRole: UserRole.faculty,
      authorId: 'other_creator_123',
      timestamp: DateTime.now(),
      likeCount: 9,
      saveCount: 9,
    );
    service.addPost(otherPost);

    service.toggleLikePost(otherPost.id);
    service.toggleSavePost(otherPost.id);

    final updatedOther = service.posts.firstWhere((p) => p.id == otherPost.id);
    expect(updatedOther.likeCount, equals(10));
    expect(updatedOther.saveCount, equals(10));
    expect(updatedOther.notifiedLikeMilestone, equals(10));
    expect(updatedOther.notifiedSaveMilestone, equals(10));

    // Unliking/unsaving and re-liking/re-saving must keep milestone at 10
    service.toggleLikePost(otherPost.id);
    service.toggleLikePost(otherPost.id);
    service.toggleSavePost(otherPost.id);
    service.toggleSavePost(otherPost.id);
    final reToggled = service.posts.firstWhere((p) => p.id == otherPost.id);
    expect(reToggled.notifiedLikeMilestone, equals(10));
    expect(reToggled.notifiedSaveMilestone, equals(10));

    // In-app bell notification only added for own posts and deduplicated
    final beforeCount = service.notifications.length;
    service.addPostMilestoneNotification(
      postId: otherPost.id,
      title: '🔥 10+ Likes!',
      body: 'Your post "Other Creator Post" reached 10+ likes!',
    );
    expect(service.notifications.length, equals(beforeCount));

    service.addPostMilestoneNotification(
      postId: ownPost.id,
      title: '🔥 10+ Likes!',
      body: 'Your post "My Own Post" reached 10+ likes!',
    );
    service.addPostMilestoneNotification(
      postId: ownPost.id,
      title: '🔥 10+ Likes!',
      body: 'Your post "My Own Post" reached 10+ likes!',
    );
    expect(service.notifications.length, equals(beforeCount + 1));
    await tester.pump(const Duration(seconds: 1));
    service.dispose();
  });
}
