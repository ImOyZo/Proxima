import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:proxima/core/theme/app_theme.dart';
import 'package:proxima/features/simulation/presentation/pages/career_simulation_page.dart';

void main() {
  testWidgets('CareerSimulationPage renders jobdesk analyzer state without errors', (WidgetTester tester) async {
    // Set window size to ensure off-screen list elements are laid out
    tester.view.physicalSize = const Size(1200, 1600);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
    });

    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          theme: AppTheme.lightTheme,
          home: const CareerSimulationPage(),
        ),
      ),
    );
    
    // Tap on the Jobdesk Analyzer card to switch to SimulationState.jobdeskAnalyzer
    final cardFinder = find.text('Jobdesk Analyzer');
    expect(cardFinder, findsOneWidget);
    await tester.tap(cardFinder);
    await tester.pumpAndSettle();
    
    // The intro explains the role search; there are no made-up job listings.
    expect(find.textContaining('Type a job title'), findsOneWidget);
    expect(find.textContaining('Enter custom job'), findsOneWidget);
    expect(find.textContaining('Analyze my target role'), findsOneWidget);
    expect(find.textContaining('LinkedIn'), findsNothing);
  });
}
