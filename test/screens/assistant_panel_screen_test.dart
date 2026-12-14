import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intentos/screens/assistant_panel_screen.dart';

void main() {
  testWidgets('interprets a command and requires explicit approval', (
    tester,
  ) async {
    await tester.pumpWidget(const MaterialApp(home: AssistantPanelScreen()));

    await tester.enterText(find.byType(TextField), 'list notes');
    await tester.tap(find.text('Interpret'));
    await tester.pumpAndSettle();

    expect(find.textContaining('Intent: listNotes'), findsOneWidget);
    expect(find.text('Approve and run'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
  });

  testWidgets('cancel rejects a pending action', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AssistantPanelScreen()));

    await tester.enterText(find.byType(TextField), 'list notes');
    await tester.tap(find.text('Interpret'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Action cancelled.'), findsOneWidget);
    expect(find.text('Approve and run'), findsNothing);
  });

  testWidgets('previews a new note and requires approval', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AssistantPanelScreen()));

    await tester.enterText(
      find.byType(TextField),
      'save new note: approved content',
    );
    await tester.tap(find.text('Interpret'));
    await tester.pumpAndSettle();

    expect(find.text('approved content'), findsOneWidget);
    expect(find.text('Approve and run'), findsOneWidget);

    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();

    expect(find.text('Action cancelled.'), findsOneWidget);
    expect(find.text('Approved note saved.'), findsNothing);
  });
}
