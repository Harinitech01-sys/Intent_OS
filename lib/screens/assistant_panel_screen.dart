import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';

import '../agent/agent_intent.dart';
import '../agent/approval_controller.dart';
import '../agent/intent_os_agent.dart';

class AssistantPanelScreen extends StatefulWidget {
  const AssistantPanelScreen({super.key});

  @override
  State<AssistantPanelScreen> createState() => _AssistantPanelScreenState();
}

class _AssistantPanelScreenState extends State<AssistantPanelScreen> {
  final IntentOSAgent _agent = IntentOSAgent();
  final SpeechToText _speech = SpeechToText();
  final TextEditingController _commandController = TextEditingController();
  int _contextVersion = 0;
  String? _message;
  String? _preview;
  Map<String, dynamic>? _pendingPreview;
  List<Map<String, dynamic>> _notes = const [];
  bool _isListening = false;
  bool _isExecuting = false;

  Future<void> _submitCommand() async {
    final command = _commandController.text.trim();
    if (command.isEmpty || _isExecuting) return;

    setState(() {
      _isExecuting = true;
      _message = null;
      _preview = null;
      _pendingPreview = null;
      _notes = const [];
    });

    try {
      _agent.rejectCommand();
      var plan = _agent.understandCommand(
        command,
        contextVersion: ++_contextVersion,
      );
      final action = plan.intent.action;

      if (action == AgentAction.cancel) {
        setState(() => _message = 'Pending action cancelled.');
        return;
      }

      if (action == AgentAction.insertTextBelowHeading) {
        final preview = await _agent.prepareCopyBelowHeading(
          sourceReference: plan.intent.sourceNote ?? '',
          targetReference: plan.intent.targetNote ?? '',
          heading: plan.intent.heading ?? '',
        );
        if (preview['status'] != 'ready') {
          _agent.rejectCommand();
          setState(() {
            _message =
                preview['message']?.toString() ?? 'Could not prepare preview.';
          });
          return;
        }
        _agent.rejectCommand();
        plan = _agent.createModificationApproval(
          preview: preview,
          contextVersion: _contextVersion,
        );
        _pendingPreview = preview;
        final source = preview['sourceNote'] as Map<String, dynamic>;
        final target = preview['targetNote'] as Map<String, dynamic>;
        setState(() {
          _preview =
              'Copy:\n${source['content']}\n\nInto "${target['content']}"'
              '\n\nProposed result:\n${preview['updatedContent']}';
        });
      } else if (action == AgentAction.saveAsNewNote) {
        final content = _contentToSave(command);
        final preview = _agent.prepareSaveAsNewNote(content: content);
        if (preview['status'] != 'ready') {
          _agent.rejectCommand();
          setState(() {
            _message = 'Use “save new note: your text” to provide content.';
          });
          return;
        }
        _agent.rejectCommand();
        plan = _agent.createSaveApproval(
          preview: preview,
          contextVersion: _contextVersion,
        );
        _pendingPreview = preview;
        setState(() => _preview = preview['updatedContent']?.toString());
      }

      if (action == AgentAction.unknown) {
        setState(
          () => _message =
              'I could not interpret that command. Try “list notes”, “open <note>”, or “save new note: <text>”.',
        );
      } else {
        setState(() {
          _message = 'Intent: ${action.name}\n${plan.steps.join(' → ')}';
        });
      }
    } catch (error) {
      setState(() => _message = 'Could not prepare command: $error');
    } finally {
      if (mounted) setState(() => _isExecuting = false);
    }
  }

  String _contentToSave(String command) {
    final separator = command.indexOf(':');
    if (separator < 0) return '';
    return command.substring(separator + 1).trim();
  }

  Future<void> _approveCommand() async {
    if (_isExecuting) return;
    final command = _commandController.text.trim();
    final action = _agent.currentPlan?.intent.action;
    if (action == null || action == AgentAction.unknown) return;

    setState(() {
      _isExecuting = true;
      _message = null;
    });
    try {
      final isPreparedMutation =
          action == AgentAction.insertTextBelowHeading ||
          action == AgentAction.saveAsNewNote;
      final approvalStatus = isPreparedMutation
          ? _agent.approveModification(currentContextVersion: _contextVersion)
          : _agent.approveCommand(
              originalCommand: command,
              currentContextVersion: _contextVersion,
            );
      if (approvalStatus != ApprovalStatus.approved) {
        setState(
          () => _message = 'Approval was not accepted: ${approvalStatus.name}.',
        );
        return;
      }
      if (!isPreparedMutation &&
          !_agent.authorizeExecution(currentContextVersion: _contextVersion)) {
        setState(
          () => _message = 'Execution was blocked by the approval gate.',
        );
        return;
      }

      switch (action) {
        case AgentAction.listNotes:
          final notes = await _agent.notesRepository.getAllNotes();
          _agent.executionGate.complete(approval: _agent.approval);
          setState(() {
            _notes = notes;
            _message = 'Found ${notes.length} saved note(s).';
          });
        case AgentAction.openNote:
          final result = await _agent.openMatchingNote(
            _agent.currentPlan!.intent.targetNote ?? '',
          );
          _agent.executionGate.complete(approval: _agent.approval);
          setState(() {
            _message = switch (result.status) {
              NoteResolutionStatus.found =>
                result.note?['content']?.toString() ?? 'Note has no content.',
              NoteResolutionStatus.missing => 'No matching note was found.',
              NoteResolutionStatus.ambiguous =>
                'More than one note matches; use a more specific name.',
            };
          });
        case AgentAction.insertTextBelowHeading:
          final saved = await _agent.applyApprovedCopy(
            preview: _pendingPreview!,
            currentContextVersion: _contextVersion,
          );
          setState(
            () => _message = saved
                ? 'Approved change applied.'
                : 'The approved change could not be applied.',
          );
        case AgentAction.saveAsNewNote:
          final saved = await _agent.applyApprovedSave(
            preview: _pendingPreview!,
            currentContextVersion: _contextVersion,
          );
          setState(
            () => _message = saved == null
                ? 'The note could not be saved.'
                : 'Approved note saved.',
          );
        case AgentAction.cancel:
        case AgentAction.copyNote:
        case AgentAction.unknown:
          _agent.executionGate.fail(approval: _agent.approval);
          setState(
            () => _message =
                'This action cannot be executed from the assistant panel.',
          );
      }
    } catch (error) {
      if (_agent.approval.status == ApprovalStatus.executing) {
        _agent.executionGate.fail(approval: _agent.approval);
      }
      setState(() => _message = 'Execution failed: $error');
    } finally {
      if (mounted) setState(() => _isExecuting = false);
    }
  }

