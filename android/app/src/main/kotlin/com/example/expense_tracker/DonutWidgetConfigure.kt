package com.example.expense_tracker

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.Color
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.widget.FrameLayout
import android.widget.RadioButton
import android.widget.RadioGroup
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
    private var refresh: () -> Unit = {}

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

        setContentView(R.layout.widget_configure)
        fun word(key: String, fallback: Int) = DonutWidget.word(this, key, fallback)
        fun label(id: Int, key: String, fallback: Int) {
            findViewById<TextView>(id).text = word(key, fallback)
        }
        label(R.id.config_title, "settings", R.string.widget_settings)
        label(R.id.config_account_heading, "account", R.string.widget_account)
        label(R.id.config_period_heading, "pickPeriod", R.string.widget_period)
        label(R.id.period_day, "periodDay", R.string.widget_day)
        label(R.id.period_week, "periodWeek", R.string.widget_week)
        label(R.id.period_month, "periodMonth", R.string.widget_month)
        label(R.id.period_year, "periodYear", R.string.widget_year)
        label(R.id.config_background_heading, "pickTheme", R.string.widget_background)
        label(R.id.theme_light, "light", R.string.widget_light)
        label(R.id.theme_dark, "dark", R.string.widget_dark)
        label(R.id.config_opacity_heading, "opacity", R.string.widget_opacity)
        label(R.id.config_save, "save", R.string.widget_save)
        label(R.id.config_cancel, "cancel", R.string.widget_cancel)

        // The accounts the app last sent; before it has run (or after
        // sign-out) only "all accounts" is known.
        val ids = mutableListOf(DonutWidget.ALL)
        val names = mutableListOf(getString(R.string.widget_all))
        val colors = mutableListOf(getColor(R.color.config_accent))
        DonutWidget.data(this)?.optJSONArray("accounts")?.let { list ->
            ids.clear()
            names.clear()
            colors.clear()
            for (i in 0 until list.length()) {
                val a = list.getJSONObject(i)
                ids.add(a.optString("id"))
                names.add(a.optString("name"))
                colors.add(a.optLong("color", 0xFF0A84FF).toInt())
            }
        }

        val saved = DonutWidget.settings(this, widgetId)
        val account = findViewById<RadioGroup>(R.id.config_accounts)
        names.forEachIndexed { i, name ->
            val row = layoutInflater.inflate(R.layout.widget_configure_account, account, false) as RadioButton
            row.id = FIRST_ACCOUNT + i
            row.text = name
            row.buttonTintList = ColorStateList.valueOf(colors[i] or Color.BLACK)
            account.addView(row)
        }
        account.check(FIRST_ACCOUNT + ids.indexOf(saved.account).coerceAtLeast(0))

        val periods = mapOf(
            R.id.period_day to "d",
            R.id.period_week to "w",
            R.id.period_month to "m",
            R.id.period_year to "y",
        )
        val period = findViewById<RadioGroup>(R.id.config_period)
        period.check(periods.entries.firstOrNull { it.value == saved.period }?.key ?: R.id.period_month)
        val background = findViewById<RadioGroup>(R.id.config_background)
        background.check(if (saved.light) R.id.theme_light else R.id.theme_dark)
        val opacity = findViewById<SeekBar>(R.id.config_opacity)
        opacity.progress = saved.opacity

        fun chosen() = DonutWidget.Companion.Settings(
            ids[(account.checkedRadioButtonId - FIRST_ACCOUNT).coerceIn(0, ids.size - 1)],
            periods[period.checkedRadioButtonId] ?: "m",
            background.checkedRadioButtonId == R.id.theme_light,
            opacity.progress,
        )

        // The real widget, drawn with what is chosen right now.
        val preview = findViewById<FrameLayout>(R.id.config_preview)
        refresh = {
            findViewById<TextView>(R.id.config_opacity_value).text = "${opacity.progress}%"
            preview.removeAllViews()
            val view = DonutWidget.views(this, widgetId, chosen()).apply(applicationContext, preview)
            preview.addView(view, ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
            untouchable(view)
        }
        for (group in listOf(account, period, background)) {
            group.setOnCheckedChangeListener { _, _ -> refresh() }
        }
        opacity.setOnSeekBarChangeListener(object : SeekBar.OnSeekBarChangeListener {
            override fun onProgressChanged(bar: SeekBar, value: Int, user: Boolean) = refresh()
            override fun onStartTrackingTouch(bar: SeekBar) {}
            override fun onStopTrackingTouch(bar: SeekBar) {}
        })
        refresh()

        findViewById<View>(R.id.config_cancel).setOnClickListener { finish() }
        findViewById<View>(R.id.config_save).setOnClickListener {
            val s = chosen()
            DonutWidget.prefs(this).edit()
                .putString(DonutWidget.accountKey(widgetId), s.account)
                .putString(DonutWidget.periodKey(widgetId), s.period)
                .putBoolean(DonutWidget.lightKey(widgetId), s.light)
                .putInt(DonutWidget.opacityKey(widgetId), s.opacity)
                .apply()
            done()
        }
    }

    // After a rotation the choices come back without their listeners firing.
    override fun onPostCreate(savedInstanceState: Bundle?) {
        super.onPostCreate(savedInstanceState)
        refresh()
    }

    /** A tap on the preview must not open the app. */
    private fun untouchable(view: View) {
        view.setOnClickListener(null)
        view.isClickable = false
        if (view is ViewGroup) for (i in 0 until view.childCount) untouchable(view.getChildAt(i))
    }

    private fun done() {
        AppWidgetManager.getInstance(this)
            .updateAppWidget(widgetId, DonutWidget.views(this, widgetId))
        setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId))
        finish()
    }

    private companion object {
        const val FIRST_ACCOUNT = 1000
    }
}
