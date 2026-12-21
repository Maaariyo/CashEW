package com.budget.tracker_app

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import java.time.LocalDate
import java.time.ZoneId
import java.time.format.TextStyle
import java.time.temporal.ChronoUnit
import java.util.Locale

// Home screen widgets added in Cashew - Wise: Quick add, Today, Trip and
// Friends. The app saves what they show (lib/widgets/util/spendingWidgets.dart)
// and the theme colours; tapping opens the matching page.
object WidgetKit {
    fun prefs(context: Context): SharedPreferences =
        context.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)

    private fun color(prefs: SharedPreferences, key: String, fallback: String): Int = try {
        Color.parseColor(prefs.getString(key, null) ?: fallback)
    } catch (e: Exception) {
        Color.parseColor(fallback)
    }

    fun text(prefs: SharedPreferences) = color(prefs, "widgetColorText", "#1C1B1F")
    fun primary(prefs: SharedPreferences) = color(prefs, "widgetColorPrimary", "#6750A4")

    fun string(prefs: SharedPreferences, key: String, fallback: String = ""): String =
        try { prefs.getString(key, null) ?: fallback } catch (e: Exception) { fallback }

    fun int(prefs: SharedPreferences, key: String): Int = try {
        prefs.getInt(key, 0)
    } catch (e: Exception) {
        try { prefs.getLong(key, 0L).toInt() } catch (e: Exception) { 0 }
    }

    fun bool(prefs: SharedPreferences, key: String): Boolean =
        try { prefs.getBoolean(key, false) } catch (e: Exception) { false }

    // The rounded background in the theme colour and opacity
    fun background(views: RemoteViews, prefs: SharedPreferences) {
        views.setInt(R.id.widget_background, "setColorFilter", color(prefs, "widgetColorBackground", "#F3EDF7"))
        try {
            views.setInt(R.id.widget_background, "setImageAlpha", Integer.parseInt(prefs.getString("widgetAlpha", null) ?: "255"))
        } catch (e: Exception) {
        }
    }

    // A soft tinted chip behind buttons
    fun chip(views: RemoteViews, id: Int, prefs: SharedPreferences) {
        views.setInt(id, "setColorFilter", primary(prefs))
        views.setInt(id, "setImageAlpha", 40)
    }

    fun textColor(views: RemoteViews, prefs: SharedPreferences, vararg ids: Int) {
        val c = text(prefs)
        ids.forEach { views.setTextColor(it, c) }
    }

    fun open(context: Context, payload: String): PendingIntent =
        HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse(payload))

    fun today(): LocalDate = LocalDate.now()

    // Redraws the widget just after midnight, so "today" starts at zero even
    // when the app isn't opened. A non-waking alarm: it runs when the phone
    // is next awake
    const val MIDNIGHT = "com.budget.tracker_app.WIDGET_MIDNIGHT"

    // The widgets placed now (not those placed when the alarm was set)
    fun currentIds(context: Context, provider: Class<*>): IntArray =
        AppWidgetManager.getInstance(context).getAppWidgetIds(ComponentName(context, provider))

    fun refreshAfterMidnight(context: Context, provider: Class<*>, requestCode: Int) {
        val ids = currentIds(context, provider)
        val intent = Intent(context, provider).setAction(MIDNIGHT)
        val pending = PendingIntent.getBroadcast(
            context, requestCode, intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        val alarms = context.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        if (ids.isEmpty()) {
            alarms.cancel(pending)
            return
        }
        val next = today().plusDays(1).atStartOfDay(ZoneId.systemDefault()).toInstant().toEpochMilli() + 60_000
        // Within 15 minutes after (a plain set() may wait hours)
        alarms.setWindow(AlarmManager.RTC, next, 15 * 60_000L, pending)
    }

    // A rounded progress bar drawn as a picture, in the theme's colours
    fun bar(context: Context, widthDp: Int, fraction: Float, fg: Int, bg: Int): Bitmap {
        val density = context.resources.displayMetrics.density
        val w = (widthDp.coerceAtLeast(100) * density).toInt()
        val h = (8 * density).toInt().coerceAtLeast(4)
        val bitmap = Bitmap.createBitmap(w, h, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        val r = h / 2f
        paint.color = bg
        canvas.drawRoundRect(RectF(0f, 0f, w.toFloat(), h.toFloat()), r, r, paint)
        if (fraction > 0f) {
            paint.color = fg
            canvas.drawRoundRect(RectF(0f, 0f, maxOf(h.toFloat(), w * fraction.coerceAtMost(1f)), h.toFloat()), r, r, paint)
        }
        return bitmap
    }

    fun withAlpha(color: Int, alpha: Int) = Color.argb(alpha, Color.red(color), Color.green(color), Color.blue(color))
}

// Quick add: an expense, an income, Quick Add (type "250 taxi") and the
// captured payments to review
class QuickAddWidgetProvider : HomeWidgetProvider() {
    // Placed or resized: drawn again (launchers send the size when placing)
    override fun onAppWidgetOptionsChanged(context: Context, appWidgetManager: AppWidgetManager, appWidgetId: Int, newOptions: Bundle) {
        onUpdate(context, appWidgetManager, intArrayOf(appWidgetId), WidgetKit.prefs(context))
    }

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        appWidgetIds.forEach { id ->
            val views = RemoteViews(context.packageName, R.layout.quick_add_widget_layout)
            WidgetKit.background(views, widgetData)
            val buttons = listOf(
                Triple(R.id.qa_button_0, R.id.qa_chip_0, "addExpenseWidget"),
                Triple(R.id.qa_button_1, R.id.qa_chip_1, "addIncomeWidget"),
                Triple(R.id.qa_button_2, R.id.qa_chip_2, "quickAddWidget"),
                Triple(R.id.qa_button_3, R.id.qa_chip_3, "capturedWidget"),
            )
            buttons.forEach { (button, chip, payload) ->
                WidgetKit.chip(views, chip, widgetData)
                views.setOnClickPendingIntent(button, WidgetKit.open(context, payload))
            }
            listOf(R.id.qa_icon_0, R.id.qa_icon_1, R.id.qa_icon_2, R.id.qa_icon_3).forEach {
                views.setInt(it, "setColorFilter", WidgetKit.primary(widgetData))
            }
            WidgetKit.textColor(views, widgetData, R.id.qa_label_0, R.id.qa_label_1, R.id.qa_label_2, R.id.qa_label_3)
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}

// Today's spending. 4x1: today's total; taller: also this week, this month
// and today's latest transactions
class TodayWidgetProvider : HomeWidgetProvider() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == WidgetKit.MIDNIGHT) {
            onUpdate(context, AppWidgetManager.getInstance(context), WidgetKit.currentIds(context, TodayWidgetProvider::class.java), WidgetKit.prefs(context))
            return
        }
        super.onReceive(context, intent)
    }

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        appWidgetIds.forEach { id -> appWidgetManager.updateAppWidget(id, views(context, appWidgetManager, id, widgetData)) }
        WidgetKit.refreshAfterMidnight(context, TodayWidgetProvider::class.java, 7301)
    }

    override fun onAppWidgetOptionsChanged(context: Context, appWidgetManager: AppWidgetManager, appWidgetId: Int, newOptions: Bundle) {
        appWidgetManager.updateAppWidget(appWidgetId, views(context, appWidgetManager, appWidgetId, WidgetKit.prefs(context)))
    }

    private fun views(context: Context, manager: AppWidgetManager, id: Int, prefs: SharedPreferences): RemoteViews {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            return RemoteViews(
                mapOf(
                    SizeF(160f, 40f) to build(context, prefs, 0),
                    SizeF(160f, 100f) to build(context, prefs, 2),
                    SizeF(160f, 200f) to build(context, prefs, 3),
                )
            )
        }
        val height = manager.getAppWidgetOptions(id).getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 0)
        return build(context, prefs, if (height >= 200) 3 else if (height >= 100) 2 else 0)
    }

    // rows: 0 for the one-row widget, else how many of today's latest fit
    private fun build(context: Context, prefs: SharedPreferences, rows: Int): RemoteViews {
        val large = rows > 0
        val views = RemoteViews(context.packageName, if (large) R.layout.today_widget_large else R.layout.today_widget_small)
        WidgetKit.background(views, prefs)
        val today = WidgetKit.today()
        // Saved on another day: today starts at zero
        val sameDay = WidgetKit.string(prefs, "today_day") == today.toString()
        val zero = WidgetKit.string(prefs, "today_zero", "0")
        views.setTextViewText(R.id.today_amount, if (sameDay) WidgetKit.string(prefs, "today_spent", zero) else zero)
        views.setTextViewText(
            R.id.today_detail,
            if (sameDay) WidgetKit.string(prefs, "today_detail", "Nothing spent yet today") else "Nothing spent yet today"
        )
        views.setTextColor(R.id.today_label, WidgetKit.primary(prefs))
        WidgetKit.textColor(views, prefs, R.id.today_amount, R.id.today_detail)
        WidgetKit.chip(views, R.id.today_add_chip, prefs)
        views.setInt(R.id.today_add_icon, "setColorFilter", WidgetKit.primary(prefs))
        views.setOnClickPendingIntent(R.id.widget_container, WidgetKit.open(context, "todayWidget"))
        views.setOnClickPendingIntent(R.id.today_add, WidgetKit.open(context, "addExpenseWidget"))
        if (large) {
            val weekStart = try { LocalDate.parse(WidgetKit.string(prefs, "today_week_start")) } catch (e: Exception) { null }
            val sameWeek = weekStart != null && !today.isBefore(weekStart) && today.isBefore(weekStart.plusDays(7))
            val sameMonth = WidgetKit.string(prefs, "today_month_key") == today.toString().substring(0, 7)
            views.setTextViewText(R.id.today_week_amount, if (sameWeek) WidgetKit.string(prefs, "today_week", zero) else zero)
            views.setTextViewText(R.id.today_month_amount, if (sameMonth) WidgetKit.string(prefs, "today_month", zero) else zero)
            views.setTextViewText(
                R.id.today_month_label,
                if (sameMonth) WidgetKit.string(prefs, "today_month_label", "This month")
                else today.month.getDisplayName(TextStyle.FULL, Locale.getDefault())
            )
            WidgetKit.textColor(views, prefs, R.id.today_week_label, R.id.today_week_amount, R.id.today_month_label, R.id.today_month_amount)
            val count = if (sameDay) minOf(WidgetKit.int(prefs, "today_items"), rows) else 0
            val rows = listOf(
                Triple(R.id.today_item_0, R.id.today_item_0_title, R.id.today_item_0_amount),
                Triple(R.id.today_item_1, R.id.today_item_1_title, R.id.today_item_1_amount),
                Triple(R.id.today_item_2, R.id.today_item_2_title, R.id.today_item_2_amount),
            )
            rows.forEachIndexed { i, (row, title, amount) ->
                if (i < count) {
                    views.setViewVisibility(row, View.VISIBLE)
                    views.setTextViewText(title, WidgetKit.string(prefs, "today_item_${i}_title"))
                    views.setTextViewText(amount, WidgetKit.string(prefs, "today_item_${i}_amount"))
                    WidgetKit.textColor(views, prefs, title, amount)
                } else {
                    views.setViewVisibility(row, View.GONE)
                }
            }
        }
        return views
    }
}

