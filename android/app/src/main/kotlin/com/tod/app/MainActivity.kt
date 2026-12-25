package com.tod.app

import android.content.Intent
import android.view.WindowManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// local_auth needs a FragmentActivity to show the biometric prompt.
class MainActivity : FlutterFragmentActivity() {
    private var widgetChannel: MethodChannel? = null

    /** The widget tap that started the app, until Dart asks for it. */
    private var pendingTap: String? = null

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val tap = takeTap(intent) ?: return
        widgetChannel?.invokeMethod("tap", tap)
    }

    /** Removes the extra too: Android hands the same intent back after a restart. */
    private fun takeTap(intent: Intent?): String? {
        val tap = intent?.getStringExtra(TodayWidget.EXTRA_TAP)
        intent?.removeExtra(TodayWidget.EXTRA_TAP)
        return tap
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.tod.app/window")
            .setMethodCallHandler { call, result ->
                if (call.method == "setSecure") {
                    if (call.arguments == true) {
                        window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    } else {
                        window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                    }
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
        pendingTap = takeTap(intent)
        widgetChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.tod.app/home_widget").apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "update" -> {
                        TodayWidget.store(applicationContext, call.arguments as Map<*, *>)
                        result.success(null)
                    }
                    "takeTap" -> {
                        result.success(pendingTap)
                        pendingTap = null
                    }
                    else -> result.notImplemented()
                }
            }
        }
    }
}
