package dev.tws.tws_companion

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.view.View
import android.widget.RemoteViews

/**
 * Compact battery widget: one slim row with a ring and percentage for left, right and case
 * (or one ring for headphones). Tap opens Sonnet. Noise control has its own widget, [AncWidget].
 *
 * The class keeps its original name so battery widgets people already placed keep working.
 */
class BatteryAncWidget : AppWidgetProvider() {
    companion object {
        /** Redraws every Sonnet widget (battery and noise control). */
        fun refresh(c: Context) {
            val m = AppWidgetManager.getInstance(c)
            for (id in m.getAppWidgetIds(ComponentName(c, BatteryAncWidget::class.java))) update(c, m, id)
            AncWidget.refresh(c)
        }

        private fun update(c: Context, m: AppWidgetManager, id: Int) {
            val v = RemoteViews(c.packageName, R.layout.widget_battery)
            val demo = Store.demo(c)
            // Demo shows the previewed model; otherwise the profile of the connected earbuds.
            val profile = if (demo) Profiles.demoProfile(c) else Profiles.byId(c, Store.profileId(c))
            val textIds = intArrayOf(R.id.widget_left, R.id.widget_right, R.id.widget_case)
            val ringIds = intArrayOf(R.id.widget_ring_left, R.id.widget_ring_right, R.id.widget_ring_case)
            val cellIds = intArrayOf(R.id.widget_cell_left, R.id.widget_cell_right, R.id.widget_cell_case)
            // Headphones report one "single" battery: show one ring instead of left, right and case.
            val slots = if (isSingle(c, profile)) listOf("single") else listOf("left", "right", "case")
            val levelOf = mapOf("left" to Store.left(c), "right" to Store.right(c), "case" to Store.case(c), "single" to Store.single(c))
            for (i in 0..2) {
                val slot = slots.getOrNull(i)
                v.setViewVisibility(cellIds[i], if (slot == null) View.GONE else View.VISIBLE)
                if (slot == null) continue
                val level = levelOf[slot] ?: -1
                v.setTextViewText(textIds[i], if (level >= 0) "$level%" else "—")
                v.setContentDescription(cellIds[i], "${slot.replaceFirstChar { it.uppercase() }} ${if (level >= 0) "$level percent" else "unknown"}")
                v.setImageViewBitmap(ringIds[i], ring(c, level, Profiles.BATTERY_SLOTS.indexOf(slot), Profiles.image(c, profile, slot)))
            }
            val flags = PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            v.setOnClickPendingIntent(R.id.widget_root, PendingIntent.getActivity(c, id + 1000, Intent(c, MainActivity::class.java), flags))
            m.updateAppWidget(id, v)
        }

        private fun isSingle(c: Context, p: Profile?): Boolean {
            val map = p?.battery?.map ?: return Store.single(c) >= 0 && Store.left(c) < 0 && Store.right(c) < 0
            return "single" in map && "left" !in map && "right" !in map
        }

        /** Same ring as the app: grey track, green arc (red under 20%), and the device's own image
         *  (from its profile) in the middle, or a drawn glyph when the profile has none. */
        private fun ring(c: Context, level: Int, kind: Int, image: Bitmap?): Bitmap {
            val d = c.resources.displayMetrics.density
            val px = (34 * d).toInt()
            val b = Bitmap.createBitmap(px, px, Bitmap.Config.ARGB_8888)
            val cv = Canvas(b)
            val stroke = px * 0.09f
            val r = px / 2f - stroke / 2f
            val p = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE; strokeWidth = stroke; color = Color.argb(70, 142, 142, 147)
            }
            cv.drawCircle(px / 2f, px / 2f, r, p)
            if (level > 0) {
                p.strokeCap = Paint.Cap.ROUND
                p.color = if (level < 20) Color.rgb(255, 59, 48) else Color.rgb(52, 199, 89)
                cv.drawArc(RectF(px / 2f - r, px / 2f - r, px / 2f + r, px / 2f + r), -90f, 3.6f * level.coerceAtMost(100), false, p)
            }
            if (image != null) {
                // Fit the product image inside the ring, keeping its aspect ratio.
                val box = px * 0.6f
                val scale = minOf(box / image.width, box / image.height)
                val w = image.width * scale; val h = image.height * scale
                val dst = RectF(px / 2f - w / 2f, px / 2f - h / 2f, px / 2f + w / 2f, px / 2f + h / 2f)
                val ip = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG).apply { if (level < 0) alpha = 110 }
                cv.drawBitmap(image, null, dst, ip)
            } else {
                glyph(cv, kind.coerceIn(0, 2), px * 0.54f, px / 2f, if (level < 0) Color.argb(140, 142, 142, 147) else Color.rgb(142, 142, 147))
            }
            return b
        }

        private fun glyph(cv: Canvas, kind: Int, size: Float, center: Float, color: Int) {
            val u = size / 24f
            cv.save()
            cv.translate(center - size / 2f, center - size / 2f)
            cv.scale(u, u)
            val p = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                this.color = color; style = Paint.Style.STROKE; strokeWidth = 1.8f; strokeCap = Paint.Cap.ROUND
            }
            if (kind == 2) {
                cv.drawRoundRect(RectF(3.5f, 7f, 20.5f, 18.5f), 5.5f, 5.5f, p)
                p.strokeWidth = 1.4f
                cv.drawLine(4f, 11f, 20f, 11f, p)
            } else {
                cv.translate(if (kind == 0) 11f else 13f, 12f)
                if (kind == 1) cv.scale(-1f, 1f)
                cv.drawCircle(0f, -4f, 4.2f, p)
                p.strokeWidth = 3.4f
                cv.drawLine(2.6f, -1.2f, 2.6f, 7.2f, p)
            }
            cv.restore()
        }
    }

    override fun onUpdate(c: Context, m: AppWidgetManager, ids: IntArray) {
        for (id in ids) update(c, m, id)
    }
}
