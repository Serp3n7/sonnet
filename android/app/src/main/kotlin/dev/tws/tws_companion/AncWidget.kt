package dev.tws.tws_companion

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.util.Log
import android.widget.RemoteViews

/**
 * Small noise-control widget (2×1): the current mode with its icon. A tap switches to the next
 * mode the connected earbuds' profile supports. When no earbuds are connected it shows that and
 * a tap opens Sonnet instead.
 */
class AncWidget : AppWidgetProvider() {
    companion object {
        private const val TAG = "AncWidget"
        private const val ACTION_CYCLE = "dev.tws.tws_companion.WIDGET_ANC_CYCLE"

        // Moondrop icon font glyphs, same as the app: off, adaptive, transparency, deep ANC.
        private val GLYPHS = intArrayOf(0xe68f, 0xe697, 0xe680, 0xe68e)
        private var iconFont: Typeface? = null

        fun refresh(c: Context) {
            val m = AppWidgetManager.getInstance(c)
            for (id in m.getAppWidgetIds(ComponentName(c, AncWidget::class.java))) update(c, m, id)
        }

        /** Modes the active profile supports, as app mode indexes; all four in demo mode. */
        private fun supportedModes(c: Context): List<Int> {
            if (Store.demo(c)) return Profiles.APP_MODES.indices.toList()
            val anc = Profiles.byId(c, Store.profileId(c))?.anc ?: return emptyList()
            return Profiles.APP_MODES.indices.filter { Profiles.APP_MODES[it] in anc.modes }
        }

        private fun update(c: Context, m: AppWidgetManager, id: Int) {
            val v = RemoteViews(c.packageName, R.layout.widget_anc)
            val live = Store.demo(c) || Store.connected(c)
            val modes = supportedModes(c)
            val current = Store.ancIndex(c)
            val active = live && modes.isNotEmpty()
            v.setTextViewText(R.id.anc_mode, when {
                !live -> "Not connected"
                modes.isEmpty() -> "Not supported"
                else -> Store.ANC_LABELS[current]
            })
            v.setImageViewBitmap(R.id.anc_icon, icon(c, GLYPHS[current], active))
            v.setContentDescription(R.id.anc_root, if (active) "Noise control ${Store.ANC_LABELS[current]}. Tap to switch." else "Noise control unavailable")
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            val tap = if (active) PendingIntent.getBroadcast(c, id, Intent(c, AncWidget::class.java).setAction(ACTION_CYCLE), flags)
            else PendingIntent.getActivity(c, id + 2000, Intent(c, MainActivity::class.java), flags)
            v.setOnClickPendingIntent(R.id.anc_root, tap)
            m.updateAppWidget(id, v)
        }

        /** Mode glyph on a round tile: system blue when active, grey when unavailable. */
        private fun icon(c: Context, glyph: Int, active: Boolean): Bitmap {
            val d = c.resources.displayMetrics.density
            val px = (36 * d).toInt()
            val b = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
            val cv = Canvas(b)
            val dark = (c.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
            val bg = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = when {
                    active && dark -> Color.rgb(10, 132, 255)
                    active -> Color.rgb(0, 122, 255)
                    dark -> Color.rgb(44, 44, 46)
                    else -> Color.rgb(229, 229, 234)
                }
            }
            cv.drawCircle(px / 2f, px / 2f, px / 2f, bg)
            val font = iconFont ?: try {
                Typeface.createFromAsset(c.assets, "flutter_assets/assets/fonts/MoondropIcons.ttf").also { iconFont = it }
            } catch (e: Exception) { Log.w(TAG, "Icon font unavailable: ${e.message}"); null }
            if (font != null) {
                val p = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    typeface = font
                    textSize = px * 0.56f
                    textAlign = Paint.Align.CENTER
                    color = if (active) Color.WHITE else Color.rgb(142, 142, 147)
                }
                val y = px / 2f - (p.descent() + p.ascent()) / 2f
                cv.drawText(String(Character.toChars(glyph)), px / 2f, y, p)
            }
            return b
        }
    }

    override fun onUpdate(c: Context, m: AppWidgetManager, ids: IntArray) {
        for (id in ids) update(c, m, id)
    }

    override fun onReceive(c: Context, intent: Intent) {
        super.onReceive(c, intent)
        if (intent.action != ACTION_CYCLE) return
        val modes = supportedModes(c)
        if (modes.isEmpty() || !(Store.demo(c) || Store.connected(c))) return
        val next = modes[(modes.indexOf(Store.ancIndex(c)) + 1).mod(modes.size)]
        Store.setAnc(c, next) // also redraws both widgets
        if (!Store.demo(c)) DeviceClient.setAnc(next)
    }
}
