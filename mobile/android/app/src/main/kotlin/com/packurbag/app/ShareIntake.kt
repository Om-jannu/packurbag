package com.packurbag.app

import android.content.Context
import android.content.Intent
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Handler
import android.os.Looper
import java.io.File
import java.util.concurrent.Executors

/**
 * Receives an image shared to Packurbag (Share -> Packurbag) and copies it to
 * the app's cache so Dart can read it.
 *
 * The activity is exported, so any app can send it an intent. Because of that:
 * only content:// Uris are read (a file:// Uri could point at the app's own
 * private files), the copy is capped at [MAX_BYTES], and the result must
 * decode as an image or it is deleted. The intent's action and stream are
 * cleared afterwards so a rotation or recreation does not import it again.
 */
object ShareIntake {
    private const val MAX_BYTES = 15L * 1024 * 1024
    private const val DIR = "shared_in"
    private const val MAX_AGE_MS = 24L * 60 * 60 * 1000

    private val executor = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    /**
     * If [intent] is an image share, copies it in the background and calls
     * [onReady] on the main thread with the file path (or null if it was
     * rejected). Returns false, without calling [onReady], for any other intent.
     */
    fun handle(context: Context, intent: Intent?, onReady: (String?) -> Unit): Boolean {
        if (intent == null || intent.action != Intent.ACTION_SEND) return false
        val type = intent.type ?: return false
        if (!type.startsWith("image/")) return false

        @Suppress("DEPRECATION")
        val uri: Uri? = intent.getParcelableExtra(Intent.EXTRA_STREAM)
        // Clear it now so the same share is never imported twice.
        intent.action = null
        intent.removeExtra(Intent.EXTRA_STREAM)

        val app = context.applicationContext
        executor.execute {
            val path = try {
                copy(app, uri)
            } catch (_: Exception) {
                null
            }
            main.post { onReady(path) }
        }
        return true
    }

    private fun copy(context: Context, uri: Uri?): String? {
        if (uri == null || uri.scheme != "content") return null
        val dir = File(context.cacheDir, DIR)
        if (!dir.exists() && !dir.mkdirs()) return null
        sweep(dir)

        val out = File(dir, "share-${System.currentTimeMillis()}.img")
        var ok = false
        try {
            context.contentResolver.openInputStream(uri)?.use { input ->
                out.outputStream().use { output ->
                    val buffer = ByteArray(16 * 1024)
                    var total = 0L
                    while (true) {
                        val read = input.read(buffer)
                        if (read < 0) break
                        total += read
                        if (total > MAX_BYTES) return null
                        output.write(buffer, 0, read)
                    }
                }
            } ?: return null

            val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
            BitmapFactory.decodeFile(out.absolutePath, bounds)
            ok = bounds.outWidth > 0 && bounds.outHeight > 0
            return if (ok) out.absolutePath else null
        } finally {
            if (!ok) out.delete()
        }
    }

    /** Removes copies older than a day (the user abandoned them). */
    private fun sweep(dir: File) {
        val cutoff = System.currentTimeMillis() - MAX_AGE_MS
        dir.listFiles()?.forEach { if (it.lastModified() < cutoff) it.delete() }
    }
}
