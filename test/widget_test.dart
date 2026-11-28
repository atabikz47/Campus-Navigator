import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:campus_navigator/main.dart';

void main() {
  testWidgets('guest can open a seeded section', (tester) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: CampusNavigatorApp()));

    expect(find.text('Campus Navigator'), findsOneWidget);
    await tester.tap(find.text('Continue as guest'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Labs'));
    await tester.pumpAndSettle();
    expect(find.text('Computer Lab 1'), findsOneWidget);
  });

  testWidgets('admin demo login reaches the admin dashboard', (tester) async {
    tester.view.physicalSize = const Size(900, 1400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const ProviderScope(child: CampusNavigatorApp()));
    await tester.enterText(find.byType(TextField).at(0), 'admin@campus.edu');
    await tester.enterText(find.byType(TextField).at(1), 'admin123');
    await tester.tap(find.text('Sign in').last);
    await tester.pumpAndSettle();
    expect(find.text('Add Section'), findsOneWidget);
  });
}


