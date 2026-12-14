package com.harini.intentos

import android.animation.ValueAnimator
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.PixelFormat
import android.graphics.RadialGradient
import android.graphics.Shader
import android.os.Build
import android.os.IBinder
import android.provider.Settings
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.WindowManager
import kotlin.math.abs

class FloatingAssistantService : Service() {
    private lateinit var windowManager: WindowManager
    private var bubbleView: FloatingBubbleView? = null
    private var downRawX = 0f
    private var downRawY = 0f
    private var downX = 0
    private var downY = 0
    private var moved = false

    override fun onCreate() {
        super.onCreate()
        windowManager = getSystemService(WINDOW_SERVICE) as WindowManager
        running = true
        createNotificationChannel()
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        startForegroundCompat()
        when (intent?.action) {
            ACTION_ENABLE, ACTION_RESTORE -> {
                preferences().edit()
                    .putBoolean(KEY_ENABLED, true)
                    .putBoolean(KEY_VISIBLE, true)
                    .apply()
                reconcileBubble()
            }
            ACTION_HIDE -> {
                preferences().edit().putBoolean(KEY_VISIBLE, false).apply()
                removeBubble()
            }
            ACTION_DISABLE -> {
                preferences().edit()
                    .putBoolean(KEY_ENABLED, false)
                    .putBoolean(KEY_VISIBLE, false)
                    .apply()
                removeBubble()
                stopForeground(true)
                stopSelf()
            }
            else -> reconcileBubble()
        }
        return START_STICKY
    }

    override fun onDestroy() {
        removeBubble()
        running = false
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null

    private fun reconcileBubble() {
        val prefs = preferences()
        if (!prefs.getBoolean(KEY_ENABLED, false) || !prefs.getBoolean(KEY_VISIBLE, true)) {
            removeBubble()
            return
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M && !Settings.canDrawOverlays(this)) {
            removeBubble()
            stopForeground(true)
            stopSelf()
            return
        }
        if (bubbleView != null) return

        val size = dp(BUBBLE_SIZE_DP)
        val display = resources.displayMetrics
        val savedX = prefs.getInt(KEY_X, (display.widthPixels - size - dp(16)).coerceAtLeast(0))
        val savedY = prefs.getInt(KEY_Y, (display.heightPixels / 2).coerceAtLeast(0))
        val params = WindowManager.LayoutParams(
            size,
            size,
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            } else {
                @Suppress("DEPRECATION")
                WindowManager.LayoutParams.TYPE_PHONE
            },
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_NOT_TOUCH_MODAL,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.TOP or Gravity.START
            x = savedX.coerceIn(0, maxX())
            y = savedY.coerceIn(0, maxY())
        }
        val view = FloatingBubbleView(this)
        view.setOnTouchListener { _, event -> handleTouch(event, params) }

        try {
            windowManager.addView(view, params)
            bubbleView = view
            view.startPulse()
        } catch (_: SecurityException) {
            stopForeground(true)
            stopSelf()
        }
    }

    private fun handleTouch(event: MotionEvent, params: WindowManager.LayoutParams): Boolean {
        when (event.action) {
            MotionEvent.ACTION_DOWN -> {
                downRawX = event.rawX
                downRawY = event.rawY
                downX = params.x
                downY = params.y
                moved = false
                return true
            }
            MotionEvent.ACTION_MOVE -> {
                val deltaX = (event.rawX - downRawX).toInt()
                val deltaY = (event.rawY - downRawY).toInt()
                if (abs(deltaX) > touchSlop || abs(deltaY) > touchSlop) moved = true
                if (moved) {
                    params.x = (downX + deltaX).coerceIn(0, maxX())
                    params.y = (downY + deltaY).coerceIn(0, maxY())
                    try {
                        bubbleView?.let { windowManager.updateViewLayout(it, params) }
                    } catch (_: SecurityException) {
                        stopAfterPermissionRevocation()
                    } catch (_: IllegalArgumentException) {
                        stopAfterPermissionRevocation()
                    }
                }
                return true
            }
            MotionEvent.ACTION_UP -> {
                if (moved) {
                    preferences().edit().putInt(KEY_X, params.x).putInt(KEY_Y, params.y).apply()
                } else {
                    openAssistant()
                }
                return true
            }
            MotionEvent.ACTION_CANCEL -> return true
        }
        return false
    }

    private fun openAssistant() {
        val intent = Intent(this, MainActivity::class.java).apply {
            action = MainActivity.ACTION_OPEN_ASSISTANT
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        startActivity(intent)
    }

    private fun stopAfterPermissionRevocation() {
        removeBubble()
        stopForeground(true)
        stopSelf()
    }

    private fun removeBubble() {
        bubbleView?.let { view ->
            view.stopPulse()
            try {
                windowManager.removeView(view)
            } catch (_: IllegalArgumentException) {
                // The system can remove the overlay after permission is revoked.
            } catch (_: SecurityException) {
                // Permission may be revoked while the service is being torn down.
            }
        }
        bubbleView = null
    }

    private fun maxX(): Int = (resources.displayMetrics.widthPixels - dp(BUBBLE_SIZE_DP)).coerceAtLeast(0)

    private fun maxY(): Int = (resources.displayMetrics.heightPixels - dp(BUBBLE_SIZE_DP)).coerceAtLeast(0)

    private val touchSlop: Int
        get() = android.view.ViewConfiguration.get(this).scaledTouchSlop

    private fun dp(value: Int): Int = (value * resources.displayMetrics.density).toInt()

    private fun preferences() = getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)

