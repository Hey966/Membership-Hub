package com.hey966.membership_hub

import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "membership_hub/launcher").setMethodCallHandler { call, result ->
            if (call.method != "openPackage") { result.notImplemented(); return@setMethodCallHandler }
            val pkg = call.arguments as? String
            if (pkg.isNullOrBlank() || !pkg.matches(Regex("[A-Za-z0-9_]+(\\.[A-Za-z0-9_]+)+"))) {
                result.success(false); return@setMethodCallHandler
            }
            try {
                val intent = packageManager.getLaunchIntentForPackage(pkg)
                    ?: Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER).setPackage(pkg)
                startActivity(intent)
                result.success(true)
            } catch (_: Exception) { result.success(false) }
        }
    }
}
