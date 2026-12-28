package com.packurbag.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

/**
 * Home-screen widget with one button that opens the SOS screen in the app.
 * It places no call and sends no message. From a locked phone Android asks
 * for the unlock first, as it does for any app.
 */
class SosWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        val intent = Intent(context, MainActivity::class.java)
            .setAction(MainActivity.ACTION_OPEN_SOS)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        val pending = PendingIntent.getActivity(
            context, 1, intent,
            PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
        )
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.sos_widget)
            views.setOnClickPendingIntent(R.id.sos_widget_button, pending)
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
