import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_hub/models/post_model.dart';
import 'package:student_hub/models/user_model.dart';
import 'package:student_hub/screens/department_feed_screen.dart';
import 'package:student_hub/screens/discover_screen.dart';
import 'package:student_hub/screens/search_screen.dart';
import 'package:student_hub/services/mock_data_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  testWidgets(
    'DiscoverScreen renders redesigned sections and opens DepartmentFeedScreen without a search bar',
    (WidgetTester tester) async {
      final dataService = MockDataService();
      final firstDept = dataService.config.departments.first;

      await tester.pumpWidget(
        ChangeNotifierProvider<MockDataService>.value(
          value: dataService,
          child: const MaterialApp(
            home: DiscoverScreen(),
          ),
        ),
      );
      await tester.pump();

      expect(
        find.text('Search posts, events, scholarships...'),
        findsOneWidget,
      );
      expect(find.text('Placements'), findsOneWidget);
      expect(find.text('Academic Departments'), findsOneWidget);
      expect(find.text(firstDept), findsWidgets);

      // Tap the first department card to navigate to DepartmentFeedScreen.
      await tester.tap(find.text(firstDept).first);
      await tester.pumpAndSettle();

      expect(find.byType(DepartmentFeedScreen), findsOneWidget);
      expect(find.text('Campus-wide'), findsNothing);
      // Verify no search bar (TextField) is shown on DepartmentFeedScreen.
      expect(find.byType(TextField), findsNothing);

      // Unmount and dispose MockDataService timers cleanly before test invariant check.
      await tester.pumpWidget(const SizedBox.shrink());
      dataService.dispose();
      await tester.pump(const Duration(seconds: 4));
    },
  );

  testWidgets(
    'SearchScreen filters posts by year and hidden status while keeping user search unrestricted',
    (WidgetTester tester) async {
      final dataService = MockDataService();
      final otherDept = dataService.config.departments.length > 1
          ? dataService.config.departments[1]
          : 'Mechanical Engineering';

      // Set current user to 2nd Year (and student view so matchesYear enforces year).
      dataService.activeRole = UserRole.student;
      dataService.currentUser = dataService.currentUser.copyWith(
        department: dataService.config.departments.first,
        year: '2nd Year',
      );
      dataService.setShowAllYearsFeed(false);

      final matchingPost = PostModel(
        id: 'pst_test_yr2',
        title: 'ZetaProbe Second Year Notice',
        description: 'Visible to 2nd Year across all departments',
        category: PostCategory.announcement,
        department: otherDept,
        targetYear: '2nd Year',
        authorName: 'Prof. ZetaCrossDept',
        authorId: 'usr_zeta_fac',
        authorRole: UserRole.faculty,
        timestamp: DateTime.now(),
      );
      final otherYearPost = PostModel(
        id: 'pst_test_yr4',
        title: 'ZetaProbe Fourth Year Only',
        description: 'Should not appear for 2nd Year',
        category: PostCategory.announcement,
        department: otherDept,
        targetYear: '4th Year',
        authorName: 'ZetaOtherYearUser',
        authorId: 'usr_zeta_yr4',
        authorRole: UserRole.faculty,
        timestamp: DateTime.now(),
      );
      final hiddenPost = PostModel(
        id: 'pst_test_hidden',
        title: 'ZetaProbe Hidden Notice',
        description: 'Hidden post should not appear',
        category: PostCategory.announcement,
        department: otherDept,
        targetYear: 'All',
        authorName: 'Prof. ZetaHidden',
        authorId: 'usr_zeta_hid',
        authorRole: UserRole.faculty,
        timestamp: DateTime.now(),
      );
      final allYearEvent = PostModel(
        id: 'pst_test_evt_all',
        title: 'ZetaProbe Campus Event',
        description: 'Event matching All years',
        category: PostCategory.event,
        department: otherDept,
        targetYear: 'All',
        authorName: 'ZetaEventHost',
        authorId: 'usr_zeta_evt',
        authorRole: UserRole.eventHost,
        timestamp: DateTime.now(),
        eventDate: DateTime.now().add(const Duration(days: 5)),
      );

      dataService.addPost(matchingPost);
      dataService.addPost(otherYearPost);
      dataService.addPost(hiddenPost);
      dataService.addPost(allYearEvent);
      await dataService.hidePost(hiddenPost.id);

      await tester.pumpWidget(
        ChangeNotifierProvider<MockDataService>.value(
          value: dataService,
          child: const MaterialApp(
            home: SearchScreen(initialQuery: 'ZetaProbe'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Posts: matching year & All-years event appear; other year & hidden do not.
      expect(find.text('ZetaProbe Second Year Notice'), findsOneWidget);
      expect(find.text('ZetaProbe Campus Event'), findsOneWidget);
      expect(find.text('ZetaProbe Fourth Year Only'), findsNothing);
      expect(find.text('ZetaProbe Hidden Notice'), findsNothing);

      // Users: searching for the 4th-Year author from another department still finds them.
      await tester.enterText(find.byType(TextField), 'ZetaOtherYearUser');
      await tester.pumpAndSettle();
      // Matches the user result tile (plus the TextField itself).
      expect(
        find.descendant(
          of: find.byType(InkWell),
          matching: find.text('ZetaOtherYearUser'),
        ),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox(child: SizedBox.shrink()));
      dataService.dispose();
      await tester.pump(const Duration(seconds: 4));
    },
  );

  test(
    'searchUsers excludes deleted users and matches by department and year',
    () {
      final dataService = MockDataService();

      dataService.currentUser = dataService.currentUser.copyWith(
        id: 'usr_me_test',
        name: 'Current Student',
        department: 'Computer Science & Engineering',
        year: '1st Year',
      );
      dataService.addPost(
        PostModel(
          id: 'pst_del_author',
          title: 'Old Notice',
          description: 'Old',
          category: PostCategory.announcement,
          department: 'Civil Engineering',
          targetYear: '4th Year',
          authorName: '[DELETED USER]',
          authorId: 'usr_deleted_test',
          authorRole: UserRole.student,
          timestamp: DateTime.now(),
        ),
      );
      dataService.addPost(
        PostModel(
          id: 'pst_other_dept_author',
          title: 'Robotics Update',
          description: 'Update',
          category: PostCategory.announcement,
          department: 'Mechanical Engineering',
          targetYear: '4th Year',
          authorName: 'Meera Kulkarni',
          authorId: 'usr_meera_test',
          authorRole: UserRole.faculty,
          timestamp: DateTime.now(),
        ),
      );

      // Deleted user is never returned.
      expect(dataService.searchUsers('[DELETED'), isEmpty);

      // Author from another department is found.
      final found = dataService.searchUsers('Meera');
      expect(found.any((u) => u.id == 'usr_meera_test'), isTrue);
      // Author's year does NOT inherit the post's targetYear.
      final meera = found.firstWhere((u) => u.id == 'usr_meera_test');
      expect(meera.year, isEmpty);

      // Searching by year matches currentUser's real year.
      final byYear = dataService.searchUsers('1st Year');
      expect(byYear.any((u) => u.id == 'usr_me_test'), isTrue);

      dataService.dispose();
    },
  );
}
