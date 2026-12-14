
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:path_provider/path_provider.dart';

class OcrScreen extends StatefulWidget {
  const OcrScreen({super.key});

  @override
  State<OcrScreen> createState() => _OcrScreenState();
}

class _OcrScreenState extends State<OcrScreen> {
  final ImagePicker picker = ImagePicker();
  final TextEditingController controller = TextEditingController();

  final TextRecognizer recognizer =
      TextRecognizer(script: TextRecognitionScript.latin);

  File? selectedImage;

  bool isProcessing = false;
  bool isSaving = false;

  final Color neonBlue = const Color(0xFF00D9FF);
  final Color neonYellow = const Color(0xFFFFD600);

  // Select or capture an image
  Future<void> pickImage(ImageSource source) async {
    try {
      final XFile? image = await picker.pickImage(
        source: source,
        imageQuality: 90,
      );

      if (image == null) return;

      setState(() {
        selectedImage = File(image.path);
        controller.clear();
        isProcessing = true;
      });

      await extractText(image.path);
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Image selection failed: $error')),
      );
    } finally {
      if (mounted) {
        setState(() => isProcessing = false);
      }
    }
  }

  // Extract text using Google ML Kit
  Future<void> extractText(String imagePath) async {
    try {
      final inputImage = InputImage.fromFilePath(imagePath);

      final RecognizedText result =
          await recognizer.processImage(inputImage);

      if (!mounted) return;

      setState(() {
        controller.text = result.text;
      });

      if (result.text.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No readable text found in this image.'),
          ),
        );
      }
    } catch (error) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('OCR failed: $error')),
      );
    }
  }

  // Save original image and corrected text together
  Future<void> saveImageNote() async {
    if (selectedImage == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select an image first.')),
      );
      return;
    }

    if (controller.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter or extract some text.')),
      );
      return;
    }

    setState(() => isSaving = true);

    String? savedImagePath;

    try {
      final appDirectory = await getApplicationDocumentsDirectory();

      // Create a permanent image storage folder
      final imageDirectory = Directory(
        '${appDirectory.path}/intent_os_images',
      );

      if (!await imageDirectory.exists()) {
        await imageDirectory.create(recursive: true);
      }

      final now = DateTime.now();
      final id = now.microsecondsSinceEpoch.toString();

      // Copy selected image into app storage
      final imageFile = await selectedImage!.copy(
        '${imageDirectory.path}/image_$id.jpg',
      );

      savedImagePath = imageFile.path;

      // Find existing notes file
      final notesFile = File(
        '${appDirectory.path}/intentos_notes.json',
      );

      List<dynamic> notes = [];

      if (await notesFile.exists()) {
        final data = await notesFile.readAsString();

        if (data.trim().isNotEmpty) {
          notes = jsonDecode(data) as List<dynamic>;
        }
      }

      // Create new image note
      final newNote = {
        'id': id,
        'type': 'image',
        'content': controller.text.trim(),
        'imagePath': savedImagePath,
        'createdAt': now.toIso8601String(),
      };

      notes.add(newNote);

      await notesFile.writeAsString(
        jsonEncode(notes),
        flush: true,
      );

      if (!mounted) return;

      setState(() {
        controller.clear();
        selectedImage = null;
      });

      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Image and extracted text saved successfully!'),
          backgroundColor: Colors.green,
        ),
      );
    } catch (error) {
      // Remove copied image if saving the note failed
      if (savedImagePath != null) {
        try {
          await File(savedImagePath).delete();
        } catch (_) {}
      }

      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Could not save note: $error')),
      );
    } finally {
      if (mounted) {
        setState(() => isSaving = false);
      }
    }
  }

  @override
  void dispose() {
    controller.dispose();
    recognizer.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF050505),

      appBar: AppBar(
        title: const Text(
          'Image to Notes',
          style: TextStyle(color: Colors.white),
        ),
        backgroundColor: const Color(0xFF050505),
      ),

      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),

        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [

            const Text(
              'Choose Your Image',
              style: TextStyle(
                color: Colors.white,
                fontSize: 22,
                fontWeight: FontWeight.bold,
              ),
            ),

            const SizedBox(height: 20),

            // Camera and Gallery buttons
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: isProcessing || isSaving
                        ? null
                        : () => pickImage(ImageSource.camera),
                    icon: const Icon(Icons.camera_alt),
                    label: const Text('Camera'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: neonBlue,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.all(16),
                    ),
                  ),
                ),

                const SizedBox(width: 12),

                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: isProcessing || isSaving
                        ? null
                        : () => pickImage(ImageSource.gallery),
                    icon: const Icon(Icons.photo_library),
                    label: const Text('Gallery'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: neonYellow,
                      foregroundColor: Colors.black,
                      padding: const EdgeInsets.all(16),
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 25),

            // Image preview
            if (selectedImage != null) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: Image.file(
                  selectedImage!,
                  height: 220,
                  fit: BoxFit.contain,
                ),
              ),

              const SizedBox(height: 25),
            ],

            // OCR status
            if (isProcessing)
              Center(
                child: Column(
                  children: [
                    CircularProgressIndicator(color: neonBlue),
                    const SizedBox(height: 12),
                    const Text(
                      'Extracting text...',
                      style: TextStyle(color: Colors.white),
                    ),
                  ],
                ),
              ),

            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Extracted Text',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),

            const SizedBox(height: 12),

            // Editable extracted text
            TextField(
              controller: controller,
              maxLines: 12,
              style: const TextStyle(color: Colors.white),
              decoration: InputDecoration(
                hintText: 'Your extracted text will appear here...',
                hintStyle: const TextStyle(color: Colors.white54),
                filled: true,
                fillColor: const Color(0xFF10151D),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(15),
                ),
              ),
            ),

            const SizedBox(height: 22),

            // Save button
            ElevatedButton.icon(
              onPressed: isSaving || isProcessing
                  ? null
                  : saveImageNote,
              icon: isSaving
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.black,
                      ),
                    )
                  : const Icon(Icons.save),
              label: Text(
                isSaving ? 'Saving...' : 'Save Image + Text',
              ),
              style: ElevatedButton.styleFrom(
                backgroundColor: neonYellow,
                foregroundColor: Colors.black,
                padding: const EdgeInsets.all(17),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
