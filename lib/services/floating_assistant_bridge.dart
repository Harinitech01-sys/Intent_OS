import 'package:flutter/services.dart';

class FloatingAssistantStatus {
  const FloatingAssistantStatus({
    required this.supported,
    required this.permissionGranted,
    required this.enabled,
    required this.visible,
    required this.running,
  });

  final bool supported;
  final bool permissionGranted;
  final bool enabled;
  final bool visible;
  final bool running;

  factory FloatingAssistantStatus.fromMap(Map<Object?, Object?>? values) {
    return FloatingAssistantStatus(
      supported: values?['supported'] == true,
      permissionGranted: values?['permissionGranted'] == true,
      enabled: values?['enabled'] == true,
      visible: values?['visible'] == true,
      running: values?['running'] == true,
    );
  }
}

class FloatingAssistantBridge {
  FloatingAssistantBridge({MethodChannel? channel})
    : _channel =
          channel ??
          const MethodChannel('com.harini.intentos/floating_assistant');

  final MethodChannel _channel;

  Future<void> initialize({required VoidCallback onBubbleTap}) async {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'bubbleTapped' && await consumePendingBubbleTap()) {
        onBubbleTap();
      }
    });
    final wasTapped = await _channel.invokeMethod<bool>(
      'consumePendingBubbleTap',
    );
    if (wasTapped == true) onBubbleTap();
  }

  Future<bool> checkOverlayPermission() async {
    return await _channel.invokeMethod<bool>('checkOverlayPermission') ?? false;
  }

  Future<bool> requestOverlayPermission() async {
    return await _channel.invokeMethod<bool>('requestOverlayPermission') ??
        false;
  }

  Future<bool> enableBubble() async {
    return await _channel.invokeMethod<bool>('enableBubble') ?? false;
  }

  Future<bool> restoreBubble() async {
    return await _channel.invokeMethod<bool>('restoreBubble') ?? false;
  }

  Future<bool> hideBubble() async {
    return await _channel.invokeMethod<bool>('hideBubble') ?? false;
  }

  Future<bool> disableBubble() async {
    return await _channel.invokeMethod<bool>('disableBubble') ?? false;
  }

  Future<FloatingAssistantStatus> getStatus() async {
    final values = await _channel.invokeMapMethod<Object?, Object?>(
      'getBubbleStatus',
    );
    return FloatingAssistantStatus.fromMap(values);
  }

  Future<bool> consumePendingBubbleTap() async {
    return await _channel.invokeMethod<bool>('consumePendingBubbleTap') ??
        false;
  }
}
