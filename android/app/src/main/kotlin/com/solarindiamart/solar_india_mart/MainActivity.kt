package com.solarindiamart.solar_india_mart

import android.webkit.CookieManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val cookieChannel = "com.solarindiamart.app/cookies"

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, cookieChannel)
            .setMethodCallHandler { call, result ->
                if (call.method == "flushCookies") {
                    CookieManager.getInstance().flush()
                    result.success(null)
                } else {
                    result.notImplemented()
                }
            }
    }

    override fun onPause() {
        super.onPause()
        CookieManager.getInstance().flush()
    }
}
