package com.example.expense_tracker

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * The "this month" home-screen widget. It never goes online and holds no
 * sign-in: the app hands it ready-made text through [register] and clears it
 * on sign-out. Its buttons only open the app (see [ACTION_ADD], [ACTION_SCAN]).
 */
class SummaryWidget : AppWidgetProvider() {
    override fun onUpdate(context: Context, manager: AppWidgetManager, ids: IntArray) {
        for (id in ids) manager.updateAppWidget(id, views(context))
    }

    companion object {
        const val ACTION_ADD = "com.keeptang.widget.ADD"
        const val ACTION_SCAN = "com.keeptang.widget.SCAN"
        private const val PREFS = "keeptang_widget"
        private val TEXT_KEYS = listOf(
            "title", "month", "expenseLabel", "expense", "incomeLabel", "income",
            "balanceLabel", "balance", "add", "scan", "updated", "empty",
        )

        /** The button tapped to open the app, waiting for the app to ask. */
        private var pendingAction: String? = null
        private var pendingAt = 0L

        fun register(context: Context, messenger: BinaryMessenger): MethodChannel {
            val channel = MethodChannel(messenger, "keeptang/home_widget")
            channel.setMethodCallHandler { call, result ->
                when (call.method) {
                    "update" -> {
                        save(context, call.arguments as Map<*, *>, hasData = true)
                        refreshAll(context)
                        result.success(null)
                    }
                    "clear" -> {
                        save(context, call.arguments as? Map<*, *> ?: emptyMap<String, String>(), hasData = false)
                        refreshAll(context)
                        result.success(null)
                    }
                    "takeAction" -> result.success(takeAction())
                    else -> result.notImplemented()
                }
            }
            return channel
        }

        /** Remembers a widget button from the intent that opened the app. */
        fun noteLaunch(intent: Intent?) {
            val name = when (intent?.action) {
                ACTION_ADD -> "add"
                ACTION_SCAN -> "scan"
                else -> return
            }
            pendingAction = name
            pendingAt = System.currentTimeMillis()
            // Handled once: rotating the screen must not open it again.
            intent.action = Intent.ACTION_MAIN
        }

        private fun takeAction(): String? {
            val name = pendingAction
            pendingAction = null
            // A tap from long ago (say, before signing in) is not acted on.
            return if (name != null && System.currentTimeMillis() - pendingAt < 120_000) name else null
        }

        private fun save(context: Context, data: Map<*, *>, hasData: Boolean) {
            val edit = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().clear()
            for (key in TEXT_KEYS) {
                val value = data[key]
                if (value is String) edit.putString(key, value)
            }
            edit.putBoolean("hasData", hasData).apply()
        }

        private fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, SummaryWidget::class.java))
            for (id in ids) manager.updateAppWidget(id, views(context))
        }

        private fun open(context: Context, action: String, code: Int): PendingIntent {
            val intent = Intent(context, MainActivity::class.java)
                .setAction(action)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            return PendingIntent.getActivity(
                context, code, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        private fun views(context: Context): RemoteViews {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            fun text(key: String, fallback: Int) = prefs.getString(key, null) ?: context.getString(fallback)
            val v = RemoteViews(context.packageName, R.layout.widget_summary)
            val hasData = prefs.getBoolean("hasData", false)
            v.setTextViewText(R.id.widget_title, text("title", R.string.widget_title))
            v.setViewVisibility(R.id.widget_numbers, if (hasData) View.VISIBLE else View.GONE)
            v.setViewVisibility(R.id.widget_empty, if (hasData) View.GONE else View.VISIBLE)
            v.setTextViewText(R.id.widget_empty, text("empty", R.string.widget_empty))
            if (hasData) {
                v.setTextViewText(R.id.widget_month, prefs.getString("month", ""))
                v.setTextViewText(R.id.widget_balance_label, prefs.getString("balanceLabel", ""))
                v.setTextViewText(R.id.widget_balance, prefs.getString("balance", ""))
                v.setTextViewText(R.id.widget_expense_label, prefs.getString("expenseLabel", ""))
                v.setTextViewText(R.id.widget_expense, prefs.getString("expense", ""))
                v.setTextViewText(R.id.widget_income_label, prefs.getString("incomeLabel", ""))
                v.setTextViewText(R.id.widget_income, prefs.getString("income", ""))
                v.setTextViewText(R.id.widget_updated, prefs.getString("updated", ""))
            } else {
                v.setTextViewText(R.id.widget_month, "")
                v.setTextViewText(R.id.widget_updated, "")
            }
            v.setTextViewText(R.id.widget_add_text, text("add", R.string.widget_add))
            v.setTextViewText(R.id.widget_scan_text, text("scan", R.string.widget_scan))
            v.setOnClickPendingIntent(R.id.widget_root, open(context, Intent.ACTION_MAIN, 0))
            v.setOnClickPendingIntent(R.id.widget_add, open(context, ACTION_ADD, 1))
            v.setOnClickPendingIntent(R.id.widget_scan, open(context, ACTION_SCAN, 2))
            return v
        }
    }
}
