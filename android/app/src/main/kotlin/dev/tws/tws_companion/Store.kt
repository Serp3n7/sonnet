package dev.tws.tws_companion

import android.content.Context
import es.antonborri.home_widget.HomeWidgetPlugin

/**
 * Shared state in home_widget's SharedPreferences, the same store the Flutter app
 * reads and writes, so the app, the home screen widget and the popup always agree.
 */
object Store {
    val ANC_KEYS = arrayOf("off", "adaptive", "transparency", "deepAnc")
    val ANC_LABELS = arrayOf("Off", "Adaptive", "Transparency", "Deep ANC")

    private fun prefs(c: Context) = HomeWidgetPlugin.getData(c)

    /** Demo mode exists only in debug builds; release builds always talk to real earbuds. */
    fun demo(c: Context) =
        (c.applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE) != 0 && prefs(c).getBoolean("demo", false)
    fun connected(c: Context) = prefs(c).getBoolean("connected", false)
    fun name(c: Context): String? = prefs(c).getString("name", null)

    private fun int(c: Context, key: String): Int = (prefs(c).all[key] as? Number)?.toInt() ?: -1
    fun left(c: Context) = int(c, "left")
    fun right(c: Context) = int(c, "right")
    fun case(c: Context) = int(c, "case")
    fun single(c: Context) = int(c, "single")
    fun profileId(c: Context): String? = prefs(c).getString("profile", null)

    fun ancIndex(c: Context): Int = ANC_KEYS.indexOf(prefs(c).getString("anc", "adaptive")).coerceAtLeast(0)

    fun setAnc(c: Context, index: Int) {
        prefs(c).edit().putString("anc", ANC_KEYS[index]).apply()
        BatteryAncWidget.refresh(c)
    }

    fun setBattery(c: Context, l: Int, r: Int, cs: Int, single: Int = -1) {
        if (demo(c)) return
        prefs(c).edit().putInt("left", l).putInt("right", r).putInt("case", cs).putInt("single", single).apply()
        BatteryAncWidget.refresh(c)
        PopupService.refresh(c)
    }

    fun setConnection(c: Context, connected: Boolean, name: String?, profileId: String?) {
        val e = prefs(c).edit().putBoolean("connected", connected).putString("profile", profileId)
        if (!demo(c)) {
            e.putString("name", name)
            if (!connected) e.putInt("left", -1).putInt("right", -1).putInt("case", -1).putInt("single", -1)
        }
        e.apply()
        BatteryAncWidget.refresh(c)
    }
}
