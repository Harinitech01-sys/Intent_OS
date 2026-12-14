import 'agent_intent.dart';
import 'intent_parser.dart';
import 'action_plan.dart';
import 'approval_controller.dart';
import 'execution_gate.dart';
import '../data/notes_repository.dart';

enum NoteResolutionStatus { found, missing, ambiguous }

class NoteResolution {
  final NoteResolutionStatus status;
  final Map<String, dynamic>? note;
  final List<Map<String, dynamic>> matches;

  const NoteResolution({
    required this.status,
    this.note,
    this.matches = const [],
  });
}

class IntentOSAgent {
  final IntentParser parser = IntentParser();
  final ActionPlanner planner = ActionPlanner();
  final ApprovalController approval = ApprovalController();
  final ExecutionGate executionGate = ExecutionGate();
  final NotesRepository notesRepository;

  ActionPlan? currentPlan;

  IntentOSAgent({NotesRepository? notesRepository})
    : notesRepository = notesRepository ?? NotesRepository();

  Future<List<Map<String, dynamic>>> searchSavedNotes(String query) {
    return notesRepository.searchNotes(query);
  }

  Future<NoteResolution> openMatchingNote(String reference) async {
    final matches = await notesRepository.searchNotes(reference);

    if (matches.isEmpty) {
      return const NoteResolution(status: NoteResolutionStatus.missing);
    }

    if (matches.length > 1) {
      return NoteResolution(
        status: NoteResolutionStatus.ambiguous,
        matches: matches,
      );
    }

    return NoteResolution(
      status: NoteResolutionStatus.found,
      note: matches.first,
    );
  }

  Future<Map<String, dynamic>?> findHeading(
    String noteReference,
    String heading,
  ) async {
    final resolution = await openMatchingNote(noteReference);
    if (resolution.status != NoteResolutionStatus.found ||
        resolution.note == null) {
      return null;
    }

    return notesRepository.findHeading(resolution.note!, heading);
  }

  Future<String?> findParagraph(String noteReference, String query) async {
    final resolution = await openMatchingNote(noteReference);
    if (resolution.status != NoteResolutionStatus.found ||
        resolution.note == null) {
      return null;
    }

    return notesRepository.findParagraph(resolution.note!, query);
  }

  Future<Map<String, dynamic>> prepareCopyBelowHeading({
    required String sourceReference,
    required String targetReference,
    required String heading,
  }) {
    return notesRepository.previewCopyBelowHeading(
      sourceReference: sourceReference,
      targetReference: targetReference,
      heading: heading,
    );
  }

  ActionPlan createModificationApproval({
    required Map<String, dynamic> preview,
    required int contextVersion,
  }) {
    if (preview['status'] != 'ready') {
      return planner.createPlan(const AgentIntent(action: AgentAction.unknown));
    }

    final target = preview['targetNote'] as Map<String, dynamic>;
    final updatedContent = preview['updatedContent'].toString();
    final fingerprint =
        '${target['id']}|${preview['originalContent']}|'
        '${preview['insertedContent']}';

    final intent = AgentIntent(
      action: AgentAction.insertTextBelowHeading,
      sourceNote: preview['sourceNote']['id']?.toString(),
      targetNote: target['id']?.toString(),
      heading: preview['heading']?.toString(),
      content: updatedContent,
      payloadFingerprint: fingerprint,
    );
    final plan = planner.createPlan(intent);
    currentPlan = plan;
    approval.createRequest(plan: plan, contextVersion: contextVersion);
    return plan;
  }

  Future<bool> applyApprovedCopy({
    required Map<String, dynamic> preview,
    required int currentContextVersion,
  }) async {
    if (preview['status'] != 'ready') {
      return false;
    }

    if (!authorizeExecution(currentContextVersion: currentContextVersion)) {
      return false;
    }

    final target = preview['targetNote'] as Map<String, dynamic>;
    final id = target['id']?.toString();
    if (id == null) {
      executionGate.fail(approval: approval);
      return false;
    }

    final saved = await notesRepository.applyContentChange(
      id: id,
      expectedOriginalContent: preview['originalContent'].toString(),
      updatedContent: preview['updatedContent'].toString(),
    );
    if (saved) {
      executionGate.complete(approval: approval);
    } else {
      executionGate.fail(approval: approval);
    }
    return saved;
  }

  Map<String, dynamic> prepareSaveAsNewNote({required String content}) {
    return notesRepository.previewSaveAsNewNote(content: content);
  }

  ActionPlan createSaveApproval({
    required Map<String, dynamic> preview,
    required int contextVersion,
  }) {
    if (preview['status'] != 'ready') {
      return planner.createPlan(const AgentIntent(action: AgentAction.unknown));
    }

    final content = preview['updatedContent'].toString();
    final intent = AgentIntent(
      action: AgentAction.saveAsNewNote,
      content: content,
      payloadFingerprint: content,
    );
    final plan = planner.createPlan(intent);
    currentPlan = plan;
    approval.createRequest(plan: plan, contextVersion: contextVersion);
    return plan;
  }

  Future<Map<String, dynamic>?> applyApprovedSave({
    required Map<String, dynamic> preview,
    required int currentContextVersion,
  }) async {
    if (preview['status'] != 'ready') {
      return null;
    }

    if (!authorizeExecution(currentContextVersion: currentContextVersion)) {
      return null;
    }

    final saved = await notesRepository.saveVerifiedNote(
      content: preview['updatedContent'].toString(),
    );
    if (saved != null) {
      executionGate.complete(approval: approval);
    } else {
      executionGate.fail(approval: approval);
    }
    return saved;
  }

  ActionPlan understandCommand(String command, {required int contextVersion}) {
    final intent = parser.parse(command);

    if (intent.action == AgentAction.cancel) {
      approval.reject();

      final plan = planner.createPlan(intent);
      currentPlan = plan;
      return plan;
    }

    final plan = planner.createPlan(intent);
    currentPlan = plan;

    if (intent.action == AgentAction.unknown) {
      return plan;
    }

    if (plan.requiresApproval) {
      approval.createRequest(plan: plan, contextVersion: contextVersion);
    }

    return plan;
  }

  ApprovalStatus approveCommand({
    required String originalCommand,
    required int currentContextVersion,
  }) {
    final intent = parser.parse(originalCommand);

    if (intent.action == AgentAction.unknown ||
        intent.action == AgentAction.cancel) {
      return ApprovalStatus.invalid;
    }

    final latestPlan = planner.createPlan(intent);

    return approval.approve(
      currentPlan: latestPlan,
      currentContextVersion: currentContextVersion,
    );
  }

  bool authorizeExecution({required int currentContextVersion}) {
    final plan = currentPlan;

    if (plan == null) {
      return false;
    }

    return executionGate.canExecute(
      approval: approval,
      currentPlan: plan,
      currentContextVersion: currentContextVersion,
    );
  }

  ApprovalStatus approveModification({required int currentContextVersion}) {
    final plan = currentPlan;
    if (plan == null) {
      return ApprovalStatus.invalid;
    }

    return approval.approve(
      currentPlan: plan,
      currentContextVersion: currentContextVersion,
    );
  }

  void rejectCommand() {
    approval.reject();
  }
}
