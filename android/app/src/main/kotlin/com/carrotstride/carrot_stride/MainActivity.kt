package com.carrotstride.carrot_stride

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "carrot_stride/updates")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "version" -> result.success(packageManager.getPackageInfo(packageName, 0).versionName)
                    "open" -> {
                        val address = call.arguments as? String
                        val allowed = Regex(
                            """https://github.com/martinkooom/carrot-stride-app/releases/download/v?d+.d+.d+/Carrot-Stride-d+.d+.d+.apk"""
                        )
                        if (address == null || !allowed.matches(address)) {
                            result.error("INVALID_LINK", "The update link is invalid.", null)
                        } else {
                            try {
                                startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(address)))
                                result.success(null)
                            } catch (_: ActivityNotFoundException) {
                                result.error("NO_BROWSER", "No browser is available to download the update.", null)
                            }
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
