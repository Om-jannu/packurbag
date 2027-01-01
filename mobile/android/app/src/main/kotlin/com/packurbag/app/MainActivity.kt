package com.packurbag.app

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Passes "open the SOS screen" requests from the Quick Settings tile and the
 * home-screen widget to Dart. The request only navigates: the SOS screen's own
 * 10-second countdown (with slide to cancel) still runs, exactly as when the
 * user taps the in-app button.
 *
 * This activity is exported (it is the launcher), so any app can send it the
 * OPEN_SOS action. The worst result is the SOS screen opening with its
 * countdown and cancel slider, the same as the user tapping the button. The
 * activity deliberately does not use showWhenLocked or turnScreenOn, so on a
 * locked phone Android makes the user unlock before anything is shown.
 */
class MainActivity : FlutterActivity() {
    private var launchChannel: MethodChannel? = null
    private var shareChannel: MethodChannel? = null
    private var widgetBridge: WidgetBridge? = null

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        val channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, LAUNCH_CHANNEL)
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialAction" -> result.success(consumeSosAction())
                else -> result.notImplemented()
            }
        }
        launchChannel = channel

        // Images shared to the app (UPI screenshot to expense). Separate from
        // the launch channel above, which is left as it was.
        val share = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_CHANNEL)
        share.setMethodCallHandler { call, result ->
            when (call.method) {
                "getInitialSharedImage" -> {
                    val started = ShareIntake.handle(this, intent) { path -> result.success(path) }
                    if (!started) result.success(null)
                }
                else -> result.notImplemented()
            }
        }
        shareChannel = share
        // Trip widget data and its button presses. Also its own channel.
        val widget = WidgetBridge(this)
        widget.register(flutterEngine.dartExecutor.binaryMessenger)
        widgetBridge = widget
        // In-app update install. Checks the file and hands it to Android's
        // installer; Android always asks the user to confirm.
        ApkInstaller(this).register(flutterEngine.dartExecutor.binaryMessenger)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (consumeSosAction() != null) {
            launchChannel?.invokeMethod("openSos", null)
        }
        ShareIntake.handle(this, intent) { path ->
            if (path != null) shareChannel?.invokeMethod("sharedImage", path)
        }
        widgetBridge?.onNewIntent(intent)
    }

    /** Returns "sos" once for an OPEN_SOS launch, then clears the action so a
     *  rotation or recreation does not open the screen again. */
    private fun consumeSosAction(): String? {
        if (intent?.action != ACTION_OPEN_SOS) return null
        intent.action = null
        return "sos"
    }

    companion object {
        const val ACTION_OPEN_SOS = "com.packurbag.app.OPEN_SOS"
        const val LAUNCH_CHANNEL = "com.packurbag.app/launch"
        const val SHARE_CHANNEL = "com.packurbag.app/share"
    }
}
