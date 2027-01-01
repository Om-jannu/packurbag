package com.packurbag.app

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.os.Build

/**
 * Receives the PackageInstaller session result for an in-app update.
 *
 * Not exported: only the PendingIntent that [ApkInstaller] created for its
 * own session reaches it. When Android needs the user to confirm, it sends
 * STATUS_PENDING_USER_ACTION with the confirmation screen; this starts it.
 * Any other status is passed to Dart as a number and a short code. The raw
 * system message is neither forwarded nor logged.
 */
class InstallResultReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val status = intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)
        if (status == PackageInstaller.STATUS_PENDING_USER_ACTION) {
            val confirm = confirmationIntent(intent) ?: return
            context.startActivity(confirm.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
            return
        }
        val session = intent.getIntExtra(PackageInstaller.EXTRA_SESSION_ID, -1)
        // A leftover session abandoned by a new install must not answer for it.
        if (currentSession != -1 && session != -1 && session != currentSession) return
        // Kept so Dart can ask for it if it was not listening when this came.
        last = status to codeFor(status)
        listener?.invoke(status, codeFor(status))
    }

    @Suppress("DEPRECATION")
    private fun confirmationIntent(intent: Intent): Intent? =
        if (Build.VERSION.SDK_INT >= 33) {
            intent.getParcelableExtra(Intent.EXTRA_INTENT, Intent::class.java)
        } else {
            intent.getParcelableExtra(Intent.EXTRA_INTENT)
        }

    companion object {
        /** Set by [ApkInstaller.register]; null while no activity is alive. */
        @Volatile
        var listener: ((status: Int, code: String) -> Unit)? = null

        /** Session of the install in progress; -1 when none was started. */
        @Volatile
        var currentSession: Int = -1

        /** Latest final status of [currentSession], null until one arrives. */
        @Volatile
        var last: Pair<Int, String>? = null

        fun codeFor(status: Int): String = when (status) {
            PackageInstaller.STATUS_SUCCESS -> "success"
            PackageInstaller.STATUS_FAILURE_ABORTED -> "cancelled"
            PackageInstaller.STATUS_FAILURE_STORAGE -> "storage"
            PackageInstaller.STATUS_FAILURE_BLOCKED -> "blocked"
            PackageInstaller.STATUS_FAILURE_CONFLICT -> "conflict"
            PackageInstaller.STATUS_FAILURE_INCOMPATIBLE -> "incompatible"
            PackageInstaller.STATUS_FAILURE_INVALID -> "invalid"
            else -> "failed"
        }
    }
}
