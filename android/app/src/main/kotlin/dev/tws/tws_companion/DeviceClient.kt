package dev.tws.tws_companion

import android.annotation.SuppressLint
import android.bluetooth.BluetoothDevice
import android.bluetooth.BluetoothGatt
import android.bluetooth.BluetoothGattCallback
import android.bluetooth.BluetoothGattCharacteristic
import android.bluetooth.BluetoothGattDescriptor
import android.bluetooth.BluetoothProfile
import android.bluetooth.BluetoothSocket
import android.content.Context
import android.os.Handler
import android.os.Looper
import android.util.Log
import java.io.IOException
import java.util.UUID
import java.util.concurrent.Executors

/**
 * Runs a community device profile: opens its transport, sends battery and ANC commands encoded
 * by its codec, and turns matching reports into app state. Nothing here is model-specific.
 */
object DeviceClient {
    private const val TAG = "DeviceClient"
    private val main = Handler(Looper.getMainLooper())

    @Volatile private var transport: Transport? = null
    @Volatile var profile: Profile? = null
        private set
    @Volatile var connectedName: String? = null
        private set
    private var appContext: Context? = null
    private var codec: Codec? = null
    /** Battery ids reported by the earbuds (discovery), used to fill {ids} in the levels request. */
    @Volatile private var batteryIds: ByteArray? = null
    /** Told when the link ends, so [ConnectionService] can stop itself. */
    private var onEnded: (() -> Unit)? = null
    private val pollTask = Runnable { poll() }

    val isConnected get() = transport?.isOpen == true

    @SuppressLint("MissingPermission")
    fun connect(context: Context, device: BluetoothDevice, p: Profile, onEnded: () -> Unit = {}) {
        if (isConnected) return
        this.onEnded = onEnded
        appContext = context.applicationContext
        profile = p
        codec = if (p.codec == "raw") RawCodec() else GaiaV3Codec(p.vendor, p.version)
        val t: Transport = when (val spec = p.transport) {
            is TransportSpec.Rfcomm -> RfcommTransport(spec.uuid)
            is TransportSpec.Ble -> BleTransport(spec)
        }
        transport = t
        t.open(context, device, onOpen = {
            connectedName = device.name
            Store.setConnection(context, true, device.name, p.id)
            EventHub.emit(mapOf("type" to "connection", "connected" to true, "name" to device.name, "profile" to p.id))
            batteryIds = null
            val disc = p.battery?.discover
            if (disc != null) send(disc, null) else requestBattery()
            p.anc?.get?.let { send(it, null) }
            schedulePoll()
        }, onData = ::onData, onClosed = { main.post { disconnect() } })
    }

    fun disconnect() {
        transport?.close()
        transport = null
        main.removeCallbacksAndMessages(null)
        appContext?.let { Store.setConnection(it, false, connectedName, null) }
        connectedName = null
        profile = null
        codec?.reset()
        batteryIds = null
        EventHub.emit(mapOf("type" to "connection", "connected" to false))
        onEnded?.let { cb -> onEnded = null; main.post(cb) }
    }

    fun requestBattery() {
        val b = profile?.battery ?: return
        // A request with {ids} must wait until discovery reported which batteries exist.
        if (b.request.payload.contains("{ids}") && batteryIds == null) { b.discover?.let { send(it, null) }; return }
        send(b.request, null, batteryIds)
    }

    /** [appMode] is the app's AncMode index (off, adaptive, transparency, deepAnc). */
    fun setAnc(appMode: Int) {
        val anc = profile?.anc ?: return
        val value = anc.modes[Profiles.APP_MODES.getOrNull(appMode) ?: return] ?: return
        send(anc.set, value)
    }

    /**
     * Battery polling is only a fallback: the timer restarts on every battery report, so earbuds
     * that push their levels are never polled, and no poll wakes the radio while the screen is off.
     */
    private fun schedulePoll() {
        val seconds = profile?.battery?.pollSeconds ?: return
        main.removeCallbacks(pollTask)
        main.postDelayed(pollTask, seconds * 1000L)
    }

