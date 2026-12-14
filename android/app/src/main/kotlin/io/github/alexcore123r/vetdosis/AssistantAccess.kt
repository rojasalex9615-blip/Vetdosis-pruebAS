package io.github.alexcore123r.vetdosis

import android.Manifest
import android.app.*
import android.content.*
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

private const val CHANNEL = "assistant_shortcut"
private const val SHORTCUT = 8107
private const val OPEN = "vetdosis.OPEN_ASSISTANT"

internal fun Context.assistantIntent(): Intent =
    Intent(this, MainActivity::class.java).setAction(OPEN)
        .addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_NEW_TASK)

internal fun Context.assistantNotification(service: Boolean): Notification {
    val manager = getSystemService(NotificationManager::class.java)
    val builder = if (Build.VERSION.SDK_INT >= 26) {
        manager.createNotificationChannel(NotificationChannel(CHANNEL, "Acceso al asistente", NotificationManager.IMPORTANCE_LOW).apply {
            lockscreenVisibility = Notification.VISIBILITY_SECRET
            setShowBadge(false)
        })
        Notification.Builder(this, CHANNEL)
    } else {
        @Suppress("DEPRECATION")
        Notification.Builder(this)
    }
    return builder.setSmallIcon(R.drawable.ic_stat_vetdosis)
        .setContentTitle("VetDosis")
        .setContentText(if (service) "Burbuja activa · Abrir asistente" else "Abrir asistente")
        .setContentIntent(PendingIntent.getActivity(this, SHORTCUT, assistantIntent(),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
        .setVisibility(Notification.VISIBILITY_SECRET).setOnlyAlertOnce(true).setOngoing(true).build()
}

class AssistantAccess(private val activity: Activity) {
    private var pending = false
    private var channel: MethodChannel? = null
    private val service get() = Intent(activity, AssistantOverlayService::class.java)
    private val notifications get() = activity.getSystemService(NotificationManager::class.java)

    fun receive(intent: Intent?) {
        if (intent?.action != OPEN) return
        intent.action = null
        pending = true
        channel?.invokeMethod("open", null)
    }

    fun stop() {
        pending = false
        activity.stopService(service)
        notifications.cancel(SHORTCUT)
    }

    fun bind(engine: FlutterEngine) {
        receive(activity.intent)
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, "vetdosis/assistant").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "stop" -> { stop(); result.success(null) }
                    "sync" -> try {
                        val request = call.argument<String>("request")
                        val overlay = call.argument<Boolean>("overlay") == true
                        val shortcut = call.argument<Boolean>("notification") == true
                        val allowed = Settings.canDrawOverlays(activity)
                        val permitted = notifications.areNotificationsEnabled() &&
                            (Build.VERSION.SDK_INT < 26 || notifications.getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE)
                        if (request == "overlay" && overlay && !allowed) {
                            activity.startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                Uri.parse("package:" + activity.packageName)))
                        }
                        if (request == "notification" && shortcut && Build.VERSION.SDK_INT >= 33 &&
                            activity.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) {
                            activity.requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), SHORTCUT)
                        }
                        if (overlay && allowed) {
                            val intent = service.putExtra("left", call.argument<Boolean>("left") == true)
                                .putExtra("y", call.argument<Double>("y") ?: .75)
                            if (Build.VERSION.SDK_INT >= 26) activity.startForegroundService(intent)
                            else activity.startService(intent)
                        } else activity.stopService(service)
                        if (AssistantPolicy.showShortcut(shortcut, permitted, overlay && allowed))
                            notifications.notify(SHORTCUT, activity.assistantNotification(false))
                        else notifications.cancel(SHORTCUT)
                        val open = pending && !activity.getSystemService(KeyguardManager::class.java).isKeyguardLocked
                        pending = false
                        result.success(mapOf("overlay" to allowed, "notification" to permitted, "open" to open))
                    } catch (_: Exception) {
                        stop()
                        result.error("assistant_access", "Acceso no disponible", null)
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }
}
