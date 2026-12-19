package dev.tws.tws_companion

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothDevice
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build

/**
 * Fast Pair-style trigger: when audio earbuds connect, show the battery popup
 * and open the GAIA channel, even if the app is not running (same approach as the Moondrop app).
 */
class ConnectReceiver : BroadcastReceiver() {
    companion object { const val ACTION_DEBUG_CONNECT = "dev.tws.tws_companion.DEBUG_CONNECT" }

    @SuppressLint("MissingPermission")
    override fun onReceive(context: Context, intent: Intent) {
        // Debug builds only: `adb shell am broadcast -a dev.tws.tws_companion.DEBUG_CONNECT -n dev.tws.tws_companion/.ConnectReceiver`
        // exercises the same background path as a real connection (the emulator has no Bluetooth).
        if (intent.action == ACTION_DEBUG_CONNECT) {
            if (context.applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE != 0) PopupService.preview(context)
            return
        }
        if (!Compat.canConnect(context)) return
        val device: BluetoothDevice = Compat.deviceExtra(intent) ?: return

        when (intent.action) {
            BluetoothDevice.ACTION_ACL_CONNECTED -> {
                // Only earbuds with a community profile get the popup and a control connection.
                if (Profiles.forDevice(context, device.name) == null) return
                ConnectionService.start(context, device)
            }
            BluetoothDevice.ACTION_ACL_DISCONNECTED -> {
                if (DeviceClient.connectedName != null && DeviceClient.connectedName == device.name) ConnectionService.stop(context)
            }
        }
    }
}
