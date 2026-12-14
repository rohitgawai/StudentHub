import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_hub/models/post_model.dart';
import 'package:student_hub/models/user_model.dart';
import 'package:student_hub/screens/dashboards/event_host_dashboard_screen.dart';
import 'package:student_hub/screens/dashboards/faculty_dashboard_screen.dart';
import 'package:student_hub/services/mock_data_service.dart';
import 'package:student_hub/widgets/edit_post_dialog.dart';
import 'package:student_hub/widgets/managed_post_card.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  SharedPreferences.setMockInitialValues({});

  group('ManagedPostCard', () {
    testWidgets('renders event progress bar and integrated actions',
        (tester) async {
      bool edited = false;
      bool deleted = false;
      bool viewedRegistrants = false;

      final eventPost = PostModel(
        id: 'evt_1',
        title: 'AI & Robotics Workshop',
        description: 'Hands-on session on autonomous systems.',
        category: PostCategory.workshop,
        department: 'CSE',
        authorName: 'Prof. Ada',
        authorRole: UserRole.faculty,
        authorId: 'u_1',
        timestamp: DateTime.now(),
        venue: 'Main Auditorium',
        eventDate: DateTime.now().add(const Duration(days: 3)),
        maxParticipants: 100,
        registeredUserIds: List.generate(10, (i) => 'student_$i'),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ManagedPostCard(
              post: eventPost,
              registrationCount: 10,
              onEdit: () => edited = true,
              onDelete: () => deleted = true,
              onViewRegistrants: () => viewedRegistrants = true,
            ),
          ),
        ),
      );

      expect(find.text('AI & Robotics Workshop'), findsOneWidget);
      expect(find.text('Workshop'), findsOneWidget);
      expect(find.text('Upcoming'), findsOneWidget);
      expect(find.text('10 / 100 seats filled'), findsOneWidget);
      expect(find.text('10%'), findsOneWidget);
      expect(find.text('Registrants (10)'), findsOneWidget);
      expect(find.text('Edit'), findsOneWidget);
      expect(find.text('Delete'), findsOneWidget);

      await tester.tap(find.text('Registrants (10)'));
      await tester.tap(find.text('Edit'));
      await tester.tap(find.text('Delete'));

      expect(viewedRegistrants, isTrue);
      expect(edited, isTrue);
      expect(deleted, isTrue);
    });

    testWidgets('renders notice summary with views count, Edit, and Delete',
        (tester) async {
      final noticePost = PostModel(
        id: 'not_1',
        title: 'Mid-Term Exam Schedule',
        description: 'Updated timetable for all semesters.',
        category: PostCategory.academic,
        department: 'CSE',
        targetYear: '3rd Year',
        authorName: 'Prof. Ada',
        authorRole: UserRole.faculty,
        authorId: 'u_1',
        timestamp: DateTime.now(),
        likeCount: 14,
        saveCount: 7,
        viewCount: 23,
        isPinned: true,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: ManagedPostCard(
              post: noticePost,
              onEdit: () {},
              onDelete: () {},
            ),
          ),
        ),
      );

      expect(find.text('Mid-Term Exam Schedule'), findsOneWidget);
      expect(find.text('Academic'), findsOneWidget);
      expect(find.text('Pinned'), findsOneWidget);
      expect(find.text('CSE • 3rd Year'), findsOneWidget);
      expect(find.text('Preview'), findsNothing);
      expect(find.text('23 views'), findsOneWidget);
      expect(find.text('14'), findsOneWidget);
      expect(find.text('7'), findsOneWidget);
    });
  });

  group('Faculty & Host Dashboards', () {
    testWidgets('FacultyDashboardScreen renders KPIs, tabs, and filters without create or top-right analytics buttons',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final service = MockDataService();

      await tester.pumpWidget(
        ChangeNotifierProvider<MockDataService>.value(
          value: service,
          child: const MaterialApp(home: FacultyDashboardScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.text('Hosted Events'), findsOneWidget);
      expect(find.text('Registrations'), findsOneWidget);
      expect(find.text('Notices & Media'), findsOneWidget);
      expect(find.text('Analytics'), findsOneWidget);
      expect(find.text('Analytics & Export'), findsNothing);
      expect(find.text('All'), findsOneWidget);
      expect(find.text('Upcoming'), findsOneWidget);
      expect(find.text('Past'), findsOneWidget);
      expect(find.text('Create'), findsNothing);
      expect(find.text('New Post'), findsNothing);
      expect(find.byTooltip('Analytics & Export'), findsNothing);

      service.dispose();
    });

    testWidgets('EventHostDashboardScreen renders Engagement KPI and tabs without create or top-right analytics buttons',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final service = MockDataService();

      await tester.pumpWidget(
        ChangeNotifierProvider<MockDataService>.value(
          value: service,
          child: const MaterialApp(home: EventHostDashboardScreen()),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));

      expect(find.text('Host Dashboard'), findsOneWidget);
      expect(find.text('Hosted Events'), findsOneWidget);
      expect(find.text('Registrations'), findsOneWidget);
      expect(find.text('Engagement'), findsOneWidget);
      expect(find.text('Create'), findsNothing);
      expect(find.text('New Post'), findsNothing);
      expect(find.byTooltip('Analytics & Export'), findsNothing);

      service.dispose();
    });
  });

  group('EditPostDialog', () {
    testWidgets(
        'omits link/form editor and updates title, description, department, and academic year',
        (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(() => tester.view.resetPhysicalSize());

      final service = MockDataService();
      final post = PostModel(
        id: 'edit-1',
        title: 'Old Title',
        description: 'Old Description',
        category: PostCategory.academic,
        department: 'All Departments',
        targetYear: 'Second Year',
        authorName: 'Faculty',
        authorRole: UserRole.faculty,
        authorId: 'f1',
        timestamp: DateTime(2026, 8, 1),
      );

      PostModel? result;
      await tester.pumpWidget(
        ChangeNotifierProvider<MockDataService>.value(
          value: service,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => ElevatedButton(
                  onPressed: () async {
                    result = await showEditPostDialog(
                      ctx,
                      post: post,
                      accent: const Color(0xFF312E81),
                    );
                  },
                  child: const Text('Open Edit'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Open Edit'));
      await tester.pumpAndSettle();

      expect(find.text('+ Add Link'), findsNothing);
      expect(find.text('+ Add Form'), findsNothing);
      expect(find.text('Target Department'), findsOneWidget);
      expect(find.text('Target Academic Year'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Title'),
        'Updated Title',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Description'),
        'Updated Description',
      );

      final dept = service.config.departments.first;
      await tester.tap(find.text('All Departments'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(dept).last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Second Year'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All Academic Years').last);
      await tester.pumpAndSettle();

      await tester.tap(find.text('Save Changes'));
      await tester.pumpAndSettle();

      expect(result, isNotNull);
      expect(result!.title, 'Updated Title');
      expect(result!.description, 'Updated Description');
      expect(result!.department, dept);
      expect(result!.targetYear, isNull);

      service.dispose();
    });
  });
}
