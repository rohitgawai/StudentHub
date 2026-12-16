import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:student_hub/screens/department_feed_screen.dart';
import 'package:student_hub/screens/discover_screen.dart';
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
}
