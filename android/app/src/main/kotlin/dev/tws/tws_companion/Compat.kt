package dev.tws.tws_companion

import android.Manifest
import android.annotation.SuppressLint
import android.app.Notification
import android.app.Service
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.PackageManager
import android.content.pm.ServiceInfo
import android.os.Build

/**
 * Version differences between Android 8 (API 26, the minimum) and current Android, in one place.
 * Android 12 (API 31) split Bluetooth into its own runtime permissions; Android 13 (API 33)
 * added notification permission and typed APIs for parcelables and GATT writes.
 */
object Compat {
    /** Runtime permissions to request on this Android version. */
    val runtimePermissions: Array<String>
        get() = buildList {
            if (Build.VERSION.SDK_INT >= 31) { add(Manifest.permission.BLUETOOTH_SCAN); add(Manifest.permission.BLUETOOTH_CONNECT) }
            else add(Manifest.permission.ACCESS_FINE_LOCATION) // needed for BLE scans before Android 12
            if (Build.VERSION.SDK_INT >= 33) add(Manifest.permission.POST_NOTIFICATIONS)
        }.toTypedArray()

    private fun granted(c: Context, p: String) = c.checkSelfPermission(p) == PackageManager.PERMISSION_GRANTED

    /** Connecting and reading names: a runtime permission only from Android 12; install-time before. */
    fun canConnect(c: Context) = Build.VERSION.SDK_INT < 31 || granted(c, Manifest.permission.BLUETOOTH_CONNECT)

    /** BLE scanning: BLUETOOTH_SCAN from Android 12, location before. */
    fun canScan(c: Context) =
        if (Build.VERSION.SDK_INT >= 31) granted(c, Manifest.permission.BLUETOOTH_SCAN) else granted(c, Manifest.permission.ACCESS_FINE_LOCATION)

    fun deviceExtra(intent: Intent?): BluetoothDevice? = when {
        intent == null -> null
        Build.VERSION.SDK_INT >= 33 -> intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE, BluetoothDevice::class.java)
        else -> @Suppress("DEPRECATION") intent.getParcelableExtra(BluetoothDevice.EXTRA_DEVICE)
    }

    /** startForeground with the connectedDevice type where Android supports service types (10+). */
    fun startForeground(s: Service, id: Int, n: Notification) {
        if (Build.VERSION.SDK_INT >= 29) s.startForeground(id, n, ServiceInfo.FOREGROUND_SERVICE_TYPE_CONNECTED_DEVICE)
        else s.startForeground(id, n)
    }

    /** Android 12+ refuses some background foreground-service starts; the class doesn't exist earlier. */
    fun isBackgroundStartBlocked(e: Throwable) =
        Build.VERSION.SDK_INT >= 31 && e.javaClass.name == "android.app.ForegroundServiceStartNotAllowedException"

    fun registerAppOnlyReceiver(c: Context, r: BroadcastReceiver, f: IntentFilter) {
        if (Build.VERSION.SDK_INT >= 33) c.registerReceiver(r, f, Context.RECEIVER_NOT_EXPORTED)
        else c.registerReceiver(r, f) // the action is package-scoped via Intent.setPackage
    }

    @SuppressLint("MissingPermission")
    fun writeCharacteristic(g: BluetoothGatt, ch: BluetoothGattCharacteristic, value: ByteArray) {
        if (Build.VERSION.SDK_INT >= 33) g.writeCharacteristic(ch, value, BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT)
        else @Suppress("DEPRECATION") run {
            ch.writeType = BluetoothGattCharacteristic.WRITE_TYPE_DEFAULT
            ch.value = value
            g.writeCharacteristic(ch)
        }
    }

    @SuppressLint("MissingPermission")
    fun enableNotifications(g: BluetoothGatt, d: BluetoothGattDescriptor) {
        if (Build.VERSION.SDK_INT >= 33) g.writeDescriptor(d, BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE)
        else @Suppress("DEPRECATION") run {
            d.value = BluetoothGattDescriptor.ENABLE_NOTIFICATION_VALUE
            g.writeDescriptor(d)
        }
    }

    /** Whether the system can blur behind overlay windows (Android 12+, and not disabled by the device). */
    fun supportsBlurBehind(c: Context): Boolean =
        Build.VERSION.SDK_INT >= 31 && c.getSystemService(android.view.WindowManager::class.java).isCrossWindowBlurEnabled
}
