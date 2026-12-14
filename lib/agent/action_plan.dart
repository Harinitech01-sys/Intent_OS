
import 'agent_intent.dart';

class ActionPlan {
  final AgentIntent intent;
  final List<String> steps;
  final bool requiresApproval;

  const ActionPlan({
    required this.intent,
    required this.steps,
    this.requiresApproval = true,
  });
}

class ActionPlanner {
  ActionPlan createPlan(AgentIntent intent) {
    switch (intent.action) {
      case AgentAction.listNotes:
        return ActionPlan(
          intent: intent,
          steps: [
            'Read the saved notes',
            'Display the notes to the user',
          ],
        );

      case AgentAction.openNote:
        return ActionPlan(
          intent: intent,
          steps: [
            'Find the requested note',
            'Show the note to the user',
          ],
        );

      case AgentAction.insertTextBelowHeading:
        return ActionPlan(
          intent: intent,
          steps: [
            'Find the source note',
            'Find the target note',
            'Locate the requested heading',
            'Prepare the text insertion',
            'Show a preview to the user',
            'Wait for explicit approval',
          ],
        );

      case AgentAction.saveAsNewNote:
        return ActionPlan(
          intent: intent,
          steps: [
            'Prepare a new note',
            'Show the note content',
            'Wait for explicit approval',
          ],
        );

      case AgentAction.cancel:
        return ActionPlan(
          intent: intent,
          steps: ['Cancel the pending operation'],
          requiresApproval: false,
        );

      case AgentAction.copyNote:
      case AgentAction.unknown:
        return ActionPlan(
          intent: intent,
          steps: ['Ask the user to clarify the command'],
        );
    }
  }
}
