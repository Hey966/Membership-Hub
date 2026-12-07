package com.hey966.membership_hub

import android.Manifest
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.view.WindowManager
import android.provider.Settings
import androidx.core.content.FileProvider
import java.io.File
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity: FlutterFragmentActivity() {
    private var smartChannel: MethodChannel? = null
    private var notificationResult: MethodChannel.Result? = null

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if(intent.hasExtra(HubSmart.EXTRA_ROUTE))smartChannel?.invokeMethod("shortcutAvailable",null)
    }
    override fun onRequestPermissionsResult(requestCode: Int, permissions: Array<out String>, grantResults: IntArray) {
        super.onRequestPermissionsResult(requestCode,permissions,grantResults)
        if(requestCode==9404){
            notificationResult?.success(HubSmart.allowed(this))
            notificationResult=null
        }
    }
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Store profile registers its read-only billing channel here.
        smartChannel=MethodChannel(flutterEngine.dartExecutor.binaryMessenger,"membership_hub/smart")
        smartChannel?.setMethodCallHandler { call,result ->
            try {
                when(call.method) {
                    "notificationStatus" -> result.success(HubSmart.allowed(this))
                    "setLanguage" -> result.success(HubSmart.setLanguage(this,call.arguments == true))
                    "setWidgetShortcut" -> result.success(HubSmart.setWidgetShortcut(this,call.arguments as? String))
                    "requestNotifications" -> {
                        if(HubSmart.allowed(this))result.success(true)
                        else if(Build.VERSION.SDK_INT>=33 && checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS)!=android.content.pm.PackageManager.PERMISSION_GRANTED){
                            if(notificationResult!=null)result.success(false)
                            else {
                                notificationResult=result
                                try { requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS),9404) }
                                catch(_: Exception){notificationResult=null;result.success(false)}
                            }
                        } else result.success(false)
                    }
                    "syncReminders" -> result.success(HubSmart.sync(this,call.arguments))
                    "consumeShortcut" -> {
                        val route=intent?.getStringExtra(HubSmart.EXTRA_ROUTE)
                        intent?.removeExtra(HubSmart.EXTRA_ROUTE)
                        result.success(if(route in setOf("wallet","reminders","favorites","usage"))route else null)
                    }
                    else -> result.notImplemented()
                }
            } catch(_: Exception) { result.error("smart_unavailable","Smart service unavailable",null) }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "membership_hub/launcher").setMethodCallHandler { call, result ->
            if (call.method == "walletSecureWindow") {
                if (call.arguments == true) window.addFlags(WindowManager.LayoutParams.FLAG_SECURE)
                else window.clearFlags(WindowManager.LayoutParams.FLAG_SECURE)
                result.success(true); return@setMethodCallHandler
            }
            if (call.method == "ocardNavigationDiagnostic") {
                result.success(OcardNavigationService.diagnostic()); return@setMethodCallHandler
            }
            if (call.method == "ocardNavigationReady") {
                result.success(OcardNavigationService.connected() && OcardNavigationService.gesturesReady()); return@setMethodCallHandler
            }
            if (call.method == "openAccessibilitySettings") {
                try {
                    startActivity(Intent(Settings.ACTION_ACCESSIBILITY_SETTINGS))
                    result.success(true)
                } catch (_: Exception) { result.success(false) }
                return@setMethodCallHandler
            }
            if (call.method == "openOcardCard") {
                val request = call.arguments as? Map<*, *>
                val raw = request?.get("names") as? List<*>
                val names = raw?.filterIsInstance<String>() ?: emptyList()
                val joinUrl = request?.get("joinUrl") as? String ?: ""
                val joinOnly = request?.get("joinOnly") == true
                if (raw == null || names.size != raw.size || !OcardNavigationService.validNames(names) ||
                    (joinUrl.isNotEmpty() && !OcardNavigationService.validJoinUrl(joinUrl))) {
                    result.success("unsupported"); return@setMethodCallHandler
                }
                if (!OcardNavigationService.connected()) {
                    result.success("permission"); return@setMethodCallHandler
                }
                if (!OcardNavigationService.gesturesReady()) {
                    result.success("gesture_permission"); return@setMethodCallHandler
                }
                val pkg = OcardNavigationService.PACKAGE
                try {
                    // Arm the bounded request before launching, and cancel if launch fails.
                    if (!OcardNavigationService.begin(names, joinUrl, joinOnly)) {
                        result.success("permission"); return@setMethodCallHandler
                    }
                    var launched = false
                    if (Build.VERSION.SDK_INT >= 33) {
                        try {
                            packageManager.getLaunchIntentSenderForPackage(pkg).sendIntent(this, 0, null, null, null)
                            launched = true
                        } catch (_: Exception) {}
                    }
                    if (!launched) {
                        val intent = packageManager.getLaunchIntentForPackage(pkg)
                            ?: Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER).setPackage(pkg)
                        startActivity(intent)
                    }
                    result.success("started")
                } catch (_: Exception) {
                    OcardNavigationService.cancel()
                    result.success("unavailable")
                }
                return@setMethodCallHandler
            }
            if (call.method == "canInstallUpdates") {
                result.success(Build.VERSION.SDK_INT < 26 || packageManager.canRequestPackageInstalls()); return@setMethodCallHandler
            }
            if (call.method == "requestInstallPermission") {
                try {
                    if (Build.VERSION.SDK_INT >= 26) startActivity(Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES, Uri.parse("package:" + packageName)))
                    result.success(null)
                } catch (e: Exception) { result.error("settings", e.message, null) }
                return@setMethodCallHandler
            }
            if (call.method == "installUpdate") {
                try {
                    val file = File(call.arguments as String).canonicalFile
                    val expected = File(cacheDir, "membership-update.apk").canonicalFile
                    if (file != expected || !file.isFile) { result.success(false); return@setMethodCallHandler }
                    val uri = FileProvider.getUriForFile(this, packageName + ".updates", file)
                    val intent = Intent(Intent.ACTION_VIEW).setDataAndType(uri, "application/vnd.android.package-archive")
                        .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                    startActivity(intent)
                    result.success(true)
                } catch (_: Exception) { result.success(false) }
                return@setMethodCallHandler
            }
            if (call.method == "openPlayStore") {
                val pkg = call.arguments as? String
                if (pkg.isNullOrBlank() || !pkg.matches(Regex("[A-Za-z0-9_]+(\\.[A-Za-z0-9_]+)+"))) {
                    result.success(false); return@setMethodCallHandler
                }
                try {
                    startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=" + pkg)).setPackage("com.android.vending"))
                    result.success(true)
                } catch (_: Exception) { result.success(false) }
                return@setMethodCallHandler
            }
            if (call.method != "openPackage") { result.notImplemented(); return@setMethodCallHandler }
            val pkg = call.arguments as? String
            if (pkg.isNullOrBlank() || !pkg.matches(Regex("[A-Za-z0-9_]+(\\.[A-Za-z0-9_]+)+"))) {
                result.success(false); return@setMethodCallHandler
            }
            try {
                // API 33+ can launch without package visibility; fall back to explicit launcher intent.
                var launched = false
                if (Build.VERSION.SDK_INT >= 33) {
                    try {
                        packageManager.getLaunchIntentSenderForPackage(pkg).sendIntent(this, 0, null, null, null)
                        launched = true
                    } catch (_: Exception) {}
                }
                if (!launched) {
                    val intent = packageManager.getLaunchIntentForPackage(pkg)
                        ?: Intent(Intent.ACTION_MAIN).addCategory(Intent.CATEGORY_LAUNCHER).setPackage(pkg)
                    startActivity(intent)
                }
                result.success(true)
            } catch (_: Exception) { result.success(false) }
        }
    }
}
