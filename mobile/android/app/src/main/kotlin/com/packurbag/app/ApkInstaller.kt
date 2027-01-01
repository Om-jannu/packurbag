package com.packurbag.app

import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageInstaller
import android.content.pm.PackageManager
import android.content.pm.Signature
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.security.MessageDigest
import java.util.concurrent.Executors

/**
 * Installs an update APK that Dart downloaded into `cacheDir/updates/`.
 *
 * Nothing here downloads anything or installs without the user: Android
 * always shows its own confirmation. The channel is the only way in, so every
 * check below runs here, in native code, on the file that is about to be
 * installed, and every unexpected value fails closed (refuses).
 *
 * Checks, in order ([verify], run again inside [install] with no gap):
 *  1. the file is inside `cacheDir/updates/` (the channel cannot be used to
 *     install an arbitrary file) and is at most [MAX_BYTES];
 *  2. its SHA-256 equals the one GitHub published, when Dart passes one;
 *  3. Android can read it as a package named like this app, with a higher
 *     version code than the installed one;
 *  4. it is signed by exactly the same certificates as the installed app.
 *
 * No reflection and no meta-data lookups are used, so R8 needs no extra rules
 * for this class. The receiver is a manifest component.
 */
class ApkInstaller(private val context: Context) {
    private val executor = Executors.newSingleThreadExecutor()
    private val main = Handler(Looper.getMainLooper())

