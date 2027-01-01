package io.github.alexcore123r.vetdosis

import android.app.*
import android.content.*
import android.content.res.Configuration
import android.graphics.*
import android.graphics.drawable.GradientDrawable
import android.os.*
import android.provider.Settings
import android.view.*
import android.widget.ImageButton

/** A shortcut only. All conversation UI stays inside the authenticated activity. */
class AssistantOverlayService : Service() {
    companion object {
        private var instance: AssistantOverlayService? = null
        private var appVisible = true
        fun foreground(visible: Boolean) {
            appVisible = visible
            instance?.refresh()
        }
    }
    private val windows by lazy { getSystemService(WindowManager::class.java) }
    private var button: ImageButton? = null
    private var left = false
    private var fraction = .75
    private val screen = object : BroadcastReceiver() {
        override fun onReceive(context: Context, intent: Intent) {
            if (intent.action == Intent.ACTION_SCREEN_OFF) hide() else refresh()
        }
    }

    override fun onCreate() {
        super.onCreate()
        instance = this
        val filter = IntentFilter(Intent.ACTION_SCREEN_OFF).apply { addAction(Intent.ACTION_USER_PRESENT) }
        if (Build.VERSION.SDK_INT >= 33) registerReceiver(screen, filter, RECEIVER_NOT_EXPORTED)
        else registerReceiver(screen, filter)
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent == null || !Settings.canDrawOverlays(this)) {
            stopSelf()
            return START_NOT_STICKY
        }
        try {
            startForeground(8108, assistantNotification(true))
            left = intent.getBooleanExtra("left", false)
            fraction = intent.getDoubleExtra("y", .75).coerceIn(0.0,1.0)
            refresh()
        } catch (_: RuntimeException) { stopSelf() }
        return START_NOT_STICKY
    }

    override fun onBind(intent: Intent?) = null

    private fun hide() {
        button?.let { runCatching { windows.removeViewImmediate(it) } }
        button = null
    }

    @Suppress("DEPRECATION")
    private fun refresh() {
        hide()
        val granted = Settings.canDrawOverlays(this)
        if (!granted) { stopSelf(); return }
        if (!AssistantPolicy.showOverlay(appVisible,
                getSystemService(PowerManager::class.java).isInteractive,
                getSystemService(KeyguardManager::class.java).isKeyguardLocked, granted)) return
        val metrics = resources.displayMetrics
        val size = (52 * metrics.density).toInt()
        val xMax = (metrics.widthPixels - size).coerceAtLeast(1)
        val yMax = (metrics.heightPixels - size * 3).coerceAtLeast(1)
        val params = WindowManager.LayoutParams(size, size,
            if (Build.VERSION.SDK_INT >= 26) WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
            else WindowManager.LayoutParams.TYPE_PHONE,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_SECURE,
            PixelFormat.TRANSLUCENT).apply {
            gravity = Gravity.TOP or Gravity.LEFT
            x = if (left) 0 else xMax
            y = (fraction * yMax).toInt()
        }
        val shortcut = ImageButton(this).apply {
            contentDescription = "Abrir asistente de VetDosis"
            background = GradientDrawable(
                GradientDrawable.Orientation.TL_BR,
                intArrayOf(Color.rgb(96, 229, 226), Color.rgb(113, 175, 226), Color.rgb(175, 132, 240))
            ).apply {
                shape = GradientDrawable.OVAL
                setStroke(metrics.density.toInt().coerceAtLeast(1), Color.argb(180, 255, 255, 255))
            }
            setImageResource(R.drawable.ic_assistant_sparkles)
            setOnClickListener {
                if (!getSystemService(KeyguardManager::class.java).isKeyguardLocked)
                    runCatching { startActivity(assistantIntent()) }
            }
        }
        var dx = 0f
        var dy = 0f
        var dragged = false
        val slop = ViewConfiguration.get(this).scaledTouchSlop
        shortcut.setOnTouchListener { view, event ->
            when(event.actionMasked) {
                MotionEvent.ACTION_DOWN -> { dx = event.rawX - params.x; dy = event.rawY - params.y; dragged = false }
                MotionEvent.ACTION_MOVE -> {
                    val x = (event.rawX - dx).toInt()
                    val y = (event.rawY - dy).toInt()
                    if (dragged || kotlin.math.abs(x-params.x)>slop || kotlin.math.abs(y-params.y)>slop) {
                        dragged = true
                        params.x = x.coerceIn(0,xMax)
                        params.y = y.coerceIn(0,yMax)
                        left = params.x < xMax/2
                        fraction = params.y.toDouble()/yMax
                        runCatching { windows.updateViewLayout(view, params) }
                    }
                }
                MotionEvent.ACTION_UP -> if (!dragged) view.performClick()
            }
            true
        }
        try { windows.addView(shortcut,params); button=shortcut }
        catch (_: RuntimeException) { stopSelf() }
    }

    override fun onConfigurationChanged(newConfig: Configuration) {
        super.onConfigurationChanged(newConfig)
        refresh()
    }

    override fun onDestroy() {
        hide()
        unregisterReceiver(screen)
        instance = null
        super.onDestroy()
    }
}
