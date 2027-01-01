package com.packurbag.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews
import java.util.TimeZone

/**
 * Home-screen widget: days until the next trip, an "Add expense" button and a
 * small lost-phone button. The app writes only the trip title and two day
 * numbers (see [WidgetBridge]); the text is worked out here from the phone's
 * own date, so the number is right every day even when the app is closed.
 * The user adds the widget from Android; the app never does it for them.
 */
class TripWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        val views = buildViews(context)
        for (id in appWidgetIds) {
            appWidgetManager.updateAppWidget(id, views)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        // A new day or a changed time zone changes the day count.
        if (intent.action == Intent.ACTION_DATE_CHANGED ||
            intent.action == Intent.ACTION_TIMEZONE_CHANGED
        ) {
            refresh(context)
        }
    }

    companion object {
        const val PREFS = "pkb_trip_widget"
        const val KEY_TITLE = "title"
        const val KEY_START = "startEpochDay"
        const val KEY_END = "endEpochDay"
        const val KEY_SIGNED_IN = "signedIn"
        private const val DAY_MS = 86_400_000L

        /** Redraws every placed widget from the saved data. */
        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, TripWidgetProvider::class.java))
            if (ids.isEmpty()) return
            manager.updateAppWidget(ids, buildViews(context))
        }

        /** Today as a day number since 1970-01-01 on this phone's calendar. */
        fun localEpochDay(): Long {
            val now = System.currentTimeMillis()
            return Math.floorDiv(now + TimeZone.getDefault().getOffset(now), DAY_MS)
        }

        /**
         * The main line: "12 days to go", "Tomorrow", "Today", "Day 3 of 9" or
         * "No upcoming trip". [start] and [end] are day numbers; [end] is the
         * last day of the trip.
         */
        fun describe(start: Long, end: Long, today: Long): String {
            if (end < start || today > end) return "No upcoming trip"
            if (today == start) return "Today"
            if (today > start) return "Day ${today - start + 1} of ${end - start + 1}"
            val daysAway = start - today
            return if (daysAway == 1L) "Tomorrow" else "$daysAway days to go"
        }

        private fun buildViews(context: Context): RemoteViews {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val views = RemoteViews(context.packageName, R.layout.trip_widget)
            val signedIn = prefs.getBoolean(KEY_SIGNED_IN, false)
            val hasTrip = prefs.contains(KEY_START) && prefs.contains(KEY_END)
            val title: String
            val main: String
            if (!signedIn) {
                title = "Packurbag"
                main = "Open Packurbag"
            } else if (!hasTrip) {
                title = "Packurbag"
                main = "No upcoming trip"
            } else {
                val start = prefs.getLong(KEY_START, 0L)
                val end = prefs.getLong(KEY_END, 0L)
                main = describe(start, end, localEpochDay())
                title = if (main == "No upcoming trip") "Packurbag"
                else prefs.getString(KEY_TITLE, null)?.take(40) ?: "Packurbag"
            }
            views.setTextViewText(R.id.trip_widget_title, title)
            views.setTextViewText(R.id.trip_widget_days, main)
            // Tapping the text opens the app; the two buttons open a screen.
            views.setOnClickPendingIntent(
                R.id.trip_widget_root, activity(context, 20, Intent.ACTION_MAIN)
            )
            views.setOnClickPendingIntent(
                R.id.trip_widget_add, activity(context, 21, WidgetBridge.ACTION_ADD_EXPENSE)
            )
            views.setOnClickPendingIntent(
                R.id.trip_widget_lost, activity(context, 22, WidgetBridge.ACTION_OPEN_LOST_PHONE)
            )
            return views
        }

        private fun activity(context: Context, requestCode: Int, action: String): PendingIntent {
            val intent = Intent(context, MainActivity::class.java)
                .setAction(action)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            return PendingIntent.getActivity(
                context, requestCode, intent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
        }
    }
}
