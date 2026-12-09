package com.carrotstride.carrot_stride

import android.Manifest
import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import androidx.activity.result.contract.ActivityResultContracts
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterFragmentActivity() {
    private var onStepPermission: ((Boolean) -> Unit)? = null
    private val requestStepPermission = registerForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        val callback = onStepPermission
        onStepPermission = null
        callback?.invoke(granted)
    }

    private fun startPhoneSteps(result: MethodChannel.Result, day: String? = null, credited: Int = 0) {
        try {
            if (!PhoneStepService.tracking) startForegroundService(Intent(this, PhoneStepService::class.java))
            if (day != null) PhoneStepService.anchor(this, day, credited)
            result.success(null)
        } catch (_: IllegalStateException) {
            result.error("START_FAILED", "Open Carrot Stride to start the phone sensor.", null)
        } catch (_: SecurityException) {
            result.error("STEP_PERMISSION", "Allow physical activity access in Android settings.", null)
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "carrot_stride/steps")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "enable", "resume" -> {
                        if (PhoneStepService.stepSensor(this) == null) {
                            result.error("NO_SENSOR", "This phone has no step counter or step detector. Try Health Connect.", null)
                            return@setMethodCallHandler
                        }
                        val day = call.argument<String>("day")
                        val credited = call.argument<Int>("credited") ?: 0
                        if (PhoneStepService.hasPermission(this)) {
                            startPhoneSteps(result, day, credited)
                        } else if (call.method == "enable" && onStepPermission == null) {
                            onStepPermission = { granted ->
                                if (granted) startPhoneSteps(result, day, credited)
                                else result.error("STEP_PERMISSION", "Allow physical activity access to count steps with your phone.", null)
                            }
                            requestStepPermission.launch(Manifest.permission.ACTIVITY_RECOGNITION)
                        } else {
                            result.error("STEP_PERMISSION", "Allow physical activity access in Android settings.", null)
                        }
                    }
                    "totals" -> result.success(PhoneStepService.totals(this))
                    "stop" -> {
                        stopService(Intent(this, PhoneStepService::class.java))
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "carrot_stride/updates")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "version" -> result.success(packageManager.getPackageInfo(packageName, 0).versionName)
                    "open" -> {
                        val address = call.arguments as? String
                        val allowed = Regex(
                            """https://github[.]com/martinkooom/carrot-stride-app/releases/download/v?([0-9]+[.][0-9]+[.][0-9]+)/Carrot-Stride-([0-9]+[.][0-9]+[.][0-9]+)[.]apk"""
                        )
                        val matched = address?.let(allowed::matchEntire)
                        if (address == null || matched == null || matched.groupValues[1] != matched.groupValues[2]) {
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
