package com.hey966.membership_hub

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.QueryPurchasesParams
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import org.json.JSONObject
import java.net.URL
import java.util.concurrent.atomic.AtomicBoolean
import javax.net.ssl.HttpsURLConnection

/** Store candidates can look up owned test items. There is no checkout operation. */
object StorePro {
    private const val product = "membership_hub_pro_test"

    fun register(context: Context, messenger: BinaryMessenger) {
        val channel = MethodChannel(messenger, "membership_hub/pro_store")
        channel.setMethodCallHandler { call, result ->
            when (call.method) {
                "restore", "check" -> try { lookup(context, result) }
                    catch (_: Exception) { result.success("unavailable") }
                else -> result.notImplemented()
            }
        }
    }

    private fun lookup(context: Context, reply: MethodChannel.Result) {
        val endpoint = context.getString(R.string.pro_test_verifier)
        if (endpoint.isEmpty()) { reply.success("unavailable"); return }
        val main = Handler(Looper.getMainLooper())
        val billing = BillingClient.newBuilder(context.applicationContext)
            .setListener { _, _ -> }
            .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
            .build()
        val finished = AtomicBoolean(false)
        val timeout = Any()
        fun finish(value: String) {
            if (finished.compareAndSet(false, true)) main.post {
                main.removeCallbacksAndMessages(timeout)
                try { billing.endConnection() } finally { reply.success(value) }
            }
        }
        main.postAtTime({ finish("unavailable") }, timeout, android.os.SystemClock.uptimeMillis() + 40000)
        try {
            billing.startConnection(object : BillingClientStateListener {
                override fun onBillingServiceDisconnected() = finish("unavailable")
                override fun onBillingSetupFinished(result: BillingResult) {
                    if (finished.get()) return
                    if (result.responseCode != BillingClient.BillingResponseCode.OK) {
                        finish("unavailable"); return
                    }
                    val params = QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.INAPP).build()
                    billing.queryPurchasesAsync(params) { response, purchases ->
                        if (response.responseCode != BillingClient.BillingResponseCode.OK) {
                            finish("unavailable")
                        } else {
                            val tokens = purchases.filter {
                                it.packageName == context.packageName && product in it.products &&
                                    it.purchaseState == Purchase.PurchaseState.PURCHASED
                            }.map { it.purchaseToken }.distinct()
                            if (tokens.isEmpty()) finish("absent")
                            else Thread {
                                try {
                                    val owned = tokens.any { !finished.get() && verify(endpoint, it) }
                                    finish(if (owned) "verified" else "absent")
                                } catch (_: Exception) { finish("unavailable") }
                            }.start()
                        }
                    }
                }
            })
        } catch (_: Exception) { finish("unavailable") }
    }

    private fun verify(endpoint: String, token: String): Boolean {
        val connection = URL(endpoint).openConnection() as HttpsURLConnection
        return try {
            connection.requestMethod = "POST"
            connection.instanceFollowRedirects = false
            connection.connectTimeout = 6000
            connection.readTimeout = 8000
            connection.doOutput = true
            connection.setRequestProperty("Content-Type", "application/json")
            connection.outputStream.use { it.write(JSONObject().put("token", token).toString().toByteArray(Charsets.UTF_8)) }
            check(connection.responseCode == 200)
            val body = connection.inputStream.bufferedReader().use { it.readText() }
            val owned = JSONObject(body).get("owned")
            check(owned is Boolean)
            owned
        } finally { connection.disconnect() }
    }
}
