import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:provider/provider.dart';
import 'package:student_hub/screens/auth_screen.dart';
import 'package:student_hub/services/mock_data_service.dart';
import 'package:student_hub/widgets/mit_id_input_field.dart';

void main() {
  testWidgets('MitIdInputField keeps UG locked, branch editable, and uses 47401 default',
      (tester) async {
    String latestId = '';
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: MitIdInputField(
            initialValue: 'MIT25-A-03-UG-CSE-47401',
            department: 'Computer Science & Engineering',
            year: '2nd Year',
            onChanged: (v) => latestId = v,
          ),
        ),
      ),
    );

    expect(find.text('UG'), findsOneWidget);
    expect(find.text('PG'), findsNothing);
    expect(find.textContaining('47401'), findsWidgets);

    // Branch field (CSE) should be an editable TextField, not locked
    final branchField = find.widgetWithText(TextField, 'CSE').first;
    expect(branchField, findsOneWidget);
    await tester.enterText(branchField, 'ECE');
    await tester.pump();
    expect(latestId, 'MIT25-A-03-UG-ECE-47401');
  });

  testWidgets('AuthScreen toggles Create Account / Log In and validates email & 8-char password',
      (tester) async {
    final dataService = MockDataService();
    await tester.pumpWidget(
      ChangeNotifierProvider.value(
        value: dataService,
        child: MaterialApp(
          home: AuthScreen(onLoginComplete: () {}),
        ),
      ),
    );

    // Create Account mode is default; Log In toggle is also visible
    expect(find.text('Create Account'), findsOneWidget);
    expect(find.text('Log In'), findsOneWidget);

    expect(find.text('Email (@mit.asia or @gmail.com)'), findsOneWidget);
    expect(find.text('Password (min 8 chars)'), findsOneWidget);

    // Switching to Log In shows Forgot Password?
    await tester.tap(find.text('Log In'));
    await tester.pumpAndSettle();
    expect(find.text('Forgot Password?'), findsOneWidget);

    // Switch back to Create Account and test validation
    await tester.tap(find.text('Create Account'));
    await tester.pumpAndSettle();

    // Enter invalid email domain & short password
    await tester.enterText(find.widgetWithText(TextFormField, 'Full Name'), 'Test User');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email (@mit.asia or @gmail.com)'),
      'user@yahoo.com',
    );
    await tester.enterText(find.widgetWithText(TextFormField, 'Mobile Number'), '9876543210');
    await tester.enterText(find.widgetWithText(TextFormField, 'Password (min 8 chars)'), '12345');

    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    expect(find.text('Use @mit.asia or @gmail.com email only'), findsOneWidget);
    expect(find.text('Password must be at least 8 characters'), findsOneWidget);
  });
}
