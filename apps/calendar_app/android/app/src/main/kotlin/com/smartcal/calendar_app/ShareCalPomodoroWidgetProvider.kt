package com.smartcal.calendar_app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.RemoteViews

/** ⏱ 포모도로 집중 타이머 전용 Android 홈 위젯 */
class ShareCalPomodoroWidgetProvider : AppWidgetProvider() {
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
                ComponentName(context, ShareCalPomodoroWidgetProvider::class.java)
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
            val status = prefs.getString("pomodoroStatus", "") ?: ""
            val remaining = prefs.getString("pomodoroRemaining", "") ?: ""
            val running = prefs.getBoolean("pomodoroRunning", false)

            val views = RemoteViews(context.packageName, R.layout.sharecal_pomodoro_widget)
            views.setTextViewText(
                R.id.pomo_widget_badge,
                if (running) "진행 중" else if (status.isNotEmpty()) "일시정지" else "대기 중"
            )
            views.setTextViewText(
                R.id.pomo_widget_time,
                if (remaining.isNotEmpty()) remaining else "25:00"
            )
            views.setTextViewText(
                R.id.pomo_widget_status,
                if (status.isNotEmpty()) status else "탭하여 ShareCal 포모도로 집중 타이머 시작"
            )

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pendingIntent = PendingIntent.getActivity(
                context,
                102,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.pomo_widget_root, pendingIntent)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
