import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intentos/data/notes_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('plugins.flutter.io/path_provider');

  late Directory tempDirectory;
  late NotesRepository repository;

  setUp(() async {
    tempDirectory = await Directory.systemTemp.createTemp('intentos_test_');

    repository = NotesRepository();

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          if (call.method == 'getApplicationDocumentsDirectory') {
            return tempDirectory.path;
          }

          return null;
        });
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);

    if (await tempDirectory.exists()) {
      await tempDirectory.delete(recursive: true);
    }
  });

  test('Add and retrieve a note', () async {
    await repository.addNote(content: 'Hello IntentOS');

    final notes = await repository.getAllNotes();

    expect(notes.length, 1);
    expect(notes.first['content'], 'Hello IntentOS');
  });

  test('Find a note by ID', () async {
    final id = await repository.addNote(content: 'Test note');

    final note = await repository.getNoteById(id);

    expect(note, isNotNull);
    expect(note!['content'], 'Test note');
  });

  test('Update an existing note', () async {
    final id = await repository.addNote(content: 'Old content');

    await repository.updateNote(
      id: id,
      updates: {'content': 'Updated content'},
    );

    final note = await repository.getNoteById(id);

    expect(note!['content'], 'Updated content');
  });

  test('Delete a note', () async {
    final id = await repository.addNote(content: 'Delete me');

    await repository.deleteNote(id);

    final notes = await repository.getAllNotes();

    expect(notes, isEmpty);
  });

  test('Save an image note with its image path', () async {
    final id = await repository.addNote(
      content: 'Extracted OCR text',
      type: 'image',
      imagePath: 'sample_image.jpg',
    );

    final note = await repository.getNoteById(id);

    expect(note!['type'], 'image');
    expect(note['imagePath'], 'sample_image.jpg');
    expect(note['content'], 'Extracted OCR text');
  });

  test('Search saved notes by title and content', () async {
    await repository.addNote(content: 'Python notes\nFunctions\nUse def.');
    await repository.addNote(content: 'Shopping\nBuy milk');

    final titleMatches = await repository.searchNotes('Python');
    final contentMatches = await repository.searchNotes('milk');

    expect(titleMatches.length, 1);
    expect(titleMatches.first['content'], contains('Python notes'));
    expect(contentMatches.length, 1);
    expect(contentMatches.first['content'], contains('Buy milk'));
  });

  test('Find heading and following paragraph', () async {
    final id = await repository.addNote(
      content:
          'Study Plan\n\nFunctions\nA function is reusable code.\n\nNext Topic',
    );
    final note = await repository.getNoteById(id);

    final result = repository.findHeading(note!, 'Functions');

    expect(result, isNotNull);
    expect(result!['paragraph'], 'A function is reusable code.');
  });

  test('Find an unambiguous matching paragraph', () async {
    await repository.addNote(
      content: 'Meeting\n\nDiscuss deployment.\n\nReview tests.',
    );
    final notes = await repository.getAllNotes();

    expect(
      repository.findParagraph(notes.first, 'deployment'),
      'Discuss deployment.',
    );
  });

  test('Preview copy below heading without changing notes', () async {
    await repository.addNote(content: 'Python notes\nUse def.');
    await repository.addNote(
      content: 'Study Plan\n\nFunctions\nExisting text.',
    );

    final preview = await repository.previewCopyBelowHeading(
      sourceReference: 'Python notes',
      targetReference: 'Study Plan',
      heading: 'Functions',
    );

    expect(preview['status'], 'ready');
    expect(preview['updatedContent'], contains('Use def.'));

    final notes = await repository.getAllNotes();
    final target = notes.singleWhere(
      (note) => note['content'].toString().contains('Study Plan'),
    );
    expect(target['content'], isNot(contains('Use def.')));
  });

  test(
    'Apply content change verifies original content and saved result',
    () async {
      final id = await repository.addNote(content: 'Original');

      final applied = await repository.applyContentChange(
        id: id,
        expectedOriginalContent: 'Original',
        updatedContent: 'Changed',
      );

      expect(applied, isTrue);
      expect((await repository.getNoteById(id))!['content'], 'Changed');
    },
  );

  test('Reject stale content changes', () async {
    final id = await repository.addNote(content: 'Changed elsewhere');

    final applied = await repository.applyContentChange(
      id: id,
      expectedOriginalContent: 'Original',
      updatedContent: 'Stale update',
    );

    expect(applied, isFalse);
    expect((await repository.getNoteById(id))!['content'], 'Changed elsewhere');
  });

  test('Save extracted text as a separate verified note', () async {
    final preview = repository.previewSaveAsNewNote(content: 'Extracted text');
    expect(preview['status'], 'ready');

    final saved = await repository.saveVerifiedNote(
      content: preview['updatedContent'].toString(),
    );

    expect(saved, isNotNull);
    expect(saved!['content'], 'Extracted text');
  });
}
