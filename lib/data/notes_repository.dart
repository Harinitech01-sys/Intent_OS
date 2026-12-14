import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

class NotesRepository {
  Future<File> _getNotesFile() async {
    final directory = await getApplicationDocumentsDirectory();

    return File('${directory.path}/intentos_notes.json');
  }

  // READ ALL NOTES
  Future<List<Map<String, dynamic>>> getAllNotes() async {
    final file = await _getNotesFile();

    if (!await file.exists()) {
      return [];
    }

    final data = await file.readAsString();

    if (data.trim().isEmpty) {
      return [];
    }

    final decoded = jsonDecode(data);

    if (decoded is! List) {
      throw const FormatException('Invalid notes file format.');
    }

    return decoded.map((note) {
      if (note is! Map) {
        throw const FormatException('Invalid note format.');
      }

      return Map<String, dynamic>.from(note);
    }).toList();
  }

  // SAVE A NEW NOTE
  Future<String> addNote({
    required String content,
    String type = 'voice',
    String? imagePath,
  }) async {
    final notes = await getAllNotes();

    final now = DateTime.now();
    final id = now.microsecondsSinceEpoch.toString();

    final newNote = <String, dynamic>{
      'id': id,
      'type': type,
      'content': content,
      'createdAt': now.toIso8601String(),
    };

    if (imagePath != null) {
      newNote['imagePath'] = imagePath;
    }

    notes.add(newNote);

    await _writeNotes(notes);

    return id;
  }

  // FIND A NOTE BY ID
  Future<Map<String, dynamic>?> getNoteById(String id) async {
    final notes = await getAllNotes();

    for (final note in notes) {
      if (note['id']?.toString() == id) {
        return note;
      }
    }

    return null;
  }

  // SEARCH SAVED NOTES WITHOUT CHANGING THEM
  Future<List<Map<String, dynamic>>> searchNotes(String query) async {
    final normalizedQuery = query.trim().toLowerCase();
    if (normalizedQuery.isEmpty) {
      return [];
    }

    final notes = await getAllNotes();
    final matches = <Map<String, dynamic>>[];

    for (final note in notes) {
      final id = note['id']?.toString().toLowerCase() ?? '';
      final content = note['content']?.toString() ?? '';
      final title = _firstNonEmptyLine(content).toLowerCase();
      final normalizedContent = content.toLowerCase();

      if (id == normalizedQuery ||
          title == normalizedQuery ||
          title.contains(normalizedQuery) ||
          normalizedContent.contains(normalizedQuery)) {
        matches.add(note);
      }
    }

    matches.sort((a, b) {
      final aContent = a['content']?.toString() ?? '';
      final bContent = b['content']?.toString() ?? '';
      final aTitle = _firstNonEmptyLine(aContent).toLowerCase();
      final bTitle = _firstNonEmptyLine(bContent).toLowerCase();

      int rank(String title) {
        if (title == normalizedQuery) return 0;
        if (title.contains(normalizedQuery)) return 1;
        return 2;
      }

      return rank(aTitle).compareTo(rank(bTitle));
    });

    return matches;
  }

  // READ ONLY: locate a heading and its following paragraph
  Map<String, dynamic>? findHeading(Map<String, dynamic> note, String heading) {
    final content = note['content']?.toString() ?? '';
    if (heading.trim().isEmpty || content.trim().isEmpty) {
      return null;
    }

    final lines = content.split(RegExp(r'\r?\n'));
    final normalizedHeading = heading.trim().toLowerCase();
    final headingMatches = <int>[];

    for (var i = 0; i < lines.length; i++) {
      final normalizedLine = lines[i]
          .trim()
          .replaceFirst(RegExp(r'^#{1,6}\s*'), '')
          .replaceFirst(RegExp(r':\s*$'), '')
          .toLowerCase();

      if (normalizedLine == normalizedHeading ||
          normalizedLine.contains(normalizedHeading)) {
        headingMatches.add(i);
      }
    }

    if (headingMatches.length != 1) {
      return null;
    }

    final headingIndex = headingMatches.first;
    final paragraphLines = <String>[];

    for (var i = headingIndex + 1; i < lines.length; i++) {
      final line = lines[i].trim();
      if (line.isEmpty) {
        if (paragraphLines.isNotEmpty) break;
        continue;
      }

      if (_looksLikeHeading(lines[i])) break;
      paragraphLines.add(line);
    }

    return {
      'heading': lines[headingIndex].trim(),
      'paragraph': paragraphLines.join('\n').trim(),
      'headingIndex': headingIndex,
    };
  }

  // READ ONLY: find a paragraph containing the requested text
  String? findParagraph(Map<String, dynamic> note, String query) {
    final content = note['content']?.toString() ?? '';
    final normalizedQuery = query.trim().toLowerCase();
    if (normalizedQuery.isEmpty || content.trim().isEmpty) {
      return null;
    }

    final paragraphs = content
        .split(RegExp(r'\r?\n\s*\r?\n'))
        .map((paragraph) => paragraph.trim())
        .where((paragraph) => paragraph.isNotEmpty)
        .toList();

    final matches = paragraphs
        .where((paragraph) => paragraph.toLowerCase().contains(normalizedQuery))
        .toList();

    return matches.length == 1 ? matches.first : null;
  }

