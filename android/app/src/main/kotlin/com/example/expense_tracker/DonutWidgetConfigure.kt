package com.example.expense_tracker

import android.app.Activity
import android.app.AlertDialog
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.content.res.Configuration
import android.os.Bundle

/**
 * Asks which account a new ring widget shows: all accounts, then every
 * account in the order arranged in the app, down to "unspecified". Also
 * opens when the widget is long-pressed and reconfigured. Leaving without a
 * choice does not add the widget.
 */
class DonutWidgetConfigure : Activity() {
    private var widgetId = AppWidgetManager.INVALID_APPWIDGET_ID

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setResult(RESULT_CANCELED)
        widgetId = intent?.extras?.getInt(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID,
        ) ?: AppWidgetManager.INVALID_APPWIDGET_ID
        // Started by another app, or with a widget that is not ours: nothing.
        val ours = AppWidgetManager.getInstance(this)
            .getAppWidgetIds(ComponentName(this, DonutWidget::class.java))
        if (widgetId == AppWidgetManager.INVALID_APPWIDGET_ID || widgetId !in ours) {
            finish()
            return
        }

        // The accounts the app last sent; before it has run (or after
        // sign-out) only "all accounts" is known.
        val ids = mutableListOf(DonutWidget.ALL)
        val names = mutableListOf(getString(R.string.widget_all))
        DonutWidget.data(this)?.optJSONArray("accounts")?.let { list ->
            ids.clear()
            names.clear()
            for (i in 0 until list.length()) {
                val a = list.getJSONObject(i)
                ids.add(a.optString("id"))
                names.add(a.optString("name"))
            }
        }
        val current = DonutWidget.prefs(this).getString(DonutWidget.accountKey(widgetId), DonutWidget.ALL)
        val checked = ids.indexOf(current).coerceAtLeast(0)

        val night = (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
            Configuration.UI_MODE_NIGHT_YES
        val theme = if (night) android.R.style.Theme_DeviceDefault_Dialog_Alert
        else android.R.style.Theme_DeviceDefault_Light_Dialog_Alert
        AlertDialog.Builder(this, theme)
            .setTitle(DonutWidget.word(this, "pick", R.string.widget_pick))
            .setSingleChoiceItems(names.toTypedArray(), checked) { dialog, which ->
                choose(ids[which])
                dialog.dismiss()
            }
            .setOnCancelListener { finish() }
            .show()
    }

    private fun choose(account: String) {
        DonutWidget.prefs(this).edit().putString(DonutWidget.accountKey(widgetId), account).apply()
        AppWidgetManager.getInstance(this)
            .updateAppWidget(widgetId, DonutWidget.views(this, widgetId))
        setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId))
        finish()
    }
}
