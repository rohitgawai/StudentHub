import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_hub/models/post_model.dart';
import 'package:student_hub/models/user_model.dart';
import 'package:student_hub/services/mock_data_service.dart';

void main() {
  testWidgets(
    'Feed uses pure stack order, filters by department/year, supports silent repost, and updates on department change',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final service = MockDataService();
      while (service.isLoading) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      final now = DateTime.now().toUtc();

      // Set current user to CSE Third Year
      await service.updateUserProfile(
        name: service.currentUser.name,
        department: 'Computer Science and Engineering',
        year: 'Third Year',
      );

      // 1. Add a 5-day-old All Departments gallery (even marked urgent/pinned)
      final oldGallery = PostModel(
        id: 'test_old_gallery',
        title: 'Old Cultural Fest Gallery',
        description: 'Photos from 5 days ago',
        category: PostCategory.gallery,
        department: 'All Departments',
        targetYear: 'All',
        authorName: 'Ananya Joshi',
        authorRole: UserRole.eventHost,
        authorId: 'other_user_1',
        timestamp: now.subtract(const Duration(days: 5)),
        isUrgent: true,
        isPinned: true,
      );
      service.addPost(oldGallery);

      // 2. Add a 2-minute-old AIDS post (should be excluded for CSE user)
      final aidsPost = PostModel(
        id: 'test_aids_post',
        title: 'AIDS Notice',
        description: 'Only for AIDS',
        category: PostCategory.academic,
        department: 'Artificial Intelligence and Data Science',
        targetYear: 'All',
        authorName: 'Tester3',
        authorRole: UserRole.faculty,
        authorId: 'other_user_2',
        timestamp: now.subtract(const Duration(minutes: 2)),
      );
      service.addPost(aidsPost);

      // 3. Add a 4-minute-old CSE Final Year post (wrong year for Third Year user)
      final cseFinalYearPost = PostModel(
        id: 'test_cse_final',
        title: 'CSE Final Year Notice',
        description: 'Only for Final Year',
        category: PostCategory.academic,
        department: 'Computer Science & Engineering',
        targetYear: 'Final Year',
        authorName: 'Prof CSE',
        authorRole: UserRole.faculty,
        authorId: 'other_user_3',
        timestamp: now.subtract(const Duration(minutes: 4)),
      );
      service.addPost(cseFinalYearPost);

      // 4. Add a 1-minute-old CSE Third Year post (by current user, so repostable)
      final freshOwnPost = PostModel(
        id: 'test_fresh_cse',
        title: 'Fresh CSE Post',
        description: 'Just uploaded',
        category: PostCategory.academic,
        department: 'Computer Science & Engineering',
        targetYear: 'Third Year',
        authorName: service.currentUser.name,
        authorRole: UserRole.eventHost,
        authorId: service.currentUser.id,
        timestamp: now.subtract(const Duration(minutes: 1)),
        likeCount: 12,
        saveCount: 5,
      );
      service.addPost(freshOwnPost);

      // 5. Add a brand-new All Departments post (30s ago)
      final newestAllDept = PostModel(
        id: 'test_newest_all',
        title: 'Newest Campus Post',
        description: '30 seconds ago',
        category: PostCategory.announcement,
        department: 'All Departments',
        targetYear: 'All',
        authorName: 'Campus Admin',
        authorRole: UserRole.admin,
        authorId: 'other_user_4',
        timestamp: now.subtract(const Duration(seconds: 30)),
      );
      service.addPost(newestAllDept);

      final feed = service.getPersonalizedFeed(excludeEvents: true);
      final feedIds = feed.map((p) => p.id).toList();

      // Strict department & year filtering
      expect(feedIds, contains('test_old_gallery'));
      expect(feedIds, contains('test_fresh_cse'));
      expect(feedIds, contains('test_newest_all'));
      expect(feedIds, isNot(contains('test_aids_post')));
      expect(feedIds, isNot(contains('test_cse_final')));

      // Pure stack order: newest_all (30s) -> fresh_cse (1m) -> old_gallery (5d, even though urgent/pinned)
      expect(
        feedIds.indexOf('test_newest_all'),
        lessThan(feedIds.indexOf('test_fresh_cse')),
      );
      expect(
        feedIds.indexOf('test_fresh_cse'),
        lessThan(feedIds.indexOf('test_old_gallery')),
      );

      // Non-author cannot repost
      final denied = await service.repostPost('test_old_gallery');
      expect(denied, isFalse);

      // Author reposts freshOwnPost -> moves above newestAllDept, keeps date/likes/saves, fires 0 notifications
      final notifCountBefore = service.notifications.length;
      final reposted = await service.repostPost('test_fresh_cse');
      expect(reposted, isTrue);
      expect(service.notifications.length, equals(notifCountBefore));

      final feedAfterRepost = service.getPersonalizedFeed(excludeEvents: true);
      final repostedItem = feedAfterRepost.firstWhere((p) => p.id == 'test_fresh_cse');
      expect(repostedItem.repostedAt, isNotNull);
      expect(repostedItem.timestamp, equals(freshOwnPost.timestamp));
      expect(repostedItem.likeCount, equals(12));
      expect(repostedItem.saveCount, equals(5));
      expect(
        feedAfterRepost.indexWhere((p) => p.id == 'test_fresh_cse'),
        lessThan(feedAfterRepost.indexWhere((p) => p.id == 'test_newest_all')),
      );

      // Changing department in settings immediately updates feed
      await service.updateUserProfile(
        name: service.currentUser.name,
        department: 'Artificial Intelligence and Data Science',
        year: 'Third Year',
      );
      final aidsFeedIds = service
          .getPersonalizedFeed(excludeEvents: true)
          .map((p) => p.id)
          .toList();
      expect(aidsFeedIds, contains('test_aids_post'));
      await tester.pump(const Duration(milliseconds: 250));
      service.dispose();
    },
  );
}
