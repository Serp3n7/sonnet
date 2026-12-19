package dev.tws.tws_companion

import android.annotation.SuppressLint
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.bluetooth.BluetoothDevice
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.os.IBinder
import android.util.Log

/**
 * Keeps the control link to connected earbuds open: no UI and no Flutter engine, only the
 * profile-driven [DeviceClient]. It lives exactly as long as the earbuds are connected and stops
 * itself on disconnect, so nothing runs in the background when no earbuds are around.
 *
 * The connect popup is a separate, short-lived [PopupService] in its own process.
 */
class ConnectionService : Service() {
    companion object {
        private const val TAG = "ConnectionService"
        private const val CHANNEL = "connection"
        private const val ID = 2107
        private const val ACTION_STOP = "dev.tws.tws_companion.STOP_CONNECTION"

        /** Called by [ConnectReceiver] when earbuds with a profile connect. */
        fun start(context: Context, device: BluetoothDevice) {
            val i = Intent(context, ConnectionService::class.java).putExtra(BluetoothDevice.EXTRA_DEVICE, device)
            try {
                context.startForegroundService(i)
            } catch (e: Exception) {
                // Android 12+ can refuse a background start; still tell the user the earbuds connected.
                if (Compat.isBackgroundStartBlocked(e)) Log.w(TAG, "Background start blocked")
                else Log.w(TAG, "Connection start failed", e)
                PopupService.showFallback(context)
            }
        }

        /** Called when the earbuds disconnect or the link drops. */
        fun stop(context: Context) {
            context.startService(Intent(context, ConnectionService::class.java).setAction(ACTION_STOP))
        }
    }

    override fun onBind(intent: Intent?): IBinder? = null

    @SuppressLint("MissingPermission")
    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            DeviceClient.disconnect()
            stopSelf()
            return START_NOT_STICKY
        }
        Compat.startForeground(this, ID, notification())

        val device: BluetoothDevice? = Compat.deviceExtra(intent)
        if (device == null) { stopSelf(); return START_NOT_STICKY }

        if (!Store.demo(this)) {
            Profiles.forDevice(this, device.name)?.let { DeviceClient.connect(this, device, it) { stopSelf() } }
        }
        // The popup is its own short-lived process; this service never hosts UI.
        PopupService.show(this)
        if (Store.demo(this)) stopSelf() // nothing to keep open in demo mode
        return START_NOT_STICKY
    }

    override fun onDestroy() {
        if (DeviceClient.isConnected) DeviceClient.disconnect()
        super.onDestroy()
    }

    private fun notification(): Notification {
        getSystemService(NotificationManager::class.java).createNotificationChannel(
            NotificationChannel(CHANNEL, "Earbuds connection", NotificationManager.IMPORTANCE_MIN),
        )
        val open = PendingIntent.getActivity(
            this, 0, Intent(this, MainActivity::class.java).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
        )
        return Notification.Builder(this, CHANNEL)
            .setSmallIcon(R.drawable.ic_stat_earbuds)
            .setContentTitle(Store.name(this) ?: "Earbuds connected")
            .setContentText("Reading battery and noise control")
            .setContentIntent(open)
            .setOngoing(true)
            .build()
    }
}
