import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intentos/agent/intent_os_agent.dart';
import 'package:intentos/agent/agent_intent.dart';
import 'package:intentos/agent/approval_controller.dart';
import 'package:intentos/data/notes_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('plugins.flutter.io/path_provider');

  late Directory tempDirectory;
  late NotesRepository repository;
  late IntentOSAgent agent;

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp(
      'intentos_agent_test_',
    );

    repository = NotesRepository();

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getApplicationDocumentsDirectory') {
            return tempDirectory.path;
          }
          return null;
        });

    agent = IntentOSAgent(notesRepository: repository);
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);

    if (await tempDirectory.exists()) {
      await tempDirectory.delete(recursive: true);
    }
  });

  test('Agent understands a copy and paste command', () {
    final plan = agent.understandCommand(
      'copy Python notes and paste it into Note 4 below heading Functions',
      contextVersion: 1,
    );

    expect(plan.intent.action, AgentAction.insertTextBelowHeading);

    expect(plan.intent.sourceNote, 'Python notes');
    expect(plan.intent.targetNote, 'Note 4');
    expect(plan.intent.heading, 'Functions');
  });

  test('Agent creates an approval request', () {
    agent.understandCommand(
      'copy Python notes and paste it into Note 4 below heading Functions',
      contextVersion: 1,
    );

    expect(agent.approval.status, ApprovalStatus.pending);
  });

  test('Agent approves an unchanged command', () {
    const command =
        'copy Python notes and paste it into Note 4 below heading Functions';

    agent.understandCommand(command, contextVersion: 1);

    final result = agent.approveCommand(
      originalCommand: command,
      currentContextVersion: 1,
    );

    expect(result, ApprovalStatus.approved);
  });

  test('Agent rejects a changed context', () {
    const command =
        'copy Python notes and paste it into Note 4 below heading Functions';

    agent.understandCommand(command, contextVersion: 1);

    final result = agent.approveCommand(
      originalCommand: command,
      currentContextVersion: 2,
    );

    expect(result, ApprovalStatus.invalid);
  });

  test('Agent rejects an unknown command', () {
    final plan = agent.understandCommand(
      'do something magical',
      contextVersion: 1,
    );

    expect(plan.intent.action, AgentAction.unknown);
    expect(agent.approval.request, isNull);
  });

  test('Agent can reject a pending operation', () {
    agent.understandCommand(
      'copy Python notes and paste it into Note 4 below heading Functions',
      contextVersion: 1,
    );

    agent.rejectCommand();

    expect(agent.approval.status, ApprovalStatus.rejected);
  });

  test('Agent searches existing saved notes', () async {
    await repository.addNote(content: 'Python notes\nFunctions');

    final matches = await agent.searchSavedNotes('Python');

    expect(matches.length, 1);
    expect(matches.first['content'], contains('Functions'));
  });

  test('Agent opens an unambiguous matching note', () async {
    await repository.addNote(content: 'Meeting Notes\nDiscuss deployment');

    final result = await agent.openMatchingNote('Meeting Notes');

    expect(result.status, NoteResolutionStatus.found);
    expect(result.note, isNotNull);
  });

  test('Agent reports missing and ambiguous note matches', () async {
    await repository.addNote(content: 'Project Alpha');
    await repository.addNote(content: 'Project Beta');

    final missing = await agent.openMatchingNote('Unknown');
    final ambiguous = await agent.openMatchingNote('Project');

    expect(missing.status, NoteResolutionStatus.missing);
    expect(ambiguous.status, NoteResolutionStatus.ambiguous);
    expect(ambiguous.matches.length, 2);
  });

  test('Agent reads heading and paragraph content', () async {
    await repository.addNote(
      content: 'Study Guide\n\n## Functions\nA function is reusable code.',
    );

    final heading = await agent.findHeading('Study Guide', 'Functions');
    final paragraph = await agent.findParagraph('Study Guide', 'reusable');

    expect(heading, isNotNull);
    expect(heading!['paragraph'], 'A function is reusable code.');
    expect(paragraph, '## Functions\nA function is reusable code.');
  });

  test('Agent previews copy without changing notes', () async {
    await repository.addNote(content: 'Python notes\nUse def.');
    await repository.addNote(
      content: 'Study Plan\n\nFunctions\nExisting text.',
    );

    final preview = await agent.prepareCopyBelowHeading(
      sourceReference: 'Python notes',
      targetReference: 'Study Plan',
      heading: 'Functions',
    );

    expect(preview['status'], 'ready');

    final target = preview['targetNote'] as Map<String, dynamic>;
    expect(
      (await repository.getNoteById(target['id'].toString()))!['content'],
      isNot(contains('Use def.')),
    );
  });

  test('Agent applies copy only after exact approval', () async {
    await repository.addNote(content: 'Python notes\nUse def.');
    await repository.addNote(
      content: 'Study Plan\n\nFunctions\nExisting text.',
    );

    final preview = await agent.prepareCopyBelowHeading(
      sourceReference: 'Python notes',
      targetReference: 'Study Plan',
      heading: 'Functions',
    );
    agent.createModificationApproval(preview: preview, contextVersion: 1);

    expect(
      agent.approveModification(currentContextVersion: 1),
      ApprovalStatus.approved,
    );

    final applied = await agent.applyApprovedCopy(
      preview: preview,
      currentContextVersion: 1,
    );
    expect(applied, isTrue);

    final target = preview['targetNote'] as Map<String, dynamic>;
    final saved = await repository.getNoteById(target['id'].toString());
    expect(saved!['content'], contains('Use def.'));
  });

  test('Agent blocks replay of approved copy', () async {
    await repository.addNote(content: 'Python notes\nUse def.');
    await repository.addNote(
      content: 'Study Plan\n\nFunctions\nExisting text.',
    );

    final preview = await agent.prepareCopyBelowHeading(
      sourceReference: 'Python notes',
      targetReference: 'Study Plan',
      heading: 'Functions',
    );
    agent.createModificationApproval(preview: preview, contextVersion: 1);
    agent.approveModification(currentContextVersion: 1);

    expect(
      await agent.applyApprovedCopy(preview: preview, currentContextVersion: 1),
      isTrue,
    );
    expect(
      await agent.applyApprovedCopy(preview: preview, currentContextVersion: 1),
      isFalse,
    );
  });

  test('Agent saves extracted text only after approval', () async {
    final preview = agent.prepareSaveAsNewNote(content: 'Extracted text');
    agent.createSaveApproval(preview: preview, contextVersion: 1);

    expect(
      agent.approveModification(currentContextVersion: 1),
      ApprovalStatus.approved,
    );

    final saved = await agent.applyApprovedSave(
      preview: preview,
      currentContextVersion: 1,
    );

    expect(saved, isNotNull);
    expect(saved!['content'], 'Extracted text');
  });
}
