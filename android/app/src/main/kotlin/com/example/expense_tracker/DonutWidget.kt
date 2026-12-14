package com.example.expense_tracker

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.text.SpannableString
import android.text.Spanned
import android.text.style.ForegroundColorSpan
import android.widget.RemoteViews
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

/**
 * The 2x2 home-screen ring, like the main page's: one account per widget,
 * chosen in [DonutWidgetConfigure] when it is added. It never goes online and
 * holds no sign-in: the app hands it ready-made text and shares of the ring
 * through [register], and clears it on sign-out. A tap opens the app on that
 * account.
 */
class DonutWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) manager.updateAppWidget(id, views(context, id))
    }

    override fun onDeleted(context: Context, ids: IntArray) {
        val edit = prefs(context).edit()
        for (id in ids) {
            edit.remove(accountKey(id)).remove(periodKey(id)).remove(lightKey(id)).remove(opacityKey(id))
        }
        edit.apply()
    }

    companion object {
        const val ACTION_OPEN = "com.keeptang.widget.OPEN_ACCOUNT"
        const val EXTRA_ACCOUNT = "account"
        const val ALL = "__all__"
        private const val PREFS = "keeptang_widget"
        private const val DATA = "data"

        /** The account of the widget tapped to open the app. */
        private var pendingAction: String? = null
        private var pendingAt = 0L

        fun prefs(context: Context) = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        fun accountKey(widgetId: Int) = "account_$widgetId"
        fun periodKey(widgetId: Int) = "period_$widgetId"
        fun lightKey(widgetId: Int) = "light_$widgetId"
        fun opacityKey(widgetId: Int) = "opacity_$widgetId"

        /** Below this a light background is too faint for dark text. */
        private const val LIGHT_TEXT_FROM = 40

        /** What one widget was set to show. */
        data class Settings(
            val account: String,
            val period: String,
            val light: Boolean,
            val opacity: Int,
        )

        fun settings(context: Context, widgetId: Int): Settings {
            val p = prefs(context)
            return Settings(
                p.getString(accountKey(widgetId), ALL) ?: ALL,
                p.getString(periodKey(widgetId), "m") ?: "m",
                p.getBoolean(lightKey(widgetId), false),
                p.getInt(opacityKey(widgetId), 0).coerceIn(0, 100),
            )
        }

        /** This day's, week's (its Monday), month's or year's key, as the app writes them. */
        private fun today(period: String): String {
            val pattern = when (period) { "d", "w" -> "yyyy-MM-dd"; "y" -> "yyyy"; else -> "yyyy-MM" }
            val day = Calendar.getInstance()
            if (period == "w") {
                day.add(Calendar.DAY_OF_MONTH, -((day.get(Calendar.DAY_OF_WEEK) + 5) % 7))
            }
            return SimpleDateFormat(pattern, Locale.US).format(day.time)
        }

        /** What the app last sent (JSON), or null before it ran / after sign-out. */
        fun data(context: Context): JSONObject? =
            prefs(context).getString(DATA, null)?.let {
                try { JSONObject(it) } catch (e: Exception) { null }
            }

        fun register(context: Context, messenger: BinaryMessenger): MethodChannel {
            val channel = MethodChannel(messenger, "keeptang/home_widget")
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "update" -> {
                        prefs(context).edit().putString(DATA, call.arguments as String).apply()
                        refreshAll(context)
                        result.success(null)
                    }
                    "clear" -> {
                        // Only the words stay: no figures, no account names.
                        prefs(context).edit()
                            .putString("words", call.arguments as? String)
                            .remove(DATA)
                            .apply()
                        refreshAll(context)
                        result.success(null)
                    }
                    "takeAction" -> result.success(takeAction())
                    else -> result.notImplemented()
                }
            }
            return channel
        }

        /** Remembers which widget opened the app, for the app to ask. */
        fun noteLaunch(intent: Intent?) {
            if (intent?.action != ACTION_OPEN) return
            val account = intent.getStringExtra(EXTRA_ACCOUNT) ?: ALL
            pendingAction = "account:$account"
            pendingAt = System.currentTimeMillis()
            // Handled once: rotating the screen must not switch again.
            intent.action = Intent.ACTION_MAIN
        }

        private fun takeAction(): String? {
            val name = pendingAction
            pendingAction = null
            // A tap from long ago (say, before signing in) is not acted on.
            return if (name != null && System.currentTimeMillis() - pendingAt < 120_000) name else null
        }

        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, DonutWidget::class.java))
            for (id in ids) manager.updateAppWidget(id, views(context, id))
        }

        /** Words sent by the app (its language), or the built-in Thai ones. */
        fun word(context: Context, key: String, fallback: Int): String {
            data(context)?.optString(key)?.takeIf { it.isNotEmpty() }?.let { return it }
            prefs(context).getString("words", null)?.let {
                try {
                    JSONObject(it).optString(key).takeIf { s -> s.isNotEmpty() }?.let { s -> return s }
                } catch (e: Exception) {}
            }
            return context.getString(fallback)
        }

        /** [shown] is what to draw: the saved settings, or a preview of new ones. */
        fun views(
            context: Context,
            widgetId: Int,
            shown: Settings = settings(context, widgetId),
        ): RemoteViews {
            val (chosen, period, light, opacity) = shown
            val darkText = light && opacity >= LIGHT_TEXT_FROM
            val v = RemoteViews(
                context.packageName,
                if (darkText) R.layout.widget_donut_light else R.layout.widget_donut,
            )
            v.setInt(
                R.id.widget_bg, "setColorFilter",
                context.getColor(if (light) R.color.widget_bg_light else R.color.widget_bg_dark),
            )
            v.setInt(R.id.widget_bg, "setImageAlpha", opacity * 255 / 100)
            val data = data(context)
            val accounts = data?.optJSONArray("accounts")
            var account: JSONObject? = null
            if (accounts != null) {
                for (i in 0 until accounts.length()) {
                    val a = accounts.getJSONObject(i)
                    if (a.optString("id") == chosen) account = a
                }
                // Renamed or removed since: show all accounts.
                if (account == null && accounts.length() > 0) account = accounts.getJSONObject(0)
            }
            val track = context.getColor(
                if (darkText) R.color.widget_track_dark else R.color.widget_track,
            )
            if (account == null) {
                v.setTextViewText(R.id.widget_name, word(context, "title", R.string.widget_title))
                v.setTextViewText(R.id.widget_balance, "")
                v.setTextViewText(R.id.widget_label, word(context, "empty", R.string.widget_empty))
                v.setImageViewBitmap(R.id.widget_ring, ring(emptyList(), track, null))
            } else {
                val color = account.optLong("color", 0xFF0A84FF).toInt()
                val name = account.optString("name")
                val dotted = SpannableString("● $name")
                dotted.setSpan(ForegroundColorSpan(color), 0, 1, Spanned.SPAN_EXCLUSIVE_EXCLUSIVE)
                v.setTextViewText(R.id.widget_name, dotted)
                v.setTextViewText(R.id.widget_balance, account.optString("balance"))
                // A day, month or year that has passed since the app last
                // ran: nothing in this one yet, as far as the widget knows.
                val current = data?.optJSONObject("periodKeys")?.optString(period) == today(period)
                val balanceLabel = data?.optString("balanceLabel") ?: ""
                val periodLabel =
                    if (current) data?.optJSONObject("periodLabels")?.optString(period) ?: "" else ""
                v.setTextViewText(
                    R.id.widget_label,
                    if (periodLabel.isEmpty()) balanceLabel else "$balanceLabel\n$periodLabel",
                )
                val slices = mutableListOf<Pair<Float, Int>>()
                val raw = if (current) account.optJSONObject("slices")?.optJSONArray(period) else null
                if (raw != null) {
                    for (i in 0 until raw.length()) {
                        val s = raw.getJSONArray(i)
                        slices.add(s.getDouble(0).toFloat() to s.getLong(1).toInt())
                    }
                }
                // Nothing in this period: the ring in the account's colour, faded,
                // as on the main page.
                val emptyTint = if (account.optString("id") == ALL) null else color
                v.setImageViewBitmap(R.id.widget_ring, ring(slices, track, emptyTint))
            }
            val open = Intent(context, MainActivity::class.java)
                .setAction(ACTION_OPEN)
                .putExtra(EXTRA_ACCOUNT, account?.optString("id") ?: ALL)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            v.setOnClickPendingIntent(
                R.id.widget_root,
                PendingIntent.getActivity(
                    context, widgetId, open,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                ),
            )
            return v
        }

        /** The ring as a picture: RemoteViews cannot draw arcs themselves. */
        private fun ring(slices: List<Pair<Float, Int>>, track: Int, emptyTint: Int?): Bitmap {
            val size = 360
            val stroke = size * 0.15f
            val bitmap = Bitmap.createBitmap(size, size, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            val inset = stroke / 2 + 2
            val box = RectF(inset, inset, size - inset, size - inset)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                style = Paint.Style.STROKE
                strokeWidth = stroke
            }
            if (slices.isEmpty()) {
                paint.color = emptyTint?.let { (it and 0x00FFFFFF) or (0x59 shl 24) } ?: track
                canvas.drawArc(box, 0f, 360f, false, paint)
                return bitmap
            }
            val gap = if (slices.size > 1) 2f else 0f
            var start = -90f
            for ((share, color) in slices) {
                val sweep = share * 360f
                paint.color = color
                canvas.drawArc(box, start + gap / 2, (sweep - gap).coerceAtLeast(0.6f), false, paint)
                start += sweep
            }
            return bitmap
        }
    }
}