// The active Trek & Travel trip: spent, left of the budget, the day
class TripWidgetProvider : HomeWidgetProvider() {
    override fun onReceive(context: Context, intent: Intent) {
        if (intent.action == WidgetKit.MIDNIGHT) {
            onUpdate(context, AppWidgetManager.getInstance(context), WidgetKit.currentIds(context, TripWidgetProvider::class.java), WidgetKit.prefs(context))
            return
        }
        super.onReceive(context, intent)
    }

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        appWidgetIds.forEach { id -> appWidgetManager.updateAppWidget(id, build(context, appWidgetManager, id, widgetData)) }
        WidgetKit.refreshAfterMidnight(context, TripWidgetProvider::class.java, 7302)
    }

    override fun onAppWidgetOptionsChanged(context: Context, appWidgetManager: AppWidgetManager, appWidgetId: Int, newOptions: Bundle) {
        appWidgetManager.updateAppWidget(appWidgetId, build(context, appWidgetManager, appWidgetId, WidgetKit.prefs(context)))
    }

    private fun build(context: Context, manager: AppWidgetManager, id: Int, prefs: SharedPreferences): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.trip_widget_layout)
        WidgetKit.background(views, prefs)
        val today = WidgetKit.today()
        val end = try { LocalDate.parse(WidgetKit.string(prefs, "trip_end_day")) } catch (e: Exception) { null }
        val active = WidgetKit.bool(prefs, "trip_active") && end != null && !today.isAfter(end)
        val primary = WidgetKit.primary(prefs)
        views.setInt(R.id.trip_icon, "setColorFilter", primary)
        views.setTextColor(R.id.trip_name, primary)
        WidgetKit.textColor(views, prefs, R.id.trip_spent, R.id.trip_left, R.id.trip_days)
        val width = manager.getAppWidgetOptions(id).getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, 280) - 44
        if (active) {
            views.setTextViewText(R.id.trip_name, WidgetKit.string(prefs, "trip_name", "Trip"))
            views.setTextViewText(R.id.trip_spent, WidgetKit.string(prefs, "trip_spent") + " spent")
            views.setTextViewText(R.id.trip_left, WidgetKit.string(prefs, "trip_left"))
            // The day is worked out here, so it's right after midnight too
            val start = try { LocalDate.parse(WidgetKit.string(prefs, "trip_start_day")) } catch (e: Exception) { null }
            val days = WidgetKit.int(prefs, "trip_days_total").coerceAtLeast(1)
            val day = if (start == null) 1 else (ChronoUnit.DAYS.between(start, today) + 1).toInt().coerceIn(1, days)
            val perDay = if (WidgetKit.string(prefs, "trip_saved_day") == today.toString()) WidgetKit.string(prefs, "trip_per_day") else ""
            views.setTextViewText(R.id.trip_days, "Day $day of $days" + if (perDay != "") " • $perDay a day left" else "")
            views.setViewVisibility(R.id.trip_bar, View.VISIBLE)
            views.setViewVisibility(R.id.trip_days, View.VISIBLE)
            val progress = WidgetKit.int(prefs, "trip_progress") / 100f
            val over = WidgetKit.bool(prefs, "trip_over")
            val fg = if (over) Color.parseColor("#C0392B") else primary
            views.setImageViewBitmap(R.id.trip_bar, WidgetKit.bar(context, width, progress, fg, WidgetKit.withAlpha(primary, 50)))
        } else {
            views.setTextViewText(R.id.trip_name, "Trek & Travel")
            views.setTextViewText(R.id.trip_spent, "No active trip")
            views.setTextViewText(R.id.trip_left, "Tap to plan one")
            views.setViewVisibility(R.id.trip_bar, View.GONE)
            views.setViewVisibility(R.id.trip_days, View.GONE)
        }
        views.setOnClickPendingIntent(R.id.widget_container, WidgetKit.open(context, "tripWidget"))
        return views
    }
}

