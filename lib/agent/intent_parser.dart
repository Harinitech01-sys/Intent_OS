
import 'agent_intent.dart';

class IntentParser {
  AgentIntent parse(String command) {
    final text = command.trim();
    final lower = text.toLowerCase();

    // Empty command
    if (lower.isEmpty) {
      return const AgentIntent(
        action: AgentAction.unknown,
      );
    }

    // Cancel command
    if (lower == 'cancel' || lower == 'stop') {
      return const AgentIntent(
        action: AgentAction.cancel,
      );
    }

    // List or show notes
    if ((lower.contains('list') || lower.contains('show')) &&
        lower.contains('note')) {
      return const AgentIntent(
        action: AgentAction.listNotes,
      );
    }

    // Save as a new note
    if (lower.contains('save') && lower.contains('new note')) {
      return const AgentIntent(
        action: AgentAction.saveAsNewNote,
      );
    }

    // Open a note
    if (lower.startsWith('open ')) {
      return AgentIntent(
        action: AgentAction.openNote,
        targetNote: text.substring(5).trim(),
      );
    }

    // Copy and paste below a heading
    final insertPattern = RegExp(
      r'copy (.+?) and paste (?:it )?into (.+?) below (?:the )?heading (.+)',
      caseSensitive: false,
    );

    final match = insertPattern.firstMatch(text);

    if (match != null) {
      return AgentIntent(
        action: AgentAction.insertTextBelowHeading,
        sourceNote: match.group(1)?.trim(),
        targetNote: match.group(2)?.trim(),
        heading: match.group(3)?.trim(),
      );
    }

    // Unrecognized command
    return const AgentIntent(
      action: AgentAction.unknown,
    );
  }
}
