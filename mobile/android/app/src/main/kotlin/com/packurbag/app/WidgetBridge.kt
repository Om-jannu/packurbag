package com.packurbag.app

import android.app.Activity
import android.content.Context
import android.content.Intent
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/**
 * The link between the app and the trip widget ([TripWidgetProvider]).
 *
 * Dart sends only a trip title (cut to 40 characters) and two day numbers; they
 * are saved in the `pkb_trip_widget` preferences file, which the widget reads.
 * Nothing else about the trip or the user reaches it. The widget's two buttons
 * start MainActivity with [ACTION_ADD_EXPENSE] or [ACTION_OPEN_LOST_PHONE];
 * this class hands that request to Dart once. Both only open a screen of the
 * signed-in app. The SOS handling in MainActivity is separate and unchanged.
 */
class WidgetBridge(private val activity: Activity) {
    private var channel: MethodChannel? = null

    fun register(messenger: BinaryMessenger) {
        val channel = MethodChannel(messenger, CHANNEL)
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "update" -> {
                    val title = call.argument<String>("title")
                    val start = call.argument<Number>("startEpochDay")?.toLong()
                    val end = call.argument<Number>("endEpochDay")?.toLong()
                    if (title == null || start == null || end == null) {
                        result.error("bad_args", "title and day numbers are required", null)
                    } else {
                        update(title, start, end)
                        result.success(null)
                    }
                }
                "clear" -> {
                    clear()
                    result.success(null)
                }
                "getInitialAction" -> result.success(consumeAction(activity.intent))
                else -> result.notImplemented()
            }
        }
        this.channel = channel
    }

    /** Forwards a widget button press that arrives while the app is running. */
    fun onNewIntent(intent: Intent?) {
        val action = consumeAction(intent) ?: return
        channel?.invokeMethod("widgetAction", action)
    }

    private fun update(title: String, start: Long, end: Long) {
        activity.getSharedPreferences(TripWidgetProvider.PREFS, Context.MODE_PRIVATE).edit()
            .putString(TripWidgetProvider.KEY_TITLE, title.take(40))
            .putLong(TripWidgetProvider.KEY_START, start)
            .putLong(TripWidgetProvider.KEY_END, end)
            .putBoolean(TripWidgetProvider.KEY_SIGNED_IN, true)
            .apply()
        TripWidgetProvider.refresh(activity)
    }

    /** Signed out: forget the trip, keep the widget showing "Open Packurbag". */
    private fun clear() {
        activity.getSharedPreferences(TripWidgetProvider.PREFS, Context.MODE_PRIVATE).edit()
            .remove(TripWidgetProvider.KEY_TITLE)
            .remove(TripWidgetProvider.KEY_START)
            .remove(TripWidgetProvider.KEY_END)
            .putBoolean(TripWidgetProvider.KEY_SIGNED_IN, false)
            .apply()
        TripWidgetProvider.refresh(activity)
    }

    /** Returns "add_expense" or "lost_phone" once, then clears the action so a
     *  rotation or recreation does not open the screen again. */
    private fun consumeAction(intent: Intent?): String? {
        val name = when (intent?.action) {
            ACTION_ADD_EXPENSE -> "add_expense"
            ACTION_OPEN_LOST_PHONE -> "lost_phone"
            else -> return null
        }
        intent.action = null
        return name
    }

    companion object {
        const val CHANNEL = "com.packurbag.app/widget"
        const val ACTION_ADD_EXPENSE = "com.packurbag.app.ADD_EXPENSE"
        const val ACTION_OPEN_LOST_PHONE = "com.packurbag.app.OPEN_LOST_PHONE"
    }
}