    private fun poll() {
        if (!isConnected) return
        val interactive = appContext?.getSystemService(android.os.PowerManager::class.java)?.isInteractive ?: true
        if (interactive) requestBattery()
        schedulePoll()
    }

    private fun send(cmd: CommandSpec, mode: Int?, ids: ByteArray? = null) {
        val c = codec ?: return
        transport?.write(c.encode(cmd, mode, ids))
    }

    private fun onData(bytes: ByteArray) {
        val c = codec ?: return
        val p = profile ?: return
        val ctx = appContext ?: return
        for (msg in c.decode(bytes)) {
            p.battery?.let { b ->
                val dr = b.discoverReport
                if (dr != null && c.matches(dr, msg) && !(dr.feature == b.report.feature && dr.command == b.report.command)) {
                    batteryIds = msg.payload.copyOf()
                    send(b.request, null, batteryIds)
                    return@let
                }
                if (c.matches(b.report, msg)) {
                    val levels = parseBattery(b, msg.payload)
                    Store.setBattery(ctx, levels[0], levels[1], levels[2], levels[3])
                    main.post { schedulePoll() } // fresh data: push the next poll back
                    main.post {
                        EventHub.emit(mapOf("type" to "battery", "left" to levels[0].orNull(), "right" to levels[1].orNull(),
                            "case" to levels[2].orNull(), "single" to levels[3].orNull()))
                    }
                }
            }
            p.anc?.let { a ->
                val r = a.reports.firstOrNull { c.matches(it, msg) } ?: return@let
                val value = msg.payload.getOrNull(r.offset)?.toInt()?.and(0xFF) ?: return@let
                val name = a.modes.entries.firstOrNull { it.value == value }?.key ?: return@let
                val index = Profiles.APP_MODES.indexOf(name)
                Store.setAnc(ctx, index)
                main.post { EventHub.emit(mapOf("type" to "anc", "mode" to index)) }
            }
        }
    }

    private fun parseBattery(b: BatterySpec, payload: ByteArray): IntArray {
        fun clean(v: Int) = if (v in 0..100) v else -1
        val out = intArrayOf(-1, -1, -1, -1)
        val keys = Profiles.BATTERY_SLOTS
        if (b.format == "offsets") {
            keys.forEachIndexed { i, k -> b.map[k]?.let { off -> payload.getOrNull(off)?.let { out[i] = clean(it.toInt() and 0xFF) } } }
        } else {
            var k = 0
            while (k + 1 < payload.size) {
                val id = payload[k].toInt() and 0xFF
                val level = payload[k + 1].toInt() and 0xFF
                keys.forEachIndexed { i, key -> if (b.map[key] == id) out[i] = clean(level) }
                k += 2
            }
        }
        return out
    }

    private fun Int.orNull(): Int? = if (this < 0) null else this

    // ---- codecs ----

    class Message(val feature: Int, val command: Int, val type: Int, val payload: ByteArray)

    interface Codec {
        fun encode(cmd: CommandSpec, mode: Int?, ids: ByteArray? = null): ByteArray
        fun decode(bytes: ByteArray): List<Message>
        fun matches(r: ReportSpec, m: Message): Boolean
        fun reset() {}
    }

    /** Qualcomm GAIA v3: FF | ver | flags | len | vendor(2) | command(2) | payload. */
    class GaiaV3Codec(private val vendor: Int, private val version: Int) : Codec {
        private var pending = ByteArray(0)

