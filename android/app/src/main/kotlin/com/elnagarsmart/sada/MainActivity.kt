package com.elnagarsmart.sada

import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File

/// FlutterFragmentActivity, not FlutterActivity: the biometric prompt
/// (local_auth / BiometricPrompt) needs a FragmentActivity host, and with a
/// plain FlutterActivity every authenticate() call fails with
/// "no_fragment_activity" — which is why the fingerprint never worked on
/// Android while the app looked like it had the feature.
///
/// It also receives audio sent from other apps: the recorder, a file manager,
/// WhatsApp. The file is copied into the app's own cache first, because the
/// content:// URI another app handed over stops working the moment this screen
/// is gone.
class MainActivity : FlutterFragmentActivity() {
    private var channel: MethodChannel? = null
    private var pending: MutableList<Map<String, String>> = mutableListOf()
    private var started = false

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL).also { ch ->
            ch.setMethodCallHandler { call, result ->
                when (call.method) {
                    "pending" -> {
                        result.success(pending)
                        pending = mutableListOf()
                    }
                    else -> result.notImplemented()
                }
            }
        }
        // Samsung and Xiaomi stop background work for apps that were swiped
        // away unless the person exempts them. This opens the system's own
        // question instead of describing a path through Settings.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SYSTEM_CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestIgnoreBatteryOptimizations" -> {
                        try {
                            val intent = Intent(
                                android.provider.Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                                Uri.parse("package:$packageName"),
                            )
                            startActivity(intent)
                            result.success(true)
                        } catch (error: Exception) {
                            result.success(false)
                        }
                    }
                    "isIgnoringBatteryOptimizations" -> {
                        val power = getSystemService(android.content.Context.POWER_SERVICE)
                            as android.os.PowerManager
                        result.success(power.isIgnoringBatteryOptimizations(packageName))
                    }
                    else -> result.notImplemented()
                }
            }
        takeFrom(intent)
    }

    override fun onResume() {
        super.onResume()
        // From here on the app is warm: a share can be pushed to Dart directly.
        started = true
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        takeFrom(intent)
    }

    private fun takeFrom(intent: Intent?) {
        if (intent == null) return
        val uris = mutableListOf<Uri>()
        when (intent.action) {
            Intent.ACTION_SEND ->
                intent.getParcelableExtra<Uri>(Intent.EXTRA_STREAM)?.let { uris.add(it) }
            Intent.ACTION_SEND_MULTIPLE ->
                intent.getParcelableArrayListExtra<Uri>(Intent.EXTRA_STREAM)?.let { uris.addAll(it) }
            Intent.ACTION_VIEW -> intent.data?.let { uris.add(it) }
            else -> return
        }
        if (uris.isEmpty()) return
        // A single share can arrive twice (configureFlutterEngine and onCreate
        // both see the same intent); the action is consumed so it is read once.
        intent.action = null
        val files = uris.mapNotNull { copyInto(applicationContext, it) }
        if (files.isEmpty()) return
        // A share that launched the app arrives before Dart has set its
        // handler, so it is always queued and Dart asks for it with "pending".
        // Only a share into an app that is already running is pushed.
        pending.addAll(files)
        if (channel != null && started) {
            val queued = ArrayList(pending)
            pending.clear()
            channel?.invokeMethod("received", queued)
        }
    }

    private fun copyInto(context: android.content.Context, uri: Uri): Map<String, String>? {
        return try {
            val name = displayName(context, uri) ?: "sada_${System.currentTimeMillis()}"
            val dir = File(context.cacheDir, "incoming").apply { mkdirs() }
            val safe = name.replace(Regex("[^\\p{L}\\p{N}._-]"), "_")
            val target = File(dir, "${System.currentTimeMillis()}_$safe")
            context.contentResolver.openInputStream(uri)?.use { input ->
                target.outputStream().use { output -> input.copyTo(output) }
            } ?: return null
            if (target.length() == 0L) return null
            mapOf("path" to target.absolutePath, "name" to name)
        } catch (error: Exception) {
            null
        }
    }

    private fun displayName(context: android.content.Context, uri: Uri): String? {
        if (uri.scheme == "file") return uri.lastPathSegment
        return try {
            context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
                ?.use { cursor ->
                    if (cursor.moveToFirst()) {
                        val index = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                        if (index >= 0) cursor.getString(index) else null
                    } else null
                }
        } catch (error: Exception) {
            null
        }
    }

    companion object {
        private const val CHANNEL = "sada/share"
        private const val SYSTEM_CHANNEL = "sada/system"
    }
}
