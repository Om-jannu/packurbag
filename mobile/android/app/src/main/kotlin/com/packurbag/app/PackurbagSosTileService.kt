package com.packurbag.app

import android.app.PendingIntent
import android.content.Intent
import android.os.Build
import android.util.Log
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService

/**
 * Quick Settings tile that opens the SOS screen in the app.
 *
 * The tile never places a call or sends a message: it has no phone or SMS
 * code at all. It only starts the app with the OPEN_SOS action, and the SOS
 * screen's 10-second countdown with slide to cancel runs from there.
 *
 * While the phone is locked (isLocked is true for a secure lock and for a
 * swipe-only lock) the tile asks the user to unlock first (unlockAndRun) and
 * starts the app only after that, so the tile cannot open the app over the
 * keyguard by itself. MainActivity deliberately has no showWhenLocked.
 */
class PackurbagSosTileService : TileService() {

    override fun onStartListening() {
        super.onStartListening()
        val tile = qsTile ?: return
        tile.state = Tile.STATE_INACTIVE
        tile.label = "SOS"
        if (Build.VERSION.SDK_INT >= 29) {
            tile.subtitle = "Opens countdown"
        }
        tile.updateTile()
    }

    override fun onClick() {
        super.onClick()
        val intent = Intent(this, MainActivity::class.java)
            .setAction(MainActivity.ACTION_OPEN_SOS)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        val launch = {
            try {
                startApp(intent)
            } catch (e: RuntimeException) {
                Log.w(TAG, "Could not open the SOS screen from the tile", e)
            }
        }
        if (isLocked) {
            unlockAndRun { launch() }
        } else {
            launch()
        }
    }

    private fun startApp(intent: Intent) {
        if (Build.VERSION.SDK_INT >= 34) {
            startActivityAndCollapse(
                PendingIntent.getActivity(
                    this, 0, intent,
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                )
            )
        } else {
            @Suppress("DEPRECATION")
            startActivityAndCollapse(intent)
        }
    }

    private companion object {
        const val TAG = "PackurbagSosTile"
    }
}