  void _cancelCommand() {
    _agent.approval.cancel();
    setState(() {
      _preview = null;
      _message = 'Action cancelled.';
    });
  }

  Future<void> _toggleListening() async {
    if (_isListening) {
      await _speech.stop();
      if (mounted) setState(() => _isListening = false);
      return;
    }
    late final bool available;
    try {
      available = await _speech.initialize(
        onStatus: (status) {
          if (status == 'done' || status == 'notListening') {
            if (mounted) setState(() => _isListening = false);
          }
        },
        onError: (error) {
          if (mounted) {
            setState(() => _message = 'Voice input failed: ${error.errorMsg}');
          }
        },
      );
    } catch (error) {
      if (mounted) setState(() => _message = 'Voice input failed: $error');
      return;
    }
    if (!available) {
      if (mounted) {
        setState(() => _message = 'Speech recognition is unavailable.');
      }
      return;
    }
    if (mounted) setState(() => _isListening = true);
    await _speech.listen(
      onResult: (result) {
        if (!mounted) return;
        setState(() {
          _commandController.text = result.recognizedWords;
          _commandController.selection = TextSelection.collapsed(
            offset: _commandController.text.length,
          );
        });
      },
    );
  }

  @override
  void dispose() {
    _speech.stop();
    _commandController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final plan = _agent.currentPlan;
    final canApprove =
        plan != null &&
        plan.intent.action != AgentAction.unknown &&
        plan.intent.action != AgentAction.cancel &&
        _agent.approval.status == ApprovalStatus.pending;

    return Scaffold(
      backgroundColor: const Color(0xFF050505),
      appBar: AppBar(
        title: const Text('IntentOS Assistant'),
        backgroundColor: const Color(0xFF050505),
      ),
      body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          const Text(
            'Commands are interpreted locally. Proposed actions require your approval.',
            style: TextStyle(color: Colors.white70),
          ),
          const SizedBox(height: 18),
          TextField(
            controller: _commandController,
            minLines: 2,
            maxLines: 5,
            decoration: InputDecoration(
              hintText: 'Type a command…',
              filled: true,
              fillColor: const Color(0xFF10151D),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: _isExecuting ? null : _toggleListening,
                icon: Icon(_isListening ? Icons.stop : Icons.mic),
                label: Text(_isListening ? 'Stop voice input' : 'Use voice'),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: _isExecuting ? null : _submitCommand,
                child: const Text('Interpret'),
              ),
            ],
          ),
          if (_message != null) ...[
            const SizedBox(height: 18),
            _infoCard('Intent and status', _message!),
          ],
          if (_preview != null) ...[
            const SizedBox(height: 12),
            _infoCard('Proposed action', _preview!),
          ],
          if (_notes.isNotEmpty)
            ..._notes.map(
              (note) =>
                  _infoCard('Saved note', note['content']?.toString() ?? ''),
            ),
          if (canApprove) ...[
            const SizedBox(height: 18),
            Wrap(
              spacing: 10,
              children: [
                FilledButton.icon(
                  onPressed: _isExecuting ? null : _approveCommand,
                  icon: const Icon(Icons.check),
                  label: const Text('Approve and run'),
                ),
                OutlinedButton.icon(
                  onPressed: _isExecuting ? null : _cancelCommand,
                  icon: const Icon(Icons.close),
                  label: const Text('Cancel'),
                ),
              ],
            ),
          ],
          if (plan != null &&
              plan.intent.action != AgentAction.unknown &&
              plan.intent.action != AgentAction.cancel) ...[
            const SizedBox(height: 8),
            Text(
              'Approval status: ${_agent.approval.status.name}',
              style: const TextStyle(color: Colors.white54),
            ),
          ],
          if (_isExecuting) ...[
            const SizedBox(height: 16),
            const LinearProgressIndicator(color: Color(0xFF00D9FF)),
          ],
        ],
      ),
    );
  }

  Widget _infoCard(String title, String content) {
    return Card(
      color: const Color(0xFF10151D),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: const TextStyle(color: Color(0xFF00D9FF))),
            const SizedBox(height: 6),
            SelectableText(content),
          ],
        ),
      ),
    );
  }
}
