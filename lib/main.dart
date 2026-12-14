import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import 'screens/voice_notes_screen.dart';
import 'screens/ocr_screen.dart';
import 'screens/notes_screen.dart';
import 'screens/assistant_panel_screen.dart';
import 'services/floating_assistant_bridge.dart';

void main() {
  runApp(const IntentOSApp());
}

class IntentOSApp extends StatelessWidget {
  const IntentOSApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'IntentOS',
      theme: ThemeData(
        brightness: Brightness.dark,
        scaffoldBackgroundColor: const Color(0xFF050505),
        useMaterial3: true,
      ),
      home: const DashboardPage(),
    );
  }
}

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key});

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage>
    with WidgetsBindingObserver {
  static const blue = Color(0xFF00D9FF);
  static const yellow = Color(0xFFFFD600);
  static const cardColor = Color(0xFF10151D);
  final FloatingAssistantBridge _floatingAssistant = FloatingAssistantBridge();
  FloatingAssistantStatus? _floatingStatus;
  bool _isUpdatingFloatingAssistant = false;
  bool get _isAndroid => defaultTargetPlatform == TargetPlatform.android;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    if (_isAndroid) _initializeFloatingAssistant();
  }

  Future<void> _initializeFloatingAssistant() async {
    try {
      await _floatingAssistant.initialize(onBubbleTap: _openAssistant);
      await _refreshFloatingStatus();
    } catch (error) {
      if (mounted) _showMessage('Floating assistant is unavailable: $error');
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _isAndroid) {
      _refreshFloatingStatus(reconcile: true);
    }
  }

  Future<void> _refreshFloatingStatus({bool reconcile = false}) async {
    try {
      final status = await _floatingAssistant.getStatus();
      if (!mounted) return;
      setState(() => _floatingStatus = status);
      if (reconcile &&
          status.enabled &&
          status.visible &&
          status.permissionGranted &&
          !status.running) {
        await _floatingAssistant.restoreBubble();
        final refreshed = await _floatingAssistant.getStatus();
        if (mounted) setState(() => _floatingStatus = refreshed);
      }
    } catch (error) {
      if (mounted) {
        _showMessage('Could not read floating assistant status: $error');
      }
    }
  }

  Future<void> _enableFloatingAssistant() async {
    await _runFloatingAction(() async {
      var permission = await _floatingAssistant.checkOverlayPermission();
      if (!permission) {
        permission = await _floatingAssistant.requestOverlayPermission();
      }
      if (!permission) {
        _showMessage('Overlay permission is required to enable the bubble.');
        return;
      }
      final enabled = await _floatingAssistant.enableBubble();
      if (!enabled) {
        _showMessage('Android did not start the floating assistant.');
      }
      await _refreshFloatingStatus();
    });
  }

  Future<void> _restoreFloatingAssistant() async {
    await _runFloatingAction(() async {
      var permission = await _floatingAssistant.checkOverlayPermission();
      if (!permission) {
        permission = await _floatingAssistant.requestOverlayPermission();
      }
      if (!permission) {
        _showMessage(
          'Overlay permission is still disabled in Android settings.',
        );
        return;
      }
      await _floatingAssistant.restoreBubble();
      await _refreshFloatingStatus();
    });
  }

  Future<void> _runFloatingAction(Future<void> Function() action) async {
    if (_isUpdatingFloatingAssistant) return;
    setState(() => _isUpdatingFloatingAssistant = true);
    try {
      await action();
    } catch (error) {
      if (mounted) _showMessage('Floating assistant action failed: $error');
    } finally {
      if (mounted) setState(() => _isUpdatingFloatingAssistant = false);
    }
  }

  Future<void> _hideFloatingAssistant() async {
    await _runFloatingAction(() async {
      await _floatingAssistant.hideBubble();
      await _refreshFloatingStatus();
    });
  }

  Future<void> _disableFloatingAssistant() async {
    await _runFloatingAction(() async {
      await _floatingAssistant.disableBubble();
      await _refreshFloatingStatus();
    });
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message)));
  }

  void _openAssistant() {
    if (!mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute<void>(builder: (_) => const AssistantPanelScreen()),
    );
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void openScreen(BuildContext context, Widget screen) {
    Navigator.push(context, MaterialPageRoute(builder: (context) => screen));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: const Color(0xFF050505),
        title: const Text(
          'IntentOS',
          style: TextStyle(
            color: blue,
            fontWeight: FontWeight.bold,
            letterSpacing: 2,
          ),
        ),
        actions: const [
          Padding(
            padding: EdgeInsets.only(right: 18),
            child: Icon(Icons.circle, color: yellow, size: 12),
          ),
        ],
      ),

      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'YOUR PERSONAL SPACE',
              style: TextStyle(
                color: Colors.white54,
                letterSpacing: 2,
                fontSize: 12,
              ),
            ),

            const SizedBox(height: 10),

            const Text(
              'Think. Capture. Organize.',
              style: TextStyle(fontSize: 25, fontWeight: FontWeight.bold),
            ),

            const SizedBox(height: 30),

            if (_isAndroid) ...[
              _floatingAssistantCard(),
              const SizedBox(height: 16),
            ],

            featureCard(
              context,
              Icons.auto_awesome,
              'IntentOS Assistant',
              'Interpret commands with explicit approval',
              blue,
              const AssistantPanelScreen(),
            ),

            const SizedBox(height: 16),

            featureCard(
              context,
              Icons.mic,
              'Voice Notes',
              'Convert speech into editable notes',
              blue,
              const VoiceNotesScreen(),
            ),

            const SizedBox(height: 16),

            featureCard(
              context,
              Icons.document_scanner,
              'Image to Text',
              'Extract text from images using OCR',
              yellow,
              const OcrScreen(),
            ),

            const SizedBox(height: 16),

            featureCard(
              context,
              Icons.folder_open,
              'My Notes',
              'Access your saved notes',
              blue,
              const NotesScreen(),
            ),

            const SizedBox(height: 30),

            const Center(
              child: Text(
                'INTENTOS • LOCAL FIRST',
                style: TextStyle(
                  color: Colors.white38,
                  fontSize: 11,
                  letterSpacing: 2,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _floatingAssistantCard() {
    final status = _floatingStatus;
    final enabled = status?.enabled ?? false;
    final visible = status?.visible == true && status?.running == true;
    final permissionMissing = enabled && status?.permissionGranted == false;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: blue.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.bubble_chart, color: blue),
              SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Floating assistant',
                  style: TextStyle(fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            permissionMissing
                ? 'Overlay permission was revoked. Re-enable it in Android settings.'
                : enabled
                ? visible
                      ? 'Enabled and visible over supported apps.'
                      : 'Enabled but hidden.'
                : 'Enable an optional bubble over other apps.',
            style: const TextStyle(color: Colors.white54, fontSize: 12),
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (!enabled)
                FilledButton(
                  onPressed: _isUpdatingFloatingAssistant
                      ? null
                      : _enableFloatingAssistant,
                  child: const Text('Enable'),
                )
              else ...[
                if (visible)
                  OutlinedButton(
                    onPressed: _isUpdatingFloatingAssistant
                        ? null
                        : _hideFloatingAssistant,
                    child: const Text('Hide'),
                  )
                else
                  FilledButton(
                    onPressed: _isUpdatingFloatingAssistant
                        ? null
                        : _restoreFloatingAssistant,
                    child: Text(
                      permissionMissing ? 'Grant permission' : 'Restore',
                    ),
                  ),
                TextButton(
                  onPressed: _isUpdatingFloatingAssistant
                      ? null
                      : _disableFloatingAssistant,
                  child: const Text('Disable'),
                ),
              ],
            ],
          ),
        ],
      ),
    );
  }

  Widget featureCard(
    BuildContext context,
    IconData icon,
    String title,
    String subtitle,
    Color color,
    Widget destination,
  ) {
    return InkWell(
      borderRadius: BorderRadius.circular(16),
      onTap: () => openScreen(context, destination),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: cardColor,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: color.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: [
            Icon(icon, color: color, size: 35),
            const SizedBox(width: 18),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 17,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 5),
                  Text(
                    subtitle,
                    style: const TextStyle(color: Colors.white54, fontSize: 12),
                  ),
                ],
              ),
            ),
            Icon(Icons.arrow_forward_ios, color: color, size: 16),
          ],
        ),
      ),
    );
  }
}
