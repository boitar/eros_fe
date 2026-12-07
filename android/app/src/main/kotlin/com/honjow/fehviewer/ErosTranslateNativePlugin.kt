package com.honjow.fehviewer

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.net.ConnectivityManager
import android.net.Network
import android.net.NetworkCapabilities
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.view.translation.TranslationManager
import android.view.translation.TranslationSpec
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Android native bridge for:
 * - `eros/translate-native`: probes Android 12+ [TranslationManager] on-device capabilities
 *   (actual execution falls back cleanly to `google_mlkit_translation` on the Dart side).
 * - `eros/device-condition` & `eros/device-condition/control`: streams thermal state,
 *   power-save mode, and Wi-Fi / metered network status.
 */
class ErosTranslateNativePlugin(
    private val context: Context,
    messenger: BinaryMessenger,
) : MethodChannel.MethodCallHandler, EventChannel.StreamHandler {

    private val translateChannel = MethodChannel(messenger, TRANSLATE_CHANNEL)
    private val controlChannel = MethodChannel(messenger, CONDITION_CONTROL_CHANNEL)
    private val eventChannel = EventChannel(messenger, CONDITION_EVENT_CHANNEL)
    private val mainHandler = Handler(Looper.getMainLooper())

    private var eventSink: EventChannel.EventSink? = null
    private var powerReceiver: BroadcastReceiver? = null
    private var thermalListener: PowerManager.OnThermalStatusChangedListener? = null
    private var networkCallback: ConnectivityManager.NetworkCallback? = null

    init {
        translateChannel.setMethodCallHandler(this)
        controlChannel.setMethodCallHandler(this)
        eventChannel.setStreamHandler(this)
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "isSupported" -> {
                result.success(hasAndroidTranslationManager())
            }
            "availability" -> {
                val from = call.argument<String>("from") ?: ""
                val to = call.argument<String>("to") ?: ""
                result.success(mapOf("status" to probeAndroidAvailability(from, to)))
            }
            "requestLanguagePack" -> {
                // ML Kit fallback manages downloadable models on Dart side.
                result.success(false)
            }
            "deleteLanguagePack" -> {
                result.success(null)
            }
            "getCurrent" -> {
                result.success(currentConditionMap())
            }
            "excludeFromBackup" -> {
                // iCloud backup exclusion is Apple-specific; no-op on Android.
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
        stopObserving()
        eventSink = events
        startObserving()
        events?.success(currentConditionMap())
    }

    override fun onCancel(arguments: Any?) {
        stopObserving()
        eventSink = null
    }

    fun close() {
        stopObserving()
        eventSink = null
        translateChannel.setMethodCallHandler(null)
        controlChannel.setMethodCallHandler(null)
        eventChannel.setStreamHandler(null)
    }

    private fun hasAndroidTranslationManager(): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return false
        }
        return try {
            val manager = context.getSystemService(TranslationManager::class.java)
            manager != null
        } catch (_: Throwable) {
            false
        }
    }

    private fun probeAndroidAvailability(from: String, to: String): String {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) {
            return "unsupported"
        }
        return try {
            val manager = context.getSystemService(TranslationManager::class.java)
                ?: return "unsupported"
            val caps = manager.getOnDeviceTranslationCapabilities(
                TranslationSpec.DATA_FORMAT_TEXT,
                TranslationSpec.DATA_FORMAT_TEXT,
            )
            val fromLang = normalizeLang(from)
            val toLang = normalizeLang(to)
            val matched = caps.firstOrNull { cap ->
                normalizeLang(cap.sourceSpec.locale.toLanguageTag()) == fromLang &&
                    normalizeLang(cap.targetSpec.locale.toLanguageTag()) == toLang
            } ?: return "unsupported"

            when (matched.state) {
                android.view.translation.TranslationCapability.STATE_ON_DEVICE -> "ready"
                android.view.translation.TranslationCapability.STATE_AVAILABLE_TO_DOWNLOAD -> "needsLanguagePack"
                android.view.translation.TranslationCapability.STATE_DOWNLOADING -> "downloading"
                else -> "unsupported"
            }
        } catch (_: Throwable) {
            "unsupported"
        }
    }

    private fun normalizeLang(tag: String): String =
        tag.trim().lowercase().substringBefore('-').substringBefore('_')

    private fun startObserving() {
        val powerManager = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && powerManager != null) {
            val listener = PowerManager.OnThermalStatusChangedListener {
                publishCondition()
            }
            thermalListener = listener
            try {
                powerManager.addThermalStatusListener(listener)
            } catch (_: Throwable) {}
        }

        val receiver = object : BroadcastReceiver() {
            override fun onReceive(ctx: Context?, intent: Intent?) {
                publishCondition()
            }
        }
        powerReceiver = receiver
        try {
            val filter = IntentFilter(PowerManager.ACTION_POWER_SAVE_MODE_CHANGED)
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                context.registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
            } else {
                @Suppress("DEPRECATION")
                context.registerReceiver(receiver, filter)
            }
        } catch (_: Throwable) {}

        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
        if (cm != null) {
            val callback = object : ConnectivityManager.NetworkCallback() {
                override fun onAvailable(network: Network) = publishCondition()
                override fun onLost(network: Network) = publishCondition()
                override fun onCapabilitiesChanged(
                    network: Network,
                    networkCapabilities: NetworkCapabilities,
                ) = publishCondition()
            }
            networkCallback = callback
            try {
                cm.registerDefaultNetworkCallback(callback)
            } catch (_: Throwable) {}
        }
    }

    private fun stopObserving() {
        val powerManager = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
        val listener = thermalListener
        thermalListener = null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && powerManager != null && listener != null) {
            try {
                powerManager.removeThermalStatusListener(listener)
            } catch (_: Throwable) {}
        }

        val receiver = powerReceiver
        powerReceiver = null
        if (receiver != null) {
            try {
                context.unregisterReceiver(receiver)
            } catch (_: Throwable) {}
        }

        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
        val callback = networkCallback
        networkCallback = null
        if (cm != null && callback != null) {
            try {
                cm.unregisterNetworkCallback(callback)
            } catch (_: Throwable) {}
        }
    }

    private fun publishCondition() {
        mainHandler.post {
            eventSink?.success(currentConditionMap())
        }
    }

    private fun currentConditionMap(): Map<String, Any> {
        val powerManager = context.getSystemService(Context.POWER_SERVICE) as? PowerManager
        val thermal = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q && powerManager != null) {
            when (powerManager.currentThermalStatus) {
                PowerManager.THERMAL_STATUS_NONE,
                PowerManager.THERMAL_STATUS_LIGHT -> "nominal"
                PowerManager.THERMAL_STATUS_MODERATE -> "fair"
                PowerManager.THERMAL_STATUS_SEVERE -> "serious"
                PowerManager.THERMAL_STATUS_CRITICAL,
                PowerManager.THERMAL_STATUS_EMERGENCY,
                PowerManager.THERMAL_STATUS_SHUTDOWN -> "critical"
                else -> "nominal"
            }
        } else {
            "nominal"
        }

        val lowPower = powerManager?.isPowerSaveMode ?: false

        var wifi = false
        var metered = false
        val cm = context.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
        if (cm != null) {
            val active = cm.activeNetwork
            val caps = if (active != null) cm.getNetworkCapabilities(active) else null
            if (caps != null) {
                wifi = caps.hasTransport(NetworkCapabilities.TRANSPORT_WIFI) ||
                    caps.hasTransport(NetworkCapabilities.TRANSPORT_ETHERNET)
                metered = !caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED)
            }
        }

        return mapOf(
            "thermal" to thermal,
            "lowPower" to lowPower,
            "wifi" to wifi,
            "metered" to metered,
        )
    }

    companion object {
        const val TRANSLATE_CHANNEL = "eros/translate-native"
        const val CONDITION_EVENT_CHANNEL = "eros/device-condition"
        const val CONDITION_CONTROL_CHANNEL = "eros/device-condition/control"
    }
}
