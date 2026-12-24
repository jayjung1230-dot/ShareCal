package com.smartcal.calendar_app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

/** 🎂 기념일 · D-Day 카운트다운 전용 Android 홈 위젯 */
class ShareCalDdayWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            updateWidget(context, appWidgetManager, appWidgetId)
        }
    }

    companion object {
        fun updateAllWidgets(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, ShareCalDdayWidgetProvider::class.java)
            )
            for (id in ids) {
                updateWidget(context, manager, id)
            }
        }

        private fun updateWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int
        ) {
            val prefs = context.getSharedPreferences("sharecal_widget", Context.MODE_PRIVATE)
            val rawDdays = prefs.getString("ddayBody", "") ?: ""
            val lines = rawDdays.split("\n").filter { it.isNotBlank() }

            val views = RemoteViews(context.packageName, R.layout.sharecal_dday_widget)
            views.setTextViewText(R.id.dday_widget_title, "🎂 기념일 · D-Day")
            views.setTextViewText(
                R.id.dday_widget_count,
                if (lines.isEmpty()) "등록 대기" else "TOP ${lines.size}"
            )
            views.setTextViewText(
                R.id.dday_widget_body,
                if (lines.isEmpty()) "ShareCal에서 기념일이나 D-Day 일정을 등록하면 여기에 카운트다운이 표시됩니다."
                else lines.take(4).joinToString("\n")
            )

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pendingIntent = PendingIntent.getActivity(
                context,
                101,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.dday_widget_root, pendingIntent)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
