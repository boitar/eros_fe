package com.honjow.fehviewer

import android.app.Activity
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInstaller
import android.net.Uri
import android.os.Build
import android.provider.Settings
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.concurrent.Executors

// The explicit, private receiver lets PackageInstaller fill its mutable status intent
// on Android 12+ without exposing an activity or broadcast endpoint to other apps.
class InstallStatusReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        AndroidUpdater.active?.onStatus(intent)
    }
}

internal class AndroidUpdater(private val activity: Activity, messenger: BinaryMessenger) {
    companion object {
        const val SOURCE_SETTINGS = 5741
        var active: AndroidUpdater? = null
            private set
    }
    private data class Staged(val request: Int, val apk: ReleaseApk, val file: File)
    private val channel = MethodChannel(messenger, "cn.honjow.fehv/app_update")
    private val worker = Executors.newSingleThreadExecutor()
    private val installer = activity.packageManager.packageInstaller
    private var pending: MethodChannel.Result? = null
    private var staged: Staged? = null
    private var waitingForSettings = false
    @Volatile private var sessionId = -1

    init {
        active = this
        channel.setMethodCallHandler(::handle)
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        if (pending != null) {
            result.error("busy", "Another update is in progress.", null)
            return
        }
        val request = call.argument<Int>("requestId")
        val tag = call.argument<String>("tag")
        if (request == null || tag == null) {
            result.error("invalid", "Invalid update request.", null)
            return
        }
        pending = result
        try {
            when (call.method) {
                "download" -> {
                    staged?.file?.delete()
                    staged = null
                    val apk = ReleaseApk.select(tag, call.argument<String>("version").orEmpty(),
                        call.argument<List<String>>("assets").orEmpty(), Build.SUPPORTED_ABIS.toList())
                    worker.execute {
                        var file: File? = null
                        try {
                            val directory = File(activity.cacheDir, "release-update").apply { mkdirs() }
                            val target = File.createTempFile("release-", ".apk", directory)
                            file = target
                            // A killed process may leave a staged APK behind.
                            directory.listFiles()?.filter { it != target && it.lastModified() < System.currentTimeMillis() - 86400000 }?.forEach { it.delete() }
                            apk.download(target) { fraction -> activity.runOnUiThread {
                                if (active === this) channel.invokeMethod("progress", mapOf("requestId" to request, "fraction" to fraction))
                            } }
                            apk.verify(activity, target)
                            activity.runOnUiThread {
                                if (active === this) {
                                    staged = Staged(request, apk, target)
                                    finish()
                                } else target.delete()
                            }
                        } catch (e: Exception) {
                            file?.delete()
                            activity.runOnUiThread { fail(e, "Download failed. Check your connection and try again.") }
                        }
                    }
                }
                "install" -> {
                    val item = staged
                    if (item == null || item.request != request || item.apk.tag != tag || !item.file.isFile) {
                        throw UpdateError("not_staged", "The staged APK is missing. Download it again.")
                    }
                    if (call.argument<String>("restart") != "installer") throw UpdateError("invalid", "Invalid install mode.")
                    if (needsPermission()) {
                        waitingForSettings = true
                        activity.startActivityForResult(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                            Uri.parse("package:${activity.packageName}")), SOURCE_SETTINGS)
                    } else submit(item)
                }
                else -> { pending = null; result.notImplemented() }
            }
        } catch (e: Exception) { fail(e, "Unable to start the update.") }
    }

    private fun needsPermission() = Build.VERSION.SDK_INT >= 26 && !activity.packageManager.canRequestPackageInstalls()

    fun onSourceSettingsReturned() {
        if (!waitingForSettings) return
        waitingForSettings = false
        val item = staged
        if (needsPermission()) finish("permission", "Allow installs from this app, then try again.")
        else if (item == null || !item.file.isFile) finish("not_staged", "Download the APK again.")
        else submit(item)
    }

    private fun submit(item: Staged) {
        worker.execute {
            var id = -1
            try {
                if (!item.file.isFile) throw UpdateError("not_staged", "Download the APK again.")
                item.apk.verify(activity, item.file)
                val params = PackageInstaller.SessionParams(PackageInstaller.SessionParams.MODE_FULL_INSTALL).apply {
                    setAppPackageName(activity.packageName)
                    setSize(item.file.length())
                    if (Build.VERSION.SDK_INT >= 31) setRequireUserAction(PackageInstaller.SessionParams.USER_ACTION_REQUIRED)
                }
                id = installer.createSession(params)
                installer.openSession(id).use { session ->
                    session.openWrite("base.apk", 0, item.file.length()).use { output ->
                        item.file.inputStream().use { it.copyTo(output) }
                        session.fsync(output)
                    }
                    val callback = Intent(activity, InstallStatusReceiver::class.java)
                    val flags = if (Build.VERSION.SDK_INT >= 31) PendingIntent.FLAG_MUTABLE else 0
                    val token = PendingIntent.getBroadcast(activity, id, callback, flags)
                    sessionId = id
                    session.commit(token.intentSender)
                }
            } catch (e: Exception) {
                if (id >= 0) runCatching { installer.abandonSession(id) }
                activity.runOnUiThread { fail(e, "Unable to open the Android installer. Try again.") }
            }
        }
    }

    @Suppress("DEPRECATION")
    fun onStatus(intent: Intent) {
        if (sessionId < 0 || intent.getIntExtra(PackageInstaller.EXTRA_SESSION_ID, -1) != sessionId) return
        when (intent.getIntExtra(PackageInstaller.EXTRA_STATUS, PackageInstaller.STATUS_FAILURE)) {
            PackageInstaller.STATUS_PENDING_USER_ACTION -> try {
                val confirm = intent.getParcelableExtra<Intent>(Intent.EXTRA_INTENT) ?: throw IllegalStateException()
                activity.startActivity(confirm)
            } catch (e: Exception) {
                runCatching { installer.abandonSession(sessionId) }
                fail(e, "Unable to show the Android installer. Try again.")
            }
            PackageInstaller.STATUS_SUCCESS -> finish()
            PackageInstaller.STATUS_FAILURE_ABORTED -> finish("cancelled", "Installation cancelled. You can try again.")
            else -> finish("install_failed", "Android could not install this APK. Check storage and try again.")
        }
    }

    private fun fail(e: Exception, fallback: String) {
        if (e is UpdateError) finish(e.code, e.message) else finish("update_failed", fallback)
    }

    private fun finish(code: String? = null, message: String? = null) {
        sessionId = -1
        waitingForSettings = false
        val result = pending
        pending = null
        if (code == null) result?.success(null) else result?.error(code, message, null)
    }

    fun close() {
        if (active === this) active = null
        channel.setMethodCallHandler(null)
        finish("interrupted", "Update interrupted. Try again.")
        worker.shutdownNow()
    }
}