        override fun encode(cmd: CommandSpec, mode: Int?, ids: ByteArray?): ByteArray {
            val payload = Profiles.hex(cmd.payload, mode, ids)
            val word = (cmd.feature shl 9) or cmd.command // type 0 = command
            val ext = payload.size > 255
            val head = if (ext) 5 else 4
            val f = ByteArray(head + 4 + payload.size)
            f[0] = 0xFF.toByte(); f[1] = version.toByte(); f[2] = if (ext) 0x02 else 0
            if (ext) { f[3] = (payload.size shr 8).toByte(); f[4] = payload.size.toByte() } else f[3] = payload.size.toByte()
            f[head] = (vendor shr 8).toByte(); f[head + 1] = vendor.toByte()
            f[head + 2] = (word shr 8).toByte(); f[head + 3] = word.toByte()
            payload.copyInto(f, head + 4)
            return f
        }

        override fun decode(bytes: ByteArray): List<Message> {
            pending += bytes
            val out = ArrayList<Message>()
            var i = 0
            while (true) {
                while (i < pending.size && pending[i] != 0xFF.toByte()) i++
                if (pending.size - i < 4) break
                val flags = pending[i + 2].toInt()
                val ext = flags and 0x02 != 0
                if (ext && pending.size - i < 5) break
                val len = if (ext) ((pending[i + 3].toInt() and 0xFF) shl 8) or (pending[i + 4].toInt() and 0xFF) else pending[i + 3].toInt() and 0xFF
                val head = if (ext) 5 else 4
                val total = head + 4 + len + (if (flags and 0x01 != 0) 1 else 0)
                if (pending.size - i < total) break
                val b = i + head
                val v = ((pending[b].toInt() and 0xFF) shl 8) or (pending[b + 1].toInt() and 0xFF)
                val w = ((pending[b + 2].toInt() and 0xFF) shl 8) or (pending[b + 3].toInt() and 0xFF)
                if (v == vendor) out += Message(w shr 9, w and 0x7F, (w shr 7) and 0x3, pending.copyOfRange(b + 4, b + 4 + len))
                i += total
            }
            pending = pending.copyOfRange(i.coerceAtMost(pending.size), pending.size)
            return out
        }

        override fun matches(r: ReportSpec, m: Message): Boolean {
            if (m.type == 3 || r.feature != m.feature || r.command != m.command) return false
            return when (r.type) { "response" -> m.type == 2; "notification" -> m.type == 1; else -> m.type == 1 || m.type == 2 }
        }

        override fun reset() { pending = ByteArray(0) }
    }

    /** No framing: commands are sent as-is, each received packet is one message. */
    class RawCodec : Codec {
        override fun encode(cmd: CommandSpec, mode: Int?, ids: ByteArray?) = Profiles.hex(cmd.payload, mode, ids)
        override fun decode(bytes: ByteArray) = listOf(Message(0, 0, 0, bytes))
        override fun matches(r: ReportSpec, m: Message): Boolean {
            val pre = r.prefix ?: return false
            return m.payload.size >= pre.size && pre.indices.all { m.payload[it] == pre[it] }
        }
    }

    // ---- transports ----

    interface Transport {
        val isOpen: Boolean
        fun open(c: Context, d: BluetoothDevice, onOpen: () -> Unit, onData: (ByteArray) -> Unit, onClosed: () -> Unit)
        fun write(bytes: ByteArray)
        fun close()
    }

    class RfcommTransport(private val uuid: UUID) : Transport {
        private val io = Executors.newSingleThreadExecutor()
        @Volatile private var socket: BluetoothSocket? = null
        override val isOpen get() = socket?.isConnected == true

        @SuppressLint("MissingPermission")
        override fun open(c: Context, d: BluetoothDevice, onOpen: () -> Unit, onData: (ByteArray) -> Unit, onClosed: () -> Unit) {
            io.execute {
                try {
                    val s = d.createRfcommSocketToServiceRecord(uuid)
                    s.connect()
                    socket = s
                    onOpen()
                    Thread({
                        val buf = ByteArray(1024)
                        try {
                            while (true) { val n = s.inputStream.read(buf); if (n < 0) break; onData(buf.copyOf(n)) }
                        } catch (_: IOException) {}
                        onClosed()
                    }, "rfcomm-read").start()
                } catch (e: Exception) {
                    Log.w(TAG, "RFCOMM connect failed: ${e.message}"); onClosed()
                }
            }
        }

