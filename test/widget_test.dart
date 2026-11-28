import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:campus_navigator/main.dart';
import 'package:campus_navigator/theme.dart';

void main() {
  setUp(() {
    AppTheme.useGoogleFonts = false;
    SharedPreferences.setMockInitialValues({});
  });

  Future<void> pumpApp(WidgetTester tester) async {
    tester.view.physicalSize = const Size(900, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: CampusNavigatorApp()));
  }

  testWidgets('guest opens a section from Quick access', (tester) async {
    await pumpApp(tester);
    expect(find.text('Campus Navigator'), findsOneWidget);
    await tester.tap(find.text('Continue as guest'));
    await tester.pumpAndSettle();

    expect(find.text('Where do you want to go today?'), findsOneWidget);
    await tester.tap(find.text('Labs'));
    await tester.pumpAndSettle();
    expect(find.text('Computer Lab 2'), findsOneWidget);
  });

  testWidgets('guest switches to Wah campus; other campuses are coming soon', (tester) async {
    await pumpApp(tester);
    await tester.tap(find.text('Continue as guest'));
    await tester.pumpAndSettle();

    expect(find.text('COMSATS Islamabad'), findsOneWidget); // campus button
    await tester.tap(find.text('COMSATS Islamabad'));
    await tester.pumpAndSettle();
    expect(find.text('Choose your campus'), findsOneWidget);
    expect(find.text('Coming soon'), findsNWidgets(5));

    await tester.tap(find.text('COMSATS Wah Campus'));
    await tester.pumpAndSettle();
    expect(find.text('COMSATS Wah'), findsOneWidget);
    expect(find.text('Department Offices'), findsOneWidget);
    expect(find.text('Labs'), findsNothing); // Islamabad-only section is hidden

    await tester.tap(find.text('Department Offices'));
    await tester.pumpAndSettle();
    expect(find.text('Computer Science Department'), findsOneWidget);
  });

  testWidgets('admin demo login shows the dashboard', (tester) async {
    await pumpApp(tester);
    await tester.enterText(find.byType(TextField).at(0), 'admin@campus.edu');
    await tester.enterText(find.byType(TextField).at(1), 'admin123');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();
    expect(find.text('Add Section'), findsOneWidget);
    expect(find.text('Send Announcement'), findsOneWidget);
  });
}