  // PREVIEW ONLY: prepare an insertion without changing the target note
  Future<Map<String, dynamic>> previewCopyBelowHeading({
    required String sourceReference,
    required String targetReference,
    required String heading,
  }) async {
    final sourceMatches = await searchNotes(sourceReference.trim());
    final targetMatches = await searchNotes(targetReference.trim());

    if (sourceMatches.isEmpty) {
      return {'status': 'missing', 'message': 'Source note was not found.'};
    }
    if (sourceMatches.length != 1) {
      return {
        'status': 'ambiguous',
        'message': 'Source note matches more than one note.',
        'matches': sourceMatches,
      };
    }
    if (targetMatches.isEmpty) {
      return {'status': 'missing', 'message': 'Target note was not found.'};
    }
    if (targetMatches.length != 1) {
      return {
        'status': 'ambiguous',
        'message': 'Target note matches more than one note.',
        'matches': targetMatches,
      };
    }

    final source = sourceMatches.first;
    final target = targetMatches.first;
    final headingResult = findHeading(target, heading);

    if (headingResult == null) {
      return {
        'status': 'missing',
        'message': 'The requested heading was not found or is ambiguous.',
      };
    }

    final sourceContent = source['content']?.toString() ?? '';
    final targetContent = target['content']?.toString() ?? '';
    final updatedContent = _insertBelowHeading(
      targetContent,
      headingResult['heading'].toString(),
      sourceContent,
    );

    return {
      'status': 'ready',
      'sourceNote': source,
      'targetNote': target,
      'originalContent': targetContent,
      'updatedContent': updatedContent,
      'insertedContent': sourceContent,
      'heading': headingResult['heading'],
    };
  }

  // APPLY ONLY WHEN CALLED BY THE APPROVAL-CONTROLLED AGENT
  Future<bool> applyContentChange({
    required String id,
    required String expectedOriginalContent,
    required String updatedContent,
  }) async {
    final note = await getNoteById(id);
    if (note == null) {
      return false;
    }

    final currentContent = note['content']?.toString() ?? '';
    if (currentContent != expectedOriginalContent) {
      return false;
    }

    await updateNote(id: id, updates: {'content': updatedContent});

    final saved = await getNoteById(id);
    return saved != null && saved['content']?.toString() == updatedContent;
  }

  Map<String, dynamic> previewSaveAsNewNote({required String content}) {
    final normalizedContent = content.trim();
    if (normalizedContent.isEmpty) {
      return {'status': 'missing', 'message': 'There is no content to save.'};
    }

    return {
      'status': 'ready',
      'updatedContent': normalizedContent,
      'insertedContent': normalizedContent,
    };
  }

  Future<Map<String, dynamic>?> saveVerifiedNote({
    required String content,
  }) async {
    final normalizedContent = content.trim();
    if (normalizedContent.isEmpty) {
      return null;
    }

    final id = await addNote(content: normalizedContent, type: 'agent');
    final saved = await getNoteById(id);

    if (saved == null || saved['content']?.toString() != normalizedContent) {
      return null;
    }

    return saved;
  }

  String _firstNonEmptyLine(String content) {
    for (final line in content.split(RegExp(r'\r?\n'))) {
      final trimmed = line.trim();
      if (trimmed.isNotEmpty) return trimmed;
    }
    return '';
  }

  bool _looksLikeHeading(String line) {
    final trimmed = line.trim();
    return trimmed.startsWith('#') ||
        RegExp(r'^[A-Za-z][A-Za-z0-9 /_-]{0,40}:$').hasMatch(trimmed);
  }

  String _insertBelowHeading(
    String targetContent,
    String heading,
    String insertedContent,
  ) {
    final lines = targetContent.split(RegExp(r'\r?\n'));
    final normalizedHeading = heading.trim().toLowerCase();
    var headingIndex = -1;

    for (var i = 0; i < lines.length; i++) {
      final normalizedLine = lines[i]
          .trim()
          .replaceFirst(RegExp(r'^#{1,6}\s*'), '')
          .replaceFirst(RegExp(r':\s*$'), '')
          .toLowerCase();
      if (normalizedLine == normalizedHeading) {
        headingIndex = i;
        break;
      }
    }

    if (headingIndex == -1) {
      return targetContent;
    }

    lines.insert(headingIndex + 1, '');
    lines.insert(headingIndex + 2, insertedContent.trim());
    return lines.join('\n');
  }

  // UPDATE A NOTE
  Future<void> updateNote({
    required String id,
    required Map<String, dynamic> updates,
  }) async {
    final notes = await getAllNotes();

    final index = notes.indexWhere((note) => note['id']?.toString() == id);

    if (index == -1) {
      throw StateError('Note not found.');
    }

    notes[index] = {...notes[index], ...updates, 'id': notes[index]['id']};

    await _writeNotes(notes);
  }

  // DELETE A NOTE
  Future<void> deleteNote(String id) async {
    final notes = await getAllNotes();

    notes.removeWhere((note) => note['id']?.toString() == id);

    await _writeNotes(notes);
  }

  // WRITE NOTES TO JSON
  Future<void> _writeNotes(List<Map<String, dynamic>> notes) async {
    final file = await _getNotesFile();

    await file.writeAsString(jsonEncode(notes), flush: true);
  }
}
