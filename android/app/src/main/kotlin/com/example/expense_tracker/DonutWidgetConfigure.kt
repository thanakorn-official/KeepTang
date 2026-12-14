package com.example.expense_tracker

import android.app.Activity
import android.app.AlertDialog
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.content.res.Configuration
import android.graphics.Typeface
import android.os.Bundle
import android.view.ContextThemeWrapper
import android.widget.LinearLayout
import android.widget.RadioButton
import android.widget.RadioGroup
import android.widget.ScrollView
import android.widget.SeekBar
import android.widget.TextView

/**
 * The settings of one ring widget: which account (all accounts, then every
 * account in the order arranged in the app, down to "unspecified"), which
 * period (day, month or year), a light or dark background and how solid it
 * is. Also opens when the widget is long-pressed and reconfigured. Leaving
 * without saving does not add the widget.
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
        val saved = DonutWidget.prefs(this)
        val current = saved.getString(DonutWidget.accountKey(widgetId), DonutWidget.ALL)

        val night = (resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) ==
            Configuration.UI_MODE_NIGHT_YES
        val theme = if (night) android.R.style.Theme_DeviceDefault_Dialog_Alert
        else android.R.style.Theme_DeviceDefault_Light_Dialog_Alert
        val themed = ContextThemeWrapper(this, theme)
        val gap = (resources.displayMetrics.density * 16).toInt()

        fun word(key: String, fallback: Int) = DonutWidget.word(this, key, fallback)
        val form = LinearLayout(themed).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(gap + gap / 2, gap / 2, gap + gap / 2, 0)
        }
        fun heading(text: String) = form.addView(TextView(themed).apply {
            this.text = text
            setTypeface(typeface, Typeface.BOLD)
            setPadding(0, gap, 0, 0)
        })
        fun choices(labels: List<String>, checked: Int, row: Boolean) = RadioGroup(themed).apply {
            orientation = if (row) RadioGroup.HORIZONTAL else RadioGroup.VERTICAL
            labels.forEachIndexed { i, label ->
                addView(RadioButton(themed).apply {
                    id = i + 1
                    text = label
                    setPadding(0, 0, gap, 0)
                })
            }
            check(checked + 1)
            form.addView(this)
        }

        val account = choices(names, ids.indexOf(current).coerceAtLeast(0), row = false)
        val periods = listOf("d", "m", "y")
        heading(word("pickPeriod", R.string.widget_period))
        val period = choices(
            listOf(
                word("periodDay", R.string.widget_day),
                word("periodMonth", R.string.widget_month),
                word("periodYear", R.string.widget_year),
            ),
            periods.indexOf(saved.getString(DonutWidget.periodKey(widgetId), "m")).coerceAtLeast(0),
            row = true,
        )
        heading(word("pickTheme", R.string.widget_background))
        val background = choices(
            listOf(word("light", R.string.widget_light), word("dark", R.string.widget_dark)),
            if (saved.getBoolean(DonutWidget.lightKey(widgetId), false)) 0 else 1,
            row = true,
        )
        val opacityTitle = word("opacity", R.string.widget_opacity)
        val start = saved.getInt(DonutWidget.opacityKey(widgetId), 0).coerceIn(0, 100)
        val opacityText = TextView(themed).apply {
            text = "$opacityTitle $start%"
            setPadding(0, gap, 0, gap / 2)
        }
        val opacity = SeekBar(themed).apply {
            max = 100
            progress = start
            setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
                override fun onProgressChanged(bar: SeekBar, value: Int, user: Boolean) {
                    opacityText.text = "$opacityTitle $value%"
                }
                override fun onStartTrackingTouch(bar: SeekBar) {}
                override fun onStopTrackingTouch(bar: SeekBar) {}
            })
        }
        form.addView(opacityText)
        form.addView(opacity)

        AlertDialog.Builder(this, theme)
            .setTitle(word("pick", R.string.widget_pick))
            .setView(ScrollView(themed).apply { addView(form) })
            .setPositiveButton(word("save", R.string.widget_save)) { _, _ ->
                saved.edit()
                    .putString(DonutWidget.accountKey(widgetId), ids[account.checkedRadioButtonId - 1])
                    .putString(DonutWidget.periodKey(widgetId), periods[period.checkedRadioButtonId - 1])
                    .putBoolean(DonutWidget.lightKey(widgetId), background.checkedRadioButtonId == 1)
                    .putInt(DonutWidget.opacityKey(widgetId), opacity.progress)
                    .apply()
                done()
            }
            .setNegativeButton(word("cancel", R.string.widget_cancel)) { _, _ -> finish() }
            .setOnCancelListener { finish() }
            .show()
    }

    private fun done() {
        AppWidgetManager.getInstance(this)
            .updateAppWidget(widgetId, DonutWidget.views(this, widgetId))
        setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId))
        finish()
    }
}
