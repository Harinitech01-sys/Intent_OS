import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:intentos/services/floating_assistant_bridge.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('test/floating_assistant');
  late FloatingAssistantBridge bridge;
  final calls = <String>[];
  var pendingTap = false;

  setUp(() {
    calls.clear();
    pendingTap = false;
    bridge = FloatingAssistantBridge(channel: channel);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call.method);
          switch (call.method) {
            case 'checkOverlayPermission':
            case 'requestOverlayPermission':
            case 'enableBubble':
            case 'restoreBubble':
            case 'hideBubble':
            case 'disableBubble':
              return true;
            case 'getBubbleStatus':
              return <String, Object>{
                'supported': true,
                'permissionGranted': true,
                'enabled': true,
                'visible': false,
                'running': true,
              };
            case 'consumePendingBubbleTap':
              final result = pendingTap;
              pendingTap = false;
              return result;
            default:
              return null;
          }
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    channel.setMethodCallHandler(null);
  });

  test(
    'exposes Android permission and bubble controls through the channel',
    () async {
      expect(await bridge.checkOverlayPermission(), isTrue);
      expect(await bridge.requestOverlayPermission(), isTrue);
      expect(await bridge.enableBubble(), isTrue);
      expect(await bridge.hideBubble(), isTrue);
      expect(await bridge.restoreBubble(), isTrue);
      expect(await bridge.disableBubble(), isTrue);
      expect(calls, [
        'checkOverlayPermission',
        'requestOverlayPermission',
        'enableBubble',
        'hideBubble',
        'restoreBubble',
        'disableBubble',
      ]);
    },
  );

  test('maps native service status and consumes a pending tap once', () async {
    final status = await bridge.getStatus();
    expect(status.supported, isTrue);
    expect(status.permissionGranted, isTrue);
    expect(status.enabled, isTrue);
    expect(status.visible, isFalse);
    expect(status.running, isTrue);

    pendingTap = true;
    var tapCount = 0;
    await bridge.initialize(onBubbleTap: () => tapCount++);
    expect(tapCount, 1);
    expect(await bridge.consumePendingBubbleTap(), isFalse);
  });
}
