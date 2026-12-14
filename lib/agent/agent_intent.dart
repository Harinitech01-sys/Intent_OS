enum AgentAction {
  unknown,
  listNotes,
  openNote,
  copyNote,
  insertTextBelowHeading,
  saveAsNewNote,
  cancel,
}

class AgentIntent {
  final AgentAction action;

  final String? sourceNote;
  final String? targetNote;
  final String? heading;
  final String? content;
  final String? payloadFingerprint;

  const AgentIntent({
    required this.action,
    this.sourceNote,
    this.targetNote,
    this.heading,
    this.content,
    this.payloadFingerprint,
  });
}
