package com.packurbag.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.widget.RemoteViews
import java.util.TimeZone

/**
 * Home-screen widget "Trip countdown": days until the next trip and an
 * "Add expense" button. The app writes only the trip title and two day numbers
 * (see [WidgetBridge]); the text is worked out here from the phone's own date,
 * so the number is right every day even when the app is closed.
 * The user adds the widget from Android; the app never does it for them.
 *
 * Two layouts: compact (2x1 up to about 4x1) and large (from 250x110 dp, about
 * 4x2). Android 12+ picks one by the size the launcher gives the widget; older
 * versions pick by the size in the widget options.
 */
class TripWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        updateWidgets(context, appWidgetManager, appWidgetIds)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        // Android 12+ switches layouts by itself; older versions need a redraw.
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            updateWidgets(context, appWidgetManager, intArrayOf(appWidgetId))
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

    /** What the widget shows: a big line, a small line and the trip name. */
    data class Content(val title: String, val big: String, val label: String)

    companion object {
        const val PREFS = "pkb_trip_widget"
        const val KEY_TITLE = "title"
        const val KEY_START = "startEpochDay"
        const val KEY_END = "endEpochDay"
        const val KEY_SIGNED_IN = "signedIn"
        private const val DAY_MS = 86_400_000L

        /** Smallest size, in dp, at which each layout is used (about 2x1 and 4x2 cells). */
        private val COMPACT_SIZE = SizeF(110f, 40f)
        private val LARGE_SIZE = SizeF(250f, 110f)

        /** Redraws every placed widget from the saved data. */
        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(ComponentName(context, TripWidgetProvider::class.java))
            if (ids.isEmpty()) return
            updateWidgets(context, manager, ids)
        }

        private fun updateWidgets(context: Context, manager: AppWidgetManager, ids: IntArray) {
            val content = readContent(context)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                // One responsive RemoteViews for every size.
                val views = RemoteViews(
                    mapOf(
                        COMPACT_SIZE to buildCompact(context, content),
                        LARGE_SIZE to buildLarge(context, content)
                    )
                )
                manager.updateAppWidget(ids, views)
            } else {
                for (id in ids) {
                    val options = manager.getAppWidgetOptions(id)
                    val width = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 0)
                    val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
                    val large = width >= LARGE_SIZE.width && height >= LARGE_SIZE.height
                    manager.updateAppWidget(
                        id,
                        if (large) buildLarge(context, content) else buildCompact(context, content)
                    )
                }
            }
        }

        /** Today as a day number since 1970-01-01 on this phone's calendar. */
        fun localEpochDay(): Long {
            val now = System.currentTimeMillis()
            return Math.floorDiv(now + TimeZone.getDefault().getOffset(now), DAY_MS)
        }

        /**
         * The big line and the small line under it: "12" / "days to go", "1" /
         * "day to go", "Today" / "Your trip starts", "Day 3" / "of 9 days" or,
         * when the trip is over, null. [start] and [end] are day numbers; [end]
         * is the last day of the trip.
         */
        fun describe(start: Long, end: Long, today: Long): Pair<String, String>? {
            if (end < start || today > end) return null
            if (today == start) return Pair("Today", "Your trip starts")
            if (today > start) return Pair("Day ${today - start + 1}", "of ${end - start + 1} days")
            val daysAway = start - today
            return if (daysAway == 1L) Pair("1", "day to go") else Pair("$daysAway", "days to go")
        }

        private fun readContent(context: Context): Content {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            if (!prefs.getBoolean(KEY_SIGNED_IN, false)) {
                return Content("Packurbag", "Open", "Packurbag to see your trip")
            }
            val empty = Content("Packurbag", "Add a trip", "Tap to plan your next one")
            if (!prefs.contains(KEY_START) || !prefs.contains(KEY_END)) return empty
            val start = prefs.getLong(KEY_START, 0L)
            val end = prefs.getLong(KEY_END, 0L)
            val line = describe(start, end, localEpochDay()) ?: return empty
            val title = prefs.getString(KEY_TITLE, null)?.take(40) ?: "Packurbag"
            return Content(title, line.first, line.second)
        }

        private fun describeForAccessibility(content: Content): String =
            "${content.title}. ${content.big} ${content.label}. Opens Packurbag."

        private fun buildLarge(context: Context, content: Content): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.trip_widget_large)
            views.setTextViewText(R.id.trip_title, content.title)
            views.setTextViewText(R.id.trip_days, content.big)
            views.setTextViewText(R.id.trip_label, content.label)
            views.setContentDescription(android.R.id.background, describeForAccessibility(content))
            views.setOnClickPendingIntent(
                android.R.id.background, activity(context, 20, Intent.ACTION_MAIN)
            )
            views.setOnClickPendingIntent(
                R.id.trip_add, activity(context, 21, WidgetBridge.ACTION_ADD_EXPENSE)
            )
            return views
        }

        private fun buildCompact(context: Context, content: Content): RemoteViews {
            val views = RemoteViews(context.packageName, R.layout.trip_widget_compact)
            views.setTextViewText(R.id.trip_c_days, content.big)
            views.setTextViewText(R.id.trip_c_label, content.label)
            views.setContentDescription(android.R.id.background, describeForAccessibility(content))
            views.setOnClickPendingIntent(
                android.R.id.background, activity(context, 20, Intent.ACTION_MAIN)
            )
            views.setOnClickPendingIntent(
                R.id.trip_c_add, activity(context, 21, WidgetBridge.ACTION_ADD_EXPENSE)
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
