
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';

class NotesScreen extends StatefulWidget {
  const NotesScreen({super.key});

  @override
  State<NotesScreen> createState() => _NotesScreenState();
}

class _NotesScreenState extends State<NotesScreen> {
  List<dynamic> notes = [];
  bool isLoading = true;

  final Color blue = const Color(0xFF00D9FF);
  final Color yellow = const Color(0xFFFFD600);

  Future<File> getNotesFile() async {
    final directory = await getApplicationDocumentsDirectory();
    return File('${directory.path}/intentos_notes.json');
  }

  Future<void> loadNotes() async {
    try {
      final file = await getNotesFile();

      if (await file.exists()) {
        final data = await file.readAsString();

        if (data.trim().isNotEmpty) {
          notes = jsonDecode(data) as List<dynamic>;
        }
      }
    } catch (error) {
      debugPrint('Error loading notes: $error');
    }

    if (mounted) {
      setState(() => isLoading = false);
    }
  }

  Future<void> writeNotes() async {
    final file = await getNotesFile();
    await file.writeAsString(
      jsonEncode(notes),
      flush: true,
    );
  }

  String formatDate(String dateString) {
    final date = DateTime.parse(dateString).toLocal();

    const months = [
      'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
      'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
    ];

    final day = date.day.toString().padLeft(2, '0');
    final month = months[date.month - 1];
    final year = date.year;

    final hour = date.hour % 12 == 0 ? 12 : date.hour % 12;
    final minute = date.minute.toString().padLeft(2, '0');
    final period = date.hour >= 12 ? 'PM' : 'AM';

    return '$day $month $year • $hour:$minute $period';
  }

  Future<void> editNote(int index) async {
    final controller = TextEditingController(
      text: notes[index]['content'] ?? '',
    );

    final updatedText = await showDialog<String>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF10151D),
          title: const Text(
            'Edit Note',
            style: TextStyle(color: Colors.white),
          ),
          content: TextField(
            controller: controller,
            maxLines: 7,
            style: const TextStyle(color: Colors.white),
            decoration: const InputDecoration(
              hintText: 'Edit your note...',
              hintStyle: TextStyle(color: Colors.white54),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(
                  dialogContext,
                  controller.text.trim(),
                );
              },
              child: const Text('Save Changes'),
            ),
          ],
        );
      },
    );

    controller.dispose();

    if (updatedText == null || updatedText.isEmpty) return;

    setState(() {
      notes[index]['content'] = updatedText;
    });

    try {
      await writeNotes();
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not update note: $error')),
      );
      await loadNotes();
      return;
    }

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Note updated!')),
    );
  }

  Future<void> deleteNote(int index) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          backgroundColor: const Color(0xFF10151D),
          title: const Text(
            'Delete Note?',
            style: TextStyle(color: Colors.white),
          ),
          content: const Text(
            'This note will be permanently deleted.',
            style: TextStyle(color: Colors.white70),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text(
                'Delete',
                style: TextStyle(color: Colors.red),
              ),
            ),
          ],
        );
      },
    );

    if (confirmed != true) return;

    final deletedNote = notes.removeAt(index);

    setState(() {});

    try {
      await writeNotes();
    } catch (error) {
      notes.insert(index, deletedNote);
      if (mounted) {
        setState(() {});
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not delete note: $error')),
        );
      }
      return;
    }

    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Note deleted!')),
    );
  }

  @override
  void initState() {
    super.initState();
    loadNotes();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF050505),
      appBar: AppBar(
        title: const Text(
          'My Notes',
          style: TextStyle(color: Colors.white),
        ),
        backgroundColor: const Color(0xFF050505),
        actions: [
          IconButton(
            onPressed: loadNotes,
            icon: Icon(Icons.refresh, color: blue),
          ),
        ],
      ),
      body: isLoading
          ? Center(
              child: CircularProgressIndicator(color: blue),
            )
          : notes.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.note_alt_outlined,
                        size: 75,
                        color: blue,
                      ),
                      const SizedBox(height: 15),
                      const Text(
                        'No notes yet!',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 21,
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Your saved notes will appear here.',
                        style: TextStyle(color: Colors.white54),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  padding: const EdgeInsets.all(16),
                  itemCount: notes.length,
                  itemBuilder: (context, index) {
                    final note = notes[index];

                    return Card(
                      color: const Color(0xFF10151D),
                      margin: const EdgeInsets.only(bottom: 15),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(15),
                        side: BorderSide(
                          color: blue.withValues(alpha: 0.3),
                        ),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  Icons.description,
                                  color: yellow,
                                ),
                                const Spacer(),
                                IconButton(
                                  onPressed: () => editNote(index),
                                  icon: Icon(
                                    Icons.edit,
                                    color: blue,
                                  ),
                                ),
                                IconButton(
                                  onPressed: () => deleteNote(index),
                                  icon: const Icon(
                                    Icons.delete_outline,
                                    color: Colors.redAccent,
                                  ),
                                ),
                              ],
                            ),

                            const SizedBox(height: 8),

                            Text(
                              note['content'] ?? '',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                              ),
                            ),

                            const SizedBox(height: 15),

                            Row(
                              children: [
                                Icon(
                                  Icons.calendar_today,
                                  size: 14,
                                  color: blue,
                                ),
                                const SizedBox(width: 8),
                                Text(
                                  formatDate(note['createdAt']),
                                  style: const TextStyle(
                                    color: Colors.white54,
                                    fontSize: 12,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
    );
  }
}
