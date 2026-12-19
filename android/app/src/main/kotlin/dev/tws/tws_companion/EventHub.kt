package dev.tws.tws_companion

import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.EventChannel

/** Fan-out of native events (scan, connection, battery, ANC) to the Flutter app when it is running. */
object EventHub : EventChannel.StreamHandler {
    private var sink: EventChannel.EventSink? = null
    private val main = Handler(Looper.getMainLooper())

    override fun onListen(arguments: Any?, events: EventChannel.EventSink) { sink = events }
    override fun onCancel(arguments: Any?) { sink = null }

    fun emit(event: Map<String, Any?>) {
        main.post { sink?.success(event) }
    }
}