// Friends: what you're owed and what you owe
class FriendsWidgetProvider : HomeWidgetProvider() {
    // Placed or resized: drawn again (launchers send the size when placing)
    override fun onAppWidgetOptionsChanged(context: Context, appWidgetManager: AppWidgetManager, appWidgetId: Int, newOptions: Bundle) {
        onUpdate(context, appWidgetManager, intArrayOf(appWidgetId), WidgetKit.prefs(context))
    }

    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        appWidgetIds.forEach { id ->
            val views = RemoteViews(context.packageName, R.layout.friends_widget_layout)
            WidgetKit.background(views, widgetData)
            val zero = WidgetKit.string(widgetData, "today_zero", "0")
            views.setTextViewText(R.id.friends_owed_amount, WidgetKit.string(widgetData, "friends_owed", zero))
            views.setTextViewText(R.id.friends_owe_amount, WidgetKit.string(widgetData, "friends_owe", zero))
            views.setTextViewText(R.id.friends_detail, WidgetKit.string(widgetData, "friends_detail", "Add friends to split expenses"))
            val primary = WidgetKit.primary(widgetData)
            views.setInt(R.id.friends_icon, "setColorFilter", primary)
            views.setTextColor(R.id.friends_owed_amount, primary)
            WidgetKit.textColor(views, widgetData, R.id.friends_owed_label, R.id.friends_owe_label, R.id.friends_owe_amount, R.id.friends_detail)
            views.setOnClickPendingIntent(R.id.widget_container, WidgetKit.open(context, "friendsWidget"))
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
