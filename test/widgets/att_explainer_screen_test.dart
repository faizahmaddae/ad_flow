import 'package:ad_flow/src/consent/explainer_content.dart';
import 'package:ad_flow/src/widgets/att_explainer_screen.dart';
// Deprecated in Flutter 3.50 in favour of package:material_ui, which needs
// Flutter >= 3.47 and does not share Material types with apps on older
// Flutter; migrate once the package floor reaches 3.50.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const content = AttExplainerContent(
    title: 'About tracking here',
    description: 'Apple will ask on the next screen.',
    footnote: 'It will not change how many ads you see.',
    continueLabel: 'Next',
  );

  // Pumps a button that opens the primer; if [capture] is given it receives
  // the Future returned by `show(...)` so a test can await its completion.
  Future<void> pumpAndOpen(
    WidgetTester tester, {
    void Function(Future<void>)? capture,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Center(
            child: ElevatedButton(
              onPressed: () {
                final future = AttExplainerScreen.show(context, content);
                capture?.call(future);
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('renders the title, description and footnote', (tester) async {
    await pumpAndOpen(tester);
    expect(find.text('About tracking here'), findsOneWidget);
    expect(find.text('Apple will ask on the next screen.'), findsOneWidget);
    expect(
      find.text('It will not change how many ads you see.'),
      findsOneWidget,
    );
    expect(find.text('Next'), findsOneWidget);
  });

  testWidgets('the continue button dismisses the primer', (tester) async {
    Future<void>? result;
    await pumpAndOpen(tester, capture: (f) => result = f);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();
    await result; // completes on dismissal
    expect(find.text('About tracking here'), findsNothing);
  });

  testWidgets('renders the shipped default copy', (tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AttExplainerScreen(content: AttExplainerContent()),
      ),
    );
    expect(find.text('About tracking'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);
  });
}
