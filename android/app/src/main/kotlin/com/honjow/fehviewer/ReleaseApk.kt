package com.honjow.fehviewer

import android.content.Context
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.SystemClock
import org.json.JSONObject
import java.io.File
import java.io.IOException
import java.net.URL
import java.security.MessageDigest
import javax.net.ssl.HttpsURLConnection

internal class UpdateError(val code: String, message: String) : Exception(message)

internal data class ReleaseApk(val tag: String, val name: String, val versionName: String, val versionCode: Long) {
    companion object {
        fun select(tag: String, version: String, assets: List<String>, abis: List<String>): ReleaseApk {
            val tagVersion = tag.removePrefix("v").removePrefix("V")
            val core = version.substringBefore('-')
            if (!core.matches(Regex("[0-9]+\\.[0-9]+\\.[0-9]+")) ||
                !version.matches(Regex("[0-9A-Za-z.-]+")) || tagVersion.substringBefore('+') != version) {
                throw UpdateError("unavailable", "Unsupported release version.")
            }
            val explicitBuild = tagVersion.substringAfter('+', "")
            val releaseAbis = abis.mapNotNull { abi ->
                when {
                    abi.startsWith("arm64") -> "arm64-v8a"
                    abi.startsWith("armeabi") -> "armeabi-v7a"
                    abi == "x86_64" -> "x86_64"
                    else -> null
                }
            }.distinct() + "universal"
            for (abi in releaseAbis) {
                val pattern = Regex("Eros-FE_${Regex.escape(version)}\\+([0-9]+)-android-${Regex.escape(abi)}-signed\\.apk")
                val matches = assets.mapNotNull { name ->
                    val build = pattern.matchEntire(name)?.groupValues?.get(1) ?: return@mapNotNull null
                    if (explicitBuild.isNotEmpty() && explicitBuild != build) return@mapNotNull null
                    build.toLongOrNull()?.let { ReleaseApk(tag, name, core, it) }
                }
                if (matches.size == 1) return matches.single()
                if (matches.size > 1) throw UpdateError("unavailable", "Release contains ambiguous APKs.")
            }
            throw UpdateError("unavailable", "No signed APK for this device in the selected release.")
        }
    }

    fun download(target: File, progress: (Double?) -> Unit) {
        val release = URL("https://api.github.com/repos/boitar/eros_fe/releases/tags/${Uri.encode(tag)}")
        val metadata = openReleaseConnection(release).let { connection ->
            try { connection.inputStream.bufferedReader().use { JSONObject(it.readText()) } }
            finally { connection.disconnect() }
        }
        if (metadata.getString("tag_name") != tag || metadata.getBoolean("draft")) {
            throw IOException("Invalid release")
        }
        val assets = metadata.getJSONArray("assets")
        val asset = (0 until assets.length()).map { assets.getJSONObject(it) }.single { it.getString("name") == name }
        val digest = asset.optString("digest").removePrefix("sha256:")
        val size = asset.getLong("size")
        if (!digest.matches(Regex("[0-9a-f]{64}")) || size <= 0) {
            throw UpdateError("unavailable", "The release is missing a verified APK digest or size.")
        }
        val url = URL("https://github.com/boitar/eros_fe/releases/download/${Uri.encode(tag)}/${Uri.encode(name)}")
        val connection = openReleaseConnection(url)
        try {
            val hash = MessageDigest.getInstance("SHA-256")
            var count = 0L
            var lastProgress = 0L
            connection.inputStream.use { input -> target.outputStream().buffered().use { output ->
                val buffer = ByteArray(64 * 1024)
                while (true) {
                    val length = input.read(buffer)
                    if (length == -1) break
                    count += length
                    if (count > size) throw IOException("Invalid size")
                    output.write(buffer, 0, length)
                    hash.update(buffer, 0, length)
                    val now = SystemClock.elapsedRealtime()
                    if (now - lastProgress >= 150) {
                        progress(count.toDouble() / size)
                        lastProgress = now
                    }
                }
            } }
            val actual = hash.digest().joinToString("") { "%02x".format(it) }
            if (count != size || actual != digest) throw UpdateError("integrity", "APK integrity check failed. Download it again.")
            progress(1.0)
        } finally { connection.disconnect() }
    }

    @Suppress("DEPRECATION")
    fun verify(context: Context, file: File) {
        val pm = context.packageManager
        val flags = if (Build.VERSION.SDK_INT >= 28) PackageManager.GET_SIGNING_CERTIFICATES else PackageManager.GET_SIGNATURES
        val installed = pm.getPackageInfo(context.packageName, flags)
        val apk = pm.getPackageArchiveInfo(file.path, flags)
            ?: throw UpdateError("integrity", "Unable to read the signed APK.")
        fun code(info: PackageInfo) = if (Build.VERSION.SDK_INT >= 28) info.longVersionCode else info.versionCode.toLong()
        if (apk.packageName != context.packageName || apk.versionName != versionName || code(apk) != versionCode || code(apk) <= code(installed)) {
            throw UpdateError("integrity", "APK package or version does not match this upgrade.")
        }
        val compatible = if (Build.VERSION.SDK_INT >= 28) {
            val old = installed.signingInfo?.apkContentsSigners.orEmpty().toSet()
            val signer = apk.signingInfo
            val current = signer?.apkContentsSigners.orEmpty().toSet()
            old.isNotEmpty() && (current == old || (old.size == 1 && current.size == 1 &&
                signer?.signingCertificateHistory.orEmpty().contains(old.single())))
        } else {
            val installedSignatures = installed.signatures.orEmpty().toSet()
            val apkSignatures = apk.signatures.orEmpty().toSet()
            installedSignatures.isNotEmpty() && installedSignatures == apkSignatures
        }
        if (!compatible) throw UpdateError("unavailable", "This installation uses a different signing certificate.")
    }
}

private fun openReleaseConnection(start: URL): HttpsURLConnection {
    var url = start
    repeat(5) {
        if (url.protocol != "https" || url.userInfo != null || url.port !in setOf(-1, 443) ||
            url.host !in setOf("api.github.com", "github.com", "release-assets.githubusercontent.com", "objects.githubusercontent.com")) {
            throw IOException("Untrusted release URL")
        }
        val connection = url.openConnection() as HttpsURLConnection
        connection.instanceFollowRedirects = false
        connection.connectTimeout = 15000
        connection.readTimeout = 30000
        connection.setRequestProperty("User-Agent", "Eros-FE-Android-Updater")
        try {
            when (connection.responseCode) {
                200 -> return connection
                301, 302, 303, 307, 308 -> url = URL(url, connection.getHeaderField("Location") ?: throw IOException("Missing location"))
                else -> throw IOException("Release unavailable")
            }
        } catch (e: Exception) {
            connection.disconnect()
            throw e
        }
        connection.disconnect()
    }
    throw IOException("Too many redirects")
}
