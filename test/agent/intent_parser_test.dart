
import 'package:flutter_test/flutter_test.dart';
import 'package:intentos/agent/agent_intent.dart';
import 'package:intentos/agent/intent_parser.dart';

void main() {
  final parser = IntentParser();

  test('Cancel command', () {
    final result = parser.parse('cancel');

    expect(result.action, AgentAction.cancel);
  });

  test('List notes command', () {
    final result = parser.parse('show all my notes');

    expect(result.action, AgentAction.listNotes);
  });

  test('Open note command', () {
    final result = parser.parse('open Note 4');

    expect(result.action, AgentAction.openNote);
    expect(result.targetNote, 'Note 4');
  });

  test('Copy and paste command', () {
    final result = parser.parse(
      'copy Python notes and paste it into Note 4 below heading Functions',
    );

    expect(
      result.action,
      AgentAction.insertTextBelowHeading,
    );

    expect(result.sourceNote, 'Python notes');
    expect(result.targetNote, 'Note 4');
    expect(result.heading, 'Functions');
  });
}