        override fun write(bytes: ByteArray) {
            val s = socket ?: return
            io.execute { try { s.outputStream.write(bytes); s.outputStream.flush() } catch (e: IOException) { Log.w(TAG, "write failed: ${e.message}") } }
        }

        override fun close() { try { socket?.close() } catch (_: IOException) {}; socket = null }
    }

    /** BLE GATT: write to one characteristic, receive notifications on another. One GATT operation at a time. */
    class BleTransport(private val spec: TransportSpec.Ble) : Transport {
        private val cccd: UUID = UUID.fromString("00002902-0000-1000-8000-00805f9b34fb")
        private var gatt: BluetoothGatt? = null
        private var writeChar: BluetoothGattCharacteristic? = null
        private val queue = ArrayDeque<ByteArray>()
        private var busy = false
        @Volatile private var ready = false
        override val isOpen get() = ready

        @SuppressLint("MissingPermission")
        override fun open(c: Context, d: BluetoothDevice, onOpen: () -> Unit, onData: (ByteArray) -> Unit, onClosed: () -> Unit) {
            gatt = d.connectGatt(c, false, object : BluetoothGattCallback() {
                override fun onConnectionStateChange(g: BluetoothGatt, status: Int, state: Int) {
                    if (state == BluetoothProfile.STATE_CONNECTED) g.discoverServices()
                    else if (state == BluetoothProfile.STATE_DISCONNECTED) { ready = false; g.close(); onClosed() }
                }

                override fun onServicesDiscovered(g: BluetoothGatt, status: Int) {
                    val svc = g.getService(spec.service) ?: run { Log.w(TAG, "BLE service ${spec.service} not found"); g.disconnect(); return }
                    writeChar = svc.getCharacteristic(spec.write)
                    val notify = svc.getCharacteristic(spec.notify)
                    if (writeChar == null || notify == null) { Log.w(TAG, "BLE characteristics not found"); g.disconnect(); return }
                    g.setCharacteristicNotification(notify, true)
                    val desc = notify.getDescriptor(cccd)
                    if (desc == null) { ready = true; onOpen(); return }
                    Compat.enableNotifications(g, desc)
                }

                override fun onDescriptorWrite(g: BluetoothGatt, d: BluetoothGattDescriptor, status: Int) {
                    ready = true
                    onOpen()
                }

                // Android 13+ passes the value; older versions only call the deprecated overload.
                override fun onCharacteristicChanged(g: BluetoothGatt, ch: BluetoothGattCharacteristic, value: ByteArray) {
                    if (ch.uuid == spec.notify) onData(value)
                }

                @Deprecated("Used before Android 13")
                override fun onCharacteristicChanged(g: BluetoothGatt, ch: BluetoothGattCharacteristic) {
                    @Suppress("DEPRECATION")
                    if (android.os.Build.VERSION.SDK_INT < 33 && ch.uuid == spec.notify) onData(ch.value ?: return)
                }

                override fun onCharacteristicWrite(g: BluetoothGatt, ch: BluetoothGattCharacteristic, status: Int) {
                    synchronized(queue) { busy = false }
                    pump()
                }
            }, BluetoothDevice.TRANSPORT_LE)
        }

        override fun write(bytes: ByteArray) {
            synchronized(queue) { queue.addLast(bytes) }
            pump()
        }

        @SuppressLint("MissingPermission")
        private fun pump() {
            val next: ByteArray
            synchronized(queue) {
                if (busy || !ready || queue.isEmpty()) return
                next = queue.removeFirst(); busy = true
            }
            val ch = writeChar ?: return
            gatt?.let { Compat.writeCharacteristic(it, ch, next) }
        }

        @SuppressLint("MissingPermission")
        override fun close() { ready = false; gatt?.disconnect(); gatt = null }
    }
}
