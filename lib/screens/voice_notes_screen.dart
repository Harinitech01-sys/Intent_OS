
import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:intentos/data/notes_repository.dart';

class VoiceNotesScreen extends StatefulWidget {
  const VoiceNotesScreen({super.key});

  @override
  State<VoiceNotesScreen> createState() => _VoiceNotesScreenState();
}

class _VoiceNotesScreenState extends State<VoiceNotesScreen> {
  final SpeechToText speech = SpeechToText();
  final TextEditingController controller = TextEditingController();

  final NotesRepository notesRepository = NotesRepository();

  bool isListening = false;
  bool speechAvailable = false;
  bool isSaving = false;

  // SAVE NOTE USING NOTES REPOSITORY
  Future<void> saveNote() async {
    final noteText = controller.text.trim();

    if (noteText.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter some text first.'),
        ),
      );
      return;
    }

    if (isListening) {
      await stopListening();
    }

    if (!mounted) return;

    setState(() => isSaving = true);

    try {
      await notesRepository.addNote(
        content: noteText,
        type: 'voice',
      );

      if (!mounted) return;

      controller.clear();

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: const Text('Note saved successfully!'),
          backgroundColor: Colors.green.shade700,
        ),
      );
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not save note: $error'),
          backgroundColor: Colors.red,
        ),
      );
    } finally {
      if (mounted) {
        setState(() => isSaving = false);
      }
    }
  }

  // FORMAT DATE AND TIME
  String formatDate(DateTime date) {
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

  // START SPEECH RECOGNITION
  Future<void> startListening() async {
    speechAvailable = await speech.initialize(
      onStatus: (status) {
        if (status == 'done' || status == 'notListening') {
          if (mounted) {
            setState(() => isListening = false);
          }
        }
      },
      onError: (error) {
        if (mounted) {
          setState(() => isListening = false);

          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(error.errorMsg)),
          );
        }
      },
    );

    if (!speechAvailable) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Speech recognition is unavailable.'),
        ),
      );
      return;
    }

    if (!mounted) return;

    setState(() => isListening = true);

    await speech.listen(
      onResult: (result) {
        if (!mounted) return;

        setState(() {
          controller.text = result.recognizedWords;
          controller.selection = TextSelection.collapsed(
            offset: controller.text.length,
          );
        });
      },
    );
  }

  // STOP SPEECH RECOGNITION
  Future<void> stopListening() async {
    await speech.stop();

    if (mounted) {
      setState(() => isListening = false);
    }
  }

  @override
  void dispose() {
    speech.stop();
    controller.dispose();
    super.dispose();
  }

  // UI
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF050505),

      appBar: AppBar(
        title: const Text('Voice Notes'),
        backgroundColor: const Color(0xFF050505),
      ),

      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),

        child: Column(
          children: [
            const SizedBox(height: 30),

            Icon(
              isListening ? Icons.graphic_eq : Icons.mic,
              size: 90,
              color: const Color(0xFF00D9FF),
            ),

            const SizedBox(height: 20),

            Text(
              isListening ? 'Listening...' : 'Speak your thoughts',
              style: const TextStyle(
                fontSize: 22,
                color: Colors.white,
              ),
            ),

            const SizedBox(height: 25),

            SizedBox(
              width: double.infinity,

              child: ElevatedButton.icon(
                onPressed: isListening
                    ? stopListening
                    : startListening,

                icon: Icon(
                  isListening ? Icons.stop : Icons.mic,
                ),

                label: Text(
                  isListening ? 'Stop Recording' : 'Start Recording',
                ),

                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00D9FF),
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.all(16),
                ),
              ),
            ),

            const SizedBox(height: 30),

            TextField(
              controller: controller,
              maxLines: 7,

              style: const TextStyle(
                color: Colors.white,
              ),

              decoration: InputDecoration(
                hintText: 'Speak or type your note here...',

                hintStyle: const TextStyle(
                  color: Colors.white54,
                ),

                filled: true,
                fillColor: const Color(0xFF10151D),

                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
            ),

            const SizedBox(height: 20),

            SizedBox(
              width: double.infinity,

              child: ElevatedButton.icon(
                onPressed: isSaving ? null : saveNote,

                icon: isSaving
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.black,
                        ),
                      )
                    : const Icon(Icons.save),

                label: Text(
                  isSaving ? 'Saving...' : 'Save Note',
                ),

                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFFFFD600),
                  foregroundColor: Colors.black,
                  padding: const EdgeInsets.all(17),
                ),
              ),
            ),

            const SizedBox(height: 15),

            Text(
              'Saved on: ${formatDate(DateTime.now())}',

              style: const TextStyle(
                color: Colors.white54,
                fontSize: 12,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
