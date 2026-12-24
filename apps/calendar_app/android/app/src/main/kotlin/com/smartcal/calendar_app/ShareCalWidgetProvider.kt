package com.smartcal.calendar_app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews

class ShareCalWidgetProvider : AppWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            updateWidget(context, appWidgetManager, appWidgetId)
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        updateWidget(context, appWidgetManager, appWidgetId)
    }

    companion object {
        fun updateAllWidgets(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val ids = manager.getAppWidgetIds(
                ComponentName(context, ShareCalWidgetProvider::class.java)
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
            val title = prefs.getString("title", "ShareCal") ?: "ShareCal"
            val summary = prefs.getString("summary", "오늘 일정을 확인하세요") ?: ""
            val rawBody = prefs.getString("body", "ShareCal 앱을 열어 오늘 일정을 동기화하세요.") ?: ""
            val pomodoroStatus = prefs.getString("pomodoroStatus", "") ?: ""
            val todayShift = prefs.getString("todayShift", "") ?: ""
            val topDday = (prefs.getString("ddayBody", "") ?: "")
                .split("\n")
                .firstOrNull { it.isNotBlank() } ?: ""

            // 기기(스마트폰 2x2 / 4x2 · 폴더블 · 태블릿 4x3+) 위젯 크기에 맞춘 동적 줄 수 최적화
            val options = appWidgetManager.getAppWidgetOptions(appWidgetId)
            val minHeightDp = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 110)
            val maxLines = when {
                minHeightDp < 100 -> 2
                minHeightDp < 180 -> 4
                else -> 8
            }
            val merged = mutableListOf<String>()
            if (todayShift.isNotBlank()) merged.add(todayShift)
            if (topDday.isNotBlank()) merged.add(topDday)
            merged.addAll(rawBody.split("\n").filter { it.isNotBlank() })
            val bodyLines = merged.take(maxLines).joinToString("\n")

            val views = RemoteViews(context.packageName, R.layout.sharecal_widget)
            views.setTextViewText(R.id.widget_title, title)
            views.setTextViewText(R.id.widget_summary, summary)
            views.setTextViewText(R.id.widget_body, bodyLines.ifEmpty { rawBody })

            if (pomodoroStatus.isNotEmpty()) {
                views.setViewVisibility(R.id.widget_pomodoro, View.VISIBLE)
                views.setTextViewText(R.id.widget_pomodoro, pomodoroStatus)
            } else {
                views.setViewVisibility(R.id.widget_pomodoro, View.GONE)
            }

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pendingIntent = PendingIntent.getActivity(
                context,
                0,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_root, pendingIntent)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
