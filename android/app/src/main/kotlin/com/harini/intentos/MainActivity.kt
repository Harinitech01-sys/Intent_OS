package com.harini.intentos

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val channelName = "com.harini.intentos/floating_assistant"
    private var pendingPermissionResult: MethodChannel.Result? = null
    private var pendingBubbleTap = false
    private var assistantChannel: MethodChannel? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        rememberBubbleTap(intent)

        assistantChannel =
            MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName).apply {
                setMethodCallHandler { call, result ->
                    when (call.method) {
                        "checkOverlayPermission" -> {
                            val granted = hasOverlayPermission()
                            if (!granted) FloatingAssistantService.removeIfPermissionRevoked(this@MainActivity)
                            result.success(granted)
                        }
                        "requestOverlayPermission" -> requestOverlayPermission(result)
                        "enableBubble" -> startBubble(FloatingAssistantService.ACTION_ENABLE, result)
                        "restoreBubble" -> startBubble(FloatingAssistantService.ACTION_RESTORE, result)
                        "hideBubble" -> startBubble(FloatingAssistantService.ACTION_HIDE, result)
                        "disableBubble" -> {
                            FloatingAssistantService.disable(this@MainActivity)
                            result.success(true)
                        }
                        "getBubbleStatus" -> result.success(FloatingAssistantService.status(this@MainActivity))
                        "consumePendingBubbleTap" -> {
                            result.success(pendingBubbleTap)
                            pendingBubbleTap = false
                        }
                        else -> result.notImplemented()
                    }
                }
            }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        rememberBubbleTap(intent)
    }

    override fun onResume() {
        super.onResume()
        pendingPermissionResult?.let { result ->
            pendingPermissionResult = null
            result.success(hasOverlayPermission())
        }
    }

    private fun rememberBubbleTap(intent: Intent?) {
        if (intent?.action == ACTION_OPEN_ASSISTANT) {
            pendingBubbleTap = true
            assistantChannel?.invokeMethod("bubbleTapped", null)
        }
    }

    private fun hasOverlayPermission(): Boolean {
        return Build.VERSION.SDK_INT < Build.VERSION_CODES.M || Settings.canDrawOverlays(this)
    }

    private fun requestOverlayPermission(result: MethodChannel.Result) {
        if (hasOverlayPermission()) {
            result.success(true)
            return
        }
        if (pendingPermissionResult != null) {
            result.error("permission_request_in_progress", "Overlay settings are already open.", null)
            return
        }

        pendingPermissionResult = result
        try {
            startActivity(
                Intent(
                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                    Uri.parse("package:$packageName"),
                ),
            )
        } catch (error: ActivityNotFoundException) {
            pendingPermissionResult = null
            result.error("settings_unavailable", error.message, null)
        }
    }

    private fun startBubble(action: String, result: MethodChannel.Result) {
        if (!hasOverlayPermission()) {
            result.success(false)
            return
        }
        try {
            FloatingAssistantService.start(this, action)
            result.success(true)
        } catch (error: IllegalStateException) {
            result.error("service_start_failed", error.message, null)
        }
    }

    companion object {
        const val ACTION_OPEN_ASSISTANT = "com.harini.intentos.OPEN_ASSISTANT"
    }
}