    private fun startForegroundCompat() {
        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            Notification.Builder(this, CHANNEL_ID)
        } else {
            @Suppress("DEPRECATION")
            Notification.Builder(this)
        }
        val notification = builder
            .setContentTitle("IntentOS floating assistant")
            .setContentText("Your floating assistant is enabled")
            .setSmallIcon(android.R.drawable.ic_dialog_info)
            .setOngoing(true)
            .build()

        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
            startForeground(
                NOTIFICATION_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
            )
        } else {
            startForeground(NOTIFICATION_ID, notification)
        }
    }

    private fun createNotificationChannel() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val channel = NotificationChannel(
                CHANNEL_ID,
                "Floating assistant",
                NotificationManager.IMPORTANCE_LOW,
            )
            getSystemService(NotificationManager::class.java).createNotificationChannel(channel)
        }
    }

    companion object {
        const val ACTION_ENABLE = "com.harini.intentos.ENABLE_BUBBLE"
        const val ACTION_RESTORE = "com.harini.intentos.RESTORE_BUBBLE"
        const val ACTION_HIDE = "com.harini.intentos.HIDE_BUBBLE"
        const val ACTION_DISABLE = "com.harini.intentos.DISABLE_BUBBLE"

        private const val PREFERENCES = "intent_os_floating_assistant"
        private const val KEY_ENABLED = "enabled"
        private const val KEY_VISIBLE = "visible"
        private const val KEY_X = "x"
        private const val KEY_Y = "y"
        private const val CHANNEL_ID = "floating_assistant"
        private const val NOTIFICATION_ID = 4201
        private const val BUBBLE_SIZE_DP = 58

        @Volatile
        private var running = false

        fun start(context: Context, action: String) {
            val intent = Intent(context, FloatingAssistantService::class.java).setAction(action)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                context.startForegroundService(intent)
            } else {
                context.startService(intent)
            }
        }

        fun disable(context: Context) {
            val prefs = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            prefs.edit().putBoolean(KEY_ENABLED, false).putBoolean(KEY_VISIBLE, false).apply()
            context.stopService(Intent(context, FloatingAssistantService::class.java))
        }

        fun status(context: Context): Map<String, Any> {
            val prefs = context.getSharedPreferences(PREFERENCES, Context.MODE_PRIVATE)
            val permission = Build.VERSION.SDK_INT < Build.VERSION_CODES.M ||
                Settings.canDrawOverlays(context)
            if (!permission) removeIfPermissionRevoked(context)
            return mapOf(
                "supported" to true,
                "permissionGranted" to permission,
                "enabled" to prefs.getBoolean(KEY_ENABLED, false),
                "visible" to prefs.getBoolean(KEY_VISIBLE, false),
                "running" to running,
                "x" to prefs.getInt(KEY_X, 0),
                "y" to prefs.getInt(KEY_Y, 0),
            )
        }

        fun removeIfPermissionRevoked(context: Context) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M &&
                !Settings.canDrawOverlays(context)
            ) {
                context.stopService(Intent(context, FloatingAssistantService::class.java))
            }
        }
    }
}

private class FloatingBubbleView(context: Context) : View(context) {
    private val glowPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val fillPaint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val ringPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.rgb(122, 245, 255)
        style = Paint.Style.STROKE
        strokeWidth = 2.5f * resources.displayMetrics.density
    }
    private var pulseAnimator: ValueAnimator? = null
    private var pulseScale = 1f

    init {
        contentDescription = "Open IntentOS assistant"
        setLayerType(LAYER_TYPE_SOFTWARE, null)
    }

    fun startPulse() {
        if (pulseAnimator != null) return
        pulseAnimator = ValueAnimator.ofFloat(1f, 1.08f).apply {
            duration = 950
            repeatMode = ValueAnimator.REVERSE
            repeatCount = ValueAnimator.INFINITE
            addUpdateListener {
                pulseScale = it.animatedValue as Float
                invalidate()
            }
            start()
        }
    }

    fun stopPulse() {
        pulseAnimator?.cancel()
        pulseAnimator = null
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        val centerX = width / 2f
        val centerY = height / 2f
        val radius = width.coerceAtMost(height) * 0.39f * pulseScale
        val glowColor = Color.rgb(0, 217, 255)

        glowPaint.color = glowColor
        glowPaint.setShadowLayer(14f * resources.displayMetrics.density, 0f, 0f, glowColor)
        canvas.drawCircle(centerX, centerY, radius, glowPaint)

        fillPaint.shader = RadialGradient(
            centerX - radius * 0.2f,
            centerY - radius * 0.25f,
            radius * 1.5f,
            intArrayOf(Color.rgb(38, 240, 255), Color.rgb(0, 82, 170), Color.rgb(3, 17, 40)),
            floatArrayOf(0f, 0.55f, 1f),
            Shader.TileMode.CLAMP,
        )
        canvas.drawCircle(centerX, centerY, radius, fillPaint)
        fillPaint.shader = null
        canvas.drawCircle(centerX, centerY, radius, ringPaint)
        canvas.drawCircle(centerX, centerY, radius * 0.13f, fillPaint.apply { color = Color.WHITE })
    }
}
