package dev.tws.tws_companion

import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.graphics.PixelFormat
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.Process
import android.provider.Settings
import android.util.Log
import android.view.Gravity
import android.view.WindowManager
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterSurfaceView
import io.flutter.embedding.android.FlutterView
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.embedding.engine.dart.DartExecutor
import io.flutter.plugin.common.MethodChannel

/**
 * The connect popup, as its own short-lived service in a separate process (`:popup`, see the manifest).
 *
 * It exists only while the sheet is on screen: it starts a Flutter engine running `popupMain`,
 * shows it in an overlay window for [AUTO_DISMISS_MS], then destroys the engine and ends its
 * process, so no rendering engine or memory stays behind in the background. The Bluetooth link
 * is held separately by [ConnectionService] in the main process, which has no UI at all.
 *
 * Live battery updates reach it as a package-private broadcast carrying the new levels.
 */
class PopupService : Service() {
    companion object {
        private const val TAG = "PopupService"
        private const val CHANNEL_SERVICE = "popup_service"
        private const val CHANNEL_FALLBACK = "popup_fallback"
        private const val ID_SERVICE = 2109
        private const val ID_FALLBACK = 2108
        private const val AUTO_DISMISS_MS = 12_000L
        private const val ACTION_REFRESH = "dev.tws.tws_companion.POPUP_REFRESH"

        /** Shows the popup (or the notification fallback). Returns "overlay" or "notification". */
        fun show(context: Context): String {
            if (!Settings.canDrawOverlays(context)) { showFallback(context); return "notification" }
            return try {
                context.startForegroundService(Intent(context, PopupService::class.java))
                "overlay"
            } catch (e: Exception) {
                Log.w(TAG, "Popup start refused, using notification", e)
                showFallback(context)
                "notification"
            }
        }

        /** Settings → Test popup and the debug connect broadcast. */
        fun preview(context: Context): String = show(context)

        /** Pushes new levels to the popup if it is showing; a no-op broadcast otherwise. */
        fun refresh(c: Context) {
            c.sendBroadcast(
                Intent(ACTION_REFRESH).setPackage(c.packageName)
                    .putExtra("left", Store.left(c)).putExtra("right", Store.right(c))
                    .putExtra("case", Store.case(c)).putExtra("single", Store.single(c))
                    .putExtra("name", Store.name(c)),
            )
        }

        fun showFallback(c: Context) {
            val nm = c.getSystemService(NotificationManager::class.java)
            nm.createNotificationChannel(NotificationChannel(CHANNEL_FALLBACK, "Connect popup", NotificationManager.IMPORTANCE_HIGH))
            fun f(v: Int) = if (v < 0) "—" else "$v%"
            val single = Store.single(c)
            val text = if (single >= 0 && Store.left(c) < 0 && Store.right(c) < 0) "Battery ${f(single)}"
            else "Left ${f(Store.left(c))} · Right ${f(Store.right(c))} · Case ${f(Store.case(c))}"
            val n = Notification.Builder(c, CHANNEL_FALLBACK)
                .setSmallIcon(R.drawable.ic_stat_earbuds)
                .setContentTitle(Store.name(c) ?: "Earbuds connected")
                .setContentText(text)
                .setContentIntent(openAppIntent(c))
                .setAutoCancel(true)
                .build()
            nm.notify(ID_FALLBACK, n)
        }

        private fun openAppIntent(c: Context) = PendingIntent.getActivity(
            c, 0, Intent(c, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
    }

    private val main = Handler(Looper.getMainLooper())
    private var engine: FlutterEngine? = null
    private var view: FlutterView? = null
    private var popupChannel: MethodChannel? = null

    private val refreshReceiver = object : BroadcastReceiver() {
        override fun onReceive(c: Context, i: Intent) {
            popupChannel?.invokeMethod("refresh", mapOf(
                "left" to i.getIntExtra("left", -1), "right" to i.getIntExtra("right", -1),
                "case" to i.getIntExtra("case", -1), "single" to i.getIntExtra("single", -1),
                "name" to i.getStringExtra("name"),
            ))
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onCreate() {
        super.onCreate()
        Compat.registerAppOnlyReceiver(this, refreshReceiver, IntentFilter(ACTION_REFRESH))
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        // Required for a service started from the background; removed as soon as the sheet closes.
        val nm = getSystemService(NotificationManager::class.java)
        nm.createNotificationChannel(NotificationChannel(CHANNEL_SERVICE, "Connect popup (while showing)", NotificationManager.IMPORTANCE_MIN))
        Compat.startForeground(this, ID_SERVICE,
            Notification.Builder(this, CHANNEL_SERVICE).setSmallIcon(R.drawable.ic_stat_earbuds).setContentTitle("Earbuds connected").build())
        if (Settings.canDrawOverlays(this)) showOverlay() else { showFallback(this); finish() }
        return START_NOT_STICKY
    }

    private fun showOverlay() {
        if (view != null) { scheduleDismiss(); return } // already showing: just keep it up a bit longer
        val loader = FlutterInjector.instance().flutterLoader()
        loader.startInitialization(applicationContext)
        loader.ensureInitializationComplete(applicationContext, null)

        val e = FlutterEngine(this)
        e.dartExecutor.executeDartEntrypoint(DartExecutor.DartEntrypoint(loader.findAppBundlePath(), "popupMain"))
        popupChannel = MethodChannel(e.dartExecutor.binaryMessenger, "tws/popup").also { ch ->
            ch.setMethodCallHandler { call, result ->
                when (call.method) {
                    "dismiss" -> { result.success(null); finish() }
                    "openApp" -> {
                        startActivity(Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                        result.success(null); finish()
                    }
                    else -> result.notImplemented()
                }
            }
        }
        // Read-only profile access so the popup can show the model's device images.
        MethodChannel(e.dartExecutor.binaryMessenger, "tws/companion").setMethodCallHandler { call, result ->
            if (call.method == "listProfiles") result.success(mapOf("builtIn" to Profiles.builtInJson(this), "user" to Profiles.userJson(this)))
            else result.notImplemented()
        }
        val v = FlutterView(this, FlutterSurfaceView(this, true))
        v.attachToFlutterEngine(e)
        e.lifecycleChannel.appIsResumed()

        val density = resources.displayMetrics.density
        // Full screen like the AirPods sheet: the screen behind is dimmed and (Android 12+) blurred,
        // the Flutter sheet sits at the bottom and a tap outside dismisses it.
        val lp = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
                WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS or WindowManager.LayoutParams.FLAG_DIM_BEHIND,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.BOTTOM
            // Android 12+ blurs the screen behind the sheet; older versions get a deeper dim instead.
            if (android.os.Build.VERSION.SDK_INT >= 31 && Compat.supportsBlurBehind(this@PopupService)) {
                flags = flags or WindowManager.LayoutParams.FLAG_BLUR_BEHIND
                blurBehindRadius = (24 * density).toInt()
                dimAmount = 0.18f
            } else dimAmount = 0.42f
        }
        getSystemService(WindowManager::class.java).addView(v, lp)
        engine = e
        view = v
        scheduleDismiss()
    }

    private fun scheduleDismiss() {
        main.removeCallbacksAndMessages(null)
        main.postDelayed({ finish() }, AUTO_DISMISS_MS)
    }

    /** Tears down the window and engine and stops; onDestroy then ends the whole :popup process. */
    private fun finish() {
        main.removeCallbacksAndMessages(null)
        view?.let {
            try { getSystemService(WindowManager::class.java).removeView(it) } catch (_: Exception) {}
            it.detachFromFlutterEngine()
        }
        engine?.destroy()
        view = null; engine = null; popupChannel = null
        stopForeground(STOP_FOREGROUND_REMOVE)
        stopSelf()
    }

    override fun onDestroy() {
        finish()
        try { unregisterReceiver(refreshReceiver) } catch (_: Exception) {}
        super.onDestroy()
        // This process only ever hosts the popup; ending it frees the Flutter runtime right away
        // instead of leaving a cached process holding tens of MB.
        Process.killProcess(Process.myPid())
    }
}
