package com.packurbag.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.widget.RemoteViews

/**
 * Home-screen widget "SOS shortcut": a red button that opens the SOS screen in
 * the app, where the countdown can be cancelled by sliding. It places no call
 * and sends no message by itself. From a locked phone Android asks for the
 * unlock first, as it does for any app.
 *
 * Two layouts: compact (one row) and large (from 110x90 dp, a round badge with
 * a caption). Android 12+ picks by size, older versions by the widget options.
 */
class SosWidgetProvider : AppWidgetProvider() {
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
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            updateWidgets(context, appWidgetManager, intArrayOf(appWidgetId))
        }
    }

    private companion object {
        val COMPACT_SIZE = SizeF(110f, 40f)
        val LARGE_SIZE = SizeF(110f, 100f)

        fun updateWidgets(context: Context, manager: AppWidgetManager, ids: IntArray) {
            val pending = pendingIntent(context)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val views = RemoteViews(
                    mapOf(
                        COMPACT_SIZE to build(context, R.layout.sos_widget_compact, pending),
                        LARGE_SIZE to build(context, R.layout.sos_widget_large, pending)
                    )
                )
                manager.updateAppWidget(ids, views)
            } else {
                for (id in ids) {
                    val options = manager.getAppWidgetOptions(id)
                    val height = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 0)
                    val layout = if (height >= LARGE_SIZE.height) {
                        R.layout.sos_widget_large
                    } else {
                        R.layout.sos_widget_compact
                    }
                    manager.updateAppWidget(id, build(context, layout, pending))
                }
            }
        }

        fun build(context: Context, layout: Int, pending: PendingIntent): RemoteViews {
            val views = RemoteViews(context.packageName, layout)
            views.setOnClickPendingIntent(android.R.id.background, pending)
            return views
        }

        fun pendingIntent(context: Context): PendingIntent {
            val intent = Intent(context, MainActivity::class.java)
                .setAction(MainActivity.ACTION_OPEN_SOS)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            return PendingIntent.getActivity(
                context, 1, intent,
                PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
            )
        }
    }
}