    fun register(messenger: BinaryMessenger) {
        val channel = MethodChannel(messenger, CHANNEL)
        channel.setMethodCallHandler { call, result -> handle(call, result) }
        // Install results come from InstallResultReceiver, outside any call.
        InstallResultReceiver.listener = { status, code ->
            main.post { channel.invokeMethod("installStatus", mapOf("status" to status, "code" to code)) }
        }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "canInstall" -> result.success(context.packageManager.canRequestPackageInstalls())
            "openInstallSettings" -> {
                // The system page where the user allows this app once.
                val intent = Intent(
                    Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                    Uri.parse("package:${context.packageName}"),
                ).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                try {
                    context.startActivity(intent)
                    result.success(true)
                } catch (_: Exception) {
                    result.success(false)
                }
            }
            "lastInstallStatus" -> {
                val last = InstallResultReceiver.last
                result.success(last?.let { mapOf("status" to it.first, "code" to it.second) })
            }
            "verify", "install" -> {
                val path = call.argument<String>("path")
                val sha256 = call.argument<String>("sha256")
                if (path == null) {
                    result.success(mapOf("ok" to false, "code" to "unreadable"))
                    return
                }
                val install = call.method == "install"
                executor.execute {
                    val outcome = try {
                        val code = verify(path, sha256)
                        if (code != "ok") code else if (install) startInstall(path) else "ok"
                    } catch (_: Exception) {
                        if (install) "install_error" else "unreadable"
                    }
                    main.post { result.success(mapOf("ok" to (outcome == "ok"), "code" to outcome)) }
                }
            }
            else -> result.notImplemented()
        }
    }

    /** Returns "ok" or the first failed check. Never throws for a bad file. */
    private fun verify(path: String, expectedSha256: String?): String {
        val file = File(path)
        val updatesDir = File(context.cacheDir, DIR)
        if (!isInside(updatesDir.canonicalPath, file.canonicalPath)) return "not_in_cache"
        if (!file.isFile) return "unreadable"
        if (file.length() <= 0L || file.length() > MAX_BYTES) return "too_large"

        // Fail closed: a missing or empty expected hash is a mismatch.
        if (expectedSha256.isNullOrEmpty() || !hexEquals(sha256Of(file), expectedSha256)) {
            return "digest_mismatch"
        }

        val pm = context.packageManager
        val archive = archiveInfo(pm, file.absolutePath) ?: return "unreadable"
        if (archive.packageName != context.packageName) return "wrong_package"

        val installed = installedInfo(pm) ?: return "unreadable"
        if (versionCodeOf(archive) <= versionCodeOf(installed)) return "not_newer"

        val archiveSigners = signerDigests(archive)
        val installedSigners = signerDigests(installed)
        if (!sameSigners(archiveSigners, installedSigners)) return "signature_mismatch"
        return "ok"
    }

    /** Writes the APK into a PackageInstaller session and commits it. Android
     *  then asks the user to confirm (see [InstallResultReceiver]). */
    private fun startInstall(path: String): String {
        val file = File(path)
        val installer = context.packageManager.packageInstaller
        // A leftover session from an earlier attempt would hold the old file.
        for (stale in installer.mySessions) {
            try {
                installer.abandonSession(stale.sessionId)
            } catch (_: Exception) {
            }
        }
        val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL)
        params.setAppPackageName(context.packageName)
        params.setSize(file.length())
        val sessionId = installer.createSession(params)
        InstallResultReceiver.last = null
        InstallResultReceiver.currentSession = sessionId
        val session = installer.openSession(sessionId)
        try {
            session.openWrite("base.apk", 0, file.length()).use { out ->
                file.inputStream().use { it.copyTo(out, 64 * 1024) }
                session.fsync(out)
            }
            // Explicit component: only our own receiver gets the status.
            val intent = Intent(context, InstallResultReceiver::class.java)
                .setComponent(ComponentName(context, InstallResultReceiver::class.java))
            // The platform adds status extras, so the PendingIntent must be mutable.
            val pending = PendingIntent.getBroadcast(
                context, sessionId, intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE,
            )
            session.commit(pending.intentSender)
        } catch (e: Exception) {
            session.abandon()
            throw e
        } finally {
            session.close()
        }
        return "ok"
    }

    @Suppress("DEPRECATION")
    private fun archiveInfo(pm: PackageManager, path: String): PackageInfo? =
        if (Build.VERSION.SDK_INT >= 28) {
            pm.getPackageArchiveInfo(path, PackageManager.GET_SIGNING_CERTIFICATES)
        } else {
            pm.getPackageArchiveInfo(path, PackageManager.GET_SIGNATURES)
        }

    @Suppress("DEPRECATION")
    private fun installedInfo(pm: PackageManager): PackageInfo? =
        try {
            if (Build.VERSION.SDK_INT >= 28) {
                pm.getPackageInfo(context.packageName, PackageManager.GET_SIGNING_CERTIFICATES)
            } else {
                pm.getPackageInfo(context.packageName, PackageManager.GET_SIGNATURES)
            }
        } catch (_: PackageManager.NameNotFoundException) {
            null
        }

    @Suppress("DEPRECATION")
    private fun versionCodeOf(info: PackageInfo): Long =
        if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()

    /** SHA-256 (lower-case hex) of each current signer certificate. Empty when
     *  the signers cannot be read, which [sameSigners] treats as a mismatch. */
    @Suppress("DEPRECATION")
    private fun signerDigests(info: PackageInfo): Set<String> {
        val signatures: Array<Signature>? =
            if (Build.VERSION.SDK_INT >= 28) info.signingInfo?.apkContentsSigners else info.signatures
        return signatures.orEmpty().map { toHex(sha256(it.toByteArray())) }.toSet()
    }

    companion object {
        const val CHANNEL = "com.packurbag.app/installer"
        private const val DIR = "updates"
        private const val MAX_BYTES = 150L * 1024 * 1024

        /** True when [child] is a file below [dir] (both canonical paths). */
        fun isInside(dir: String, child: String): Boolean =
            child.startsWith(dir + File.separator) && child.length > dir.length + 1

        /** Case-insensitive compare of two hex strings; never true for empty. */
        fun hexEquals(a: String, b: String): Boolean =
            a.isNotEmpty() && a.trim().equals(b.trim(), ignoreCase = true)

        /** Both sets must be non-empty and identical. */
        fun sameSigners(a: Set<String>, b: Set<String>): Boolean =
            a.isNotEmpty() && a == b

        private fun sha256(bytes: ByteArray): ByteArray =
            MessageDigest.getInstance("SHA-256").digest(bytes)

        private fun sha256Of(file: File): String {
            val digest = MessageDigest.getInstance("SHA-256")
            file.inputStream().use { input ->
                val buffer = ByteArray(64 * 1024)
                while (true) {
                    val read = input.read(buffer)
                    if (read < 0) break
                    digest.update(buffer, 0, read)
                }
            }
            return toHex(digest.digest())
        }

        private fun toHex(bytes: ByteArray): String =
            bytes.joinToString("") { "%02x".format(it) }
    }
}
