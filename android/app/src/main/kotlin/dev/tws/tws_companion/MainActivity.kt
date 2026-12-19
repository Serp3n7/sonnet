package dev.tws.tws_companion

import android.Manifest
import android.annotation.SuppressLint
import android.bluetooth.BluetoothManager
import android.bluetooth.le.ScanCallback
import android.bluetooth.le.ScanResult
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object { private const val REQ_IMPORT = 7001 }

    private val main = Handler(Looper.getMainLooper())
    private val found = LinkedHashSet<String>()
    private var scanning = false

    private val permissions get() = Compat.runtimePermissions

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // FlutterActivity paints a 25% black status bar; Cupertino expects content to run underneath.
        @Suppress("DEPRECATION")
        window.statusBarColor = android.graphics.Color.TRANSPARENT
        val missing = permissions.filter { checkSelfPermission(it) != PackageManager.PERMISSION_GRANTED }
        if (missing.isNotEmpty()) requestPermissions(missing.toTypedArray(), 41)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val messenger = flutterEngine.dartExecutor.binaryMessenger
        EventChannel(messenger, "tws/companion/events").setStreamHandler(EventHub)
        MethodChannel(messenger, "tws/companion").setMethodCallHandler { call, result ->
            when (call.method) {
                "startScan" -> { startScan(); result.success(null) }
                "setAnc" -> { DeviceClient.setAnc(call.argument<Int>("mode") ?: 0); result.success(null) }
                // Community profiles
                "listProfiles" -> result.success(mapOf("builtIn" to Profiles.builtInJson(this), "user" to Profiles.userJson(this)))
                "saveUserProfile" -> {
                    val err = Profiles.saveUser(this, call.argument<String>("json") ?: "")
                    if (err == null) result.success(null) else result.error("INVALID_PROFILE", err, null)
                }
                "deleteUserProfile" -> result.success(Profiles.deleteUser(this, call.argument<String>("id") ?: ""))
                "importProfileFile" -> {
                    pendingImport = result
                    startActivityForResult(Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
                        .setType("*/*").putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/json", "text/plain", "application/octet-stream")), REQ_IMPORT)
                }
                "bondedDevices" -> result.success(bondedDevices())
                "hasOverlayPermission" -> result.success(Settings.canDrawOverlays(this))
                "sdkInt" -> result.success(android.os.Build.VERSION.SDK_INT)
                "previewPopup" -> result.success(PopupService.preview(this))
                "requestPinWidget" -> {
                    val mgr = getSystemService(android.appwidget.AppWidgetManager::class.java)
                    val ok = mgr.isRequestPinAppWidgetSupported &&
                        mgr.requestPinAppWidget(android.content.ComponentName(this,
                            if (call.argument<String>("kind") == "anc") AncWidget::class.java else BatteryAncWidget::class.java), null, null)
                    result.success(ok)
                }
                "requestOverlayPermission" -> {
                    startActivity(Intent(Settings.ACTION_MANAGE_OVERLAY_PERMISSION, Uri.parse("package:$packageName")))
                    result.success(null)
                }
                else -> result.notImplemented()
            }
        }
    }

    private var pendingImport: MethodChannel.Result? = null

    @Deprecated("Activity result API is not available on FlutterActivity")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        @Suppress("DEPRECATION") super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != REQ_IMPORT) return
        val r = pendingImport ?: return
        pendingImport = null
        val uri = data?.data
        if (resultCode != RESULT_OK || uri == null) { r.success(null); return }
        try {
            val text = contentResolver.openInputStream(uri)?.bufferedReader()?.use { it.readText() }
            if (text == null || text.length > 4_000_000) r.error("READ_FAILED", "File is empty or too large", null) else r.success(text)
        } catch (e: Exception) { r.error("READ_FAILED", e.message, null) }
    }

    /** Paired audio devices with their advertised service UUIDs, to help people start a profile. */
    @SuppressLint("MissingPermission")
    private fun bondedDevices(): List<Map<String, Any?>> {
        if (!Compat.canConnect(this)) return emptyList()
        val adapter = getSystemService(BluetoothManager::class.java)?.adapter ?: return emptyList()
        return adapter.bondedDevices.orEmpty().map { d ->
            val type = when (d.type) { 1 -> "classic"; 2 -> "le"; 3 -> "dual"; else -> "unknown" }
            mapOf(
                "name" to (d.name ?: "Unnamed device"),
                "type" to type,
                "audio" to (d.bluetoothClass?.majorDeviceClass == android.bluetooth.BluetoothClass.Device.Major.AUDIO_VIDEO),
                "uuids" to (d.uuids?.map { it.uuid.toString() } ?: emptyList<String>()),
                "profile" to Profiles.forDevice(this, d.name)?.id,
            )
        }.sortedByDescending { it["audio"] as Boolean }
    }

    private fun emitScan(status: String) =
        EventHub.emit(mapOf("type" to "scan", "status" to status, "active" to scanning))

    @SuppressLint("MissingPermission")
    private fun startScan() {
        if (!Compat.canScan(this)) {
            requestPermissions(permissions, 41); return
        }
        val adapter = getSystemService(BluetoothManager::class.java)?.adapter
        if (adapter == null || !adapter.isEnabled) { emitScan("Bluetooth is off. Turn it on and try again."); return }
        val scanner = adapter.bluetoothLeScanner ?: run { emitScan("BLE scanning is unavailable on this device"); return }
        found.clear()
        scanning = true
        emitScan("Scanning nearby devices…")
        val cb = object : ScanCallback() {
            override fun onScanResult(type: Int, r: ScanResult) {
                val name = try { r.device.name } catch (_: SecurityException) { null } ?: return
                if (found.add(name.trim())) emitScan("${found.size} nearby · ${found.take(3).joinToString(" · ")}")
            }
            override fun onScanFailed(code: Int) { scanning = false; emitScan("Scan failed ($code). Try again.") }
        }
        scanner.startScan(cb)
        main.postDelayed({
            try { scanner.stopScan(cb) } catch (_: SecurityException) {}
            scanning = false
            emitScan(if (found.isEmpty()) "No nearby devices found. Put earbuds in pairing mode and scan again."
                     else "${found.size} found · ${found.take(3).joinToString(" · ")}")
        }, 10_000)
    }
}
