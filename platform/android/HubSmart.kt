package com.hey966.membership_hub

import android.Manifest
import android.app.AlarmManager
import android.app.Notification
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.widget.RemoteViews
import org.json.JSONArray

object HubSmart {
    private const val CHANNEL = "membership_expiry"
    private const val PREFS = "membership_reminder_schedule"
    private const val KEY = "times"
    const val EXTRA_ROUTE = "membership_hub_route"
    private const val ALARM_ACTION = "com.hey966.membership_hub.REMINDER_DUE"

    private fun manager(c: Context) = c.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
    private fun preferences(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
    private fun alarmManager(c: Context) = c.getSystemService(Context.ALARM_SERVICE) as AlarmManager
    fun english(c: Context): Boolean = preferences(c).getBoolean("english",false)
    fun setLanguage(c: Context, en: Boolean): Boolean {
        if(!preferences(c).edit().putBoolean("english",en).commit()) return false
        channel(c)
        refreshWidgets(c)
        return true
    }
    fun widgetShortcut(c: Context) = preferences(c).getString("widgetShortcut","reminders") ?: "reminders"
    fun setWidgetShortcut(c: Context, route: String?): Boolean {
        if(route !in setOf("reminders","favorites","usage")) return false
        if(!preferences(c).edit().putString("widgetShortcut",route).commit()) return false
        refreshWidgets(c)
        return true
    }
    private fun refreshWidgets(c: Context) {
        val manager=AppWidgetManager.getInstance(c)
        val ids=manager.getAppWidgetIds(android.content.ComponentName(c,HubWidget::class.java))
        HubWidget().onUpdate(c,manager,ids)
    }

    private fun channel(c: Context) {
        if (Build.VERSION.SDK_INT >= 26) {
            manager(c).createNotificationChannel(NotificationChannel(CHANNEL, if(english(c)) "Expiry reminders" else "會員到期提醒", NotificationManager.IMPORTANCE_DEFAULT))
        }
    }
    fun allowed(c: Context): Boolean {
        channel(c)
        if (Build.VERSION.SDK_INT >= 33 && c.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED) return false
        if (Build.VERSION.SDK_INT >= 24 && !manager(c).areNotificationsEnabled()) return false
        return Build.VERSION.SDK_INT < 26 || manager(c).getNotificationChannel(CHANNEL)?.importance != NotificationManager.IMPORTANCE_NONE
    }
    private fun alarmIntent(c: Context): PendingIntent = PendingIntent.getBroadcast(
        c, 9401, Intent(c, HubReminderReceiver::class.java).setAction(ALARM_ACTION),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )
    fun launch(c: Context, route: String, request: Int): PendingIntent {
        val intent = Intent(c, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            .putExtra(EXTRA_ROUTE, route)
        return PendingIntent.getActivity(c, request, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
    }
    private fun read(c: Context): List<Long> {
        val a=JSONArray(preferences(c).getString(KEY,"[]") ?: "[]")
        return (0 until minOf(a.length(),50)).map { a.getLong(it) }.distinct().sorted()
    }
    private fun write(c: Context, times: List<Long>): Boolean {
        val a=JSONArray()
        times.forEach { a.put(it) }
        return preferences(c).edit().putString(KEY,a.toString()).commit()
    }
    private fun schedule(c: Context, times: List<Long>) {
        val alarm=alarmManager(c)
        val pending=alarmIntent(c)
        alarm.cancel(pending)
        if(times.isEmpty() || !allowed(c)) return
        val at=maxOf(times.first(),System.currentTimeMillis()+1000L)
        // Inexact alarm avoids requesting the restricted exact-alarm permission.
        if(Build.VERSION.SDK_INT>=23) alarm.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP,at,pending)
        else alarm.set(AlarmManager.RTC_WAKEUP,at,pending)
    }
    fun sync(c: Context, raw: Any?): Boolean {
        val values=raw as? List<*> ?: return false
        if(values.size>50 || values.any { it !is Number }) return false
        val now=System.currentTimeMillis()
        val times=values.map { (it as Number).toLong() }.filter { it>now && it<=4160000000000L }.distinct().sorted()
        if(!write(c,times)) return false
        schedule(c,times)
        return allowed(c)
    }
    fun onReceive(c: Context, action: String?) {
        try {
            val times=read(c)
            if(action==ALARM_ACTION) {
                if(!allowed(c)) return
                val now=System.currentTimeMillis()
                val due=times.any { it<=now }
                val future=times.filter { it>now }
                if(due) {
                    channel(c)
                    val builder=if(Build.VERSION.SDK_INT>=26) Notification.Builder(c,CHANNEL) else Notification.Builder(c)
                    val notification=builder.setSmallIcon(android.R.drawable.ic_dialog_info)
                        .setContentTitle("Membership Hub")
                        .setContentText(if(english(c)) "A membership or offer is due. Open the app to view." else "有會員或優惠到期提醒，請開啟 APP 查看。")
                        .setVisibility(Notification.VISIBILITY_PRIVATE)
                        .setContentIntent(launch(c,"reminders",9402)).setAutoCancel(true).build()
                    manager(c).notify(9403,notification)
                }
                if(write(c,future)) schedule(c,future)
            } else if(action==Intent.ACTION_BOOT_COMPLETED || action==Intent.ACTION_MY_PACKAGE_REPLACED) {
                schedule(c,times)
            }
        } catch(_: Exception) { /* User can resync from the reminder page. */ }
    }
}
class HubReminderReceiver: BroadcastReceiver() {
    override fun onReceive(context: Context,intent: Intent) {
        HubSmart.onReceive(context,intent.action)
    }
}
class HubWidget: AppWidgetProvider() {
    override fun onUpdate(context: Context,manager: AppWidgetManager,ids: IntArray) {
        for(id in ids) {
            val view=RemoteViews(context.packageName,R.layout.hub_widget)
            view.setTextViewText(R.id.hub_widget_wallet,if(HubSmart.english(context)) "Wallet" else "會員錢包")
            val route=HubSmart.widgetShortcut(context)
            val en=HubSmart.english(context)
            val label=when(route) {
                "favorites" -> if(en) "Favorites" else "我的收藏"
                "usage" -> if(en) "Statistics" else "使用統計"
                else -> if(en) "Reminders" else "到期提醒"
            }
            view.setTextViewText(R.id.hub_widget_reminders,label)
            view.setOnClickPendingIntent(R.id.hub_widget_wallet,HubSmart.launch(context,"wallet",9501))
            view.setOnClickPendingIntent(R.id.hub_widget_reminders,HubSmart.launch(context,route,9502))
            manager.updateAppWidget(id,view)
        }
    }
}
