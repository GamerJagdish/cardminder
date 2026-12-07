package com.gamerjagdish.cardminder

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import java.util.Calendar

class CardMinderWidgetProvider : AppWidgetProvider() {

    companion object {
        const val ACTION_DAILY_REFRESH = "com.gamerjagdish.cardminder.action.WIDGET_DAILY_REFRESH"
        private const val DAILY_REFRESH_REQUEST_CODE = 4201

        /** Re-renders every placed widget instance and re-arms the midnight alarm. */
        fun refreshAll(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, CardMinderWidgetProvider::class.java)
            )
            if (ids.isEmpty()) {
                cancelDailyRefresh(context)
                return
            }
            CardMinderWidgetProvider().onUpdate(context, manager, ids)
        }

        private fun dailyRefreshIntent(context: Context): PendingIntent {
            val intent = Intent(context, CardMinderWidgetProvider::class.java).apply {
                action = ACTION_DAILY_REFRESH
            }
            val flags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            return PendingIntent.getBroadcast(context, DAILY_REFRESH_REQUEST_CODE, intent, flags)
        }

        /**
         * Schedules a (battery-friendly, inexact) refresh just after the next local
         * midnight so day counters roll over even when the app is never opened.
         * Re-scheduling replaces the previous alarm because the PendingIntent matches.
         */
        fun scheduleDailyRefresh(context: Context) {
            try {
                val alarmManager =
                    context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
                val next = Calendar.getInstance().apply {
                    add(Calendar.DAY_OF_YEAR, 1)
                    set(Calendar.HOUR_OF_DAY, 0)
                    set(Calendar.MINUTE, 1)
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                }
                val pendingIntent = dailyRefreshIntent(context)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                    // Non-wakeup: fires at/after midnight, or as soon as the device
                    // next wakes (e.g. screen on), which is when the widget is seen.
                    alarmManager.setAndAllowWhileIdle(
                        AlarmManager.RTC, next.timeInMillis, pendingIntent
                    )
                } else {
                    alarmManager.set(AlarmManager.RTC, next.timeInMillis, pendingIntent)
                }
            } catch (e: Exception) {
                e.printStackTrace()
            }
        }

        fun cancelDailyRefresh(context: Context) {
            try {
                val alarmManager =
                    context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
                alarmManager.cancel(dailyRefreshIntent(context))
            } catch (e: Exception) {
                e.printStackTrace()
            }
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            ACTION_DAILY_REFRESH,
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            Intent.ACTION_DATE_CHANGED -> refreshAll(context)
            else -> super.onReceive(context, intent)
        }
    }

    override fun onEnabled(context: Context) {
        super.onEnabled(context)
        scheduleDailyRefresh(context)
    }

    override fun onDisabled(context: Context) {
        super.onDisabled(context)
        cancelDailyRefresh(context)
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            updateSingleWidget(context, appWidgetManager, appWidgetId)
        }
        // Always keep the next midnight refresh armed (alarms are lost on reboot,
        // force-stop and app updates; every update path re-arms it).
        scheduleDailyRefresh(context)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        updateSingleWidget(context, appWidgetManager, appWidgetId)
    }

    private fun updateSingleWidget(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int
    ) {
        try {
            val views = RemoteViews(context.packageName, R.layout.card_minder_widget)
            val prefs = context.getSharedPreferences(CardMinderWidgetData.PREFS_NAME, Context.MODE_PRIVATE)

            // 1. Card Count Header (Display count number only, matching in-app pill)
            val totalCards = prefs.getInt("total_cards", 0)
            views.setTextViewText(R.id.widget_cards_count_label, "$totalCards")

            // 2. Header Title: Visible across all sizes
            views.setViewVisibility(R.id.widget_title, View.VISIBLE)

            // 3. Bind Remote Adapter for Scrollable ListView
            val serviceIntent = Intent(context, CardMinderWidgetService::class.java).apply {
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                data = Uri.parse(toUri(Intent.URI_INTENT_SCHEME))
            }
            views.setRemoteAdapter(R.id.widget_cards_list, serviceIntent)
            views.setEmptyView(R.id.widget_cards_list, R.id.widget_empty_container)

            // 4. Pending Intents to launch CardMinder MainActivity
            val listClickIntent = Intent(context, MainActivity::class.java).apply {
                action = "es.antonborri.home_widget.action.LAUNCH"
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val listFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val listPendingIntent = PendingIntent.getActivity(
                context,
                0,
                listClickIntent,
                listFlags
            )
            views.setPendingIntentTemplate(R.id.widget_cards_list, listPendingIntent)

            // General PendingIntent for clicking header / empty container to open home
            val generalClickIntent = Intent(context, MainActivity::class.java).apply {
                action = "es.antonborri.home_widget.action.LAUNCH"
                data = Uri.parse("cardminder://home")
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val generalFlags = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val generalPendingIntent = PendingIntent.getActivity(
                context,
                1,
                generalClickIntent,
                generalFlags
            )
            views.setOnClickPendingIntent(R.id.widget_header, generalPendingIntent)
            views.setOnClickPendingIntent(R.id.widget_empty_container, generalPendingIntent)

            // 5. Update widget and notify data change to refresh ListView
            appWidgetManager.updateAppWidget(appWidgetId, views)
            appWidgetManager.notifyAppWidgetViewDataChanged(appWidgetId, R.id.widget_cards_list)
        } catch (e: Exception) {
            e.printStackTrace()
        }
    }
}
