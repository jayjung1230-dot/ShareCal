package com.smartcal.calendar_app

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.CalendarContract
import android.provider.ContactsContract
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationCompat
import androidx.core.content.ContextCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    private val contactsChannelName = "com.smartcal/contacts"
    private val nativeChannelName = "com.smartcal/native"
    private val requestContactsCode = 4101
    private val requestCalendarCode = 4102
    private val requestNotifCode = 4103
    private var pendingContactsResult: MethodChannel.Result? = null
    private var pendingCalendarResult: MethodChannel.Result? = null
    private val scheduledRunnables = mutableMapOf<String, Runnable>()
    private val mainHandler = Handler(Looper.getMainLooper())

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, contactsChannelName)
            .setMethodCallHandler { call, result ->
                if (call.method == "getContacts") {
                    if (ContextCompat.checkSelfPermission(this, Manifest.permission.READ_CONTACTS)
                        == PackageManager.PERMISSION_GRANTED
                    ) {
                        result.success(readContactsList())
                    } else {
                        pendingContactsResult = result
                        ActivityCompat.requestPermissions(
                            this,
                            arrayOf(Manifest.permission.READ_CONTACTS),
                            requestContactsCode
                        )
                    }
                } else {
                    result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, nativeChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getDeviceCalendarsAndEvents" -> {
                        if (ContextCompat.checkSelfPermission(this, Manifest.permission.READ_CALENDAR)
                            == PackageManager.PERMISSION_GRANTED
                        ) {
                            result.success(readDeviceCalendarsAndEvents())
                        } else {
                            pendingCalendarResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.READ_CALENDAR, Manifest.permission.WRITE_CALENDAR),
                                requestCalendarCode
                            )
                        }
                    }
                    "scheduleLocalNotification" -> {
                        val args = call.arguments as? Map<*, *>
                        val id = args?.get("id")?.toString() ?: System.currentTimeMillis().toString()
                        val title = args?.get("title")?.toString() ?: "ShareCal 알림"
                        val body = args?.get("body")?.toString() ?: ""
                        val delaySec = (args?.get("delaySeconds") as? Number)?.toDouble() ?: 2.0
                        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
                            ContextCompat.checkSelfPermission(this, Manifest.permission.POST_NOTIFICATIONS)
                            != PackageManager.PERMISSION_GRANTED
                        ) {
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                requestNotifCode
                            )
                        }
                        scheduleNotification(id, title, body, delaySec)
                        result.success(true)
                    }
                    "cancelNotificationsByPrefix" -> {
                        val args = call.arguments as? Map<*, *>
                        val prefix = args?.get("prefix")?.toString() ?: ""
                        cancelNotificationsByPrefix(prefix)
                        result.success(true)
                    }
                    "cancelAllNotifications" -> {
                        scheduledRunnables.values.forEach { mainHandler.removeCallbacks(it) }
                        scheduledRunnables.clear()
                        (getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager).cancelAll()
                        result.success(true)
                    }
                    "shareNative" -> {
                        val args = call.arguments as? Map<*, *>
                        val text = args?.get("text")?.toString() ?: ""
                        val sendIntent = Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_TEXT, text)
                        }
                        startActivity(Intent.createChooser(sendIntent, "일정 공유하기"))
                        result.success(true)
                    }
                    "saveSecureValue" -> {
                        val args = call.arguments as? Map<*, *>
                        val key = args?.get("key")?.toString() ?: ""
                        val value = args?.get("value")?.toString() ?: ""
                        val prefs = getSharedPreferences("smartcal_oauth_secure", Context.MODE_PRIVATE)
                        prefs.edit().putString(key, value).apply()
                        result.success(true)
                    }
                    "readSecureValue" -> {
                        val args = call.arguments as? Map<*, *>
                        val key = args?.get("key")?.toString() ?: ""
                        val prefs = getSharedPreferences("smartcal_oauth_secure", Context.MODE_PRIVATE)
                        result.success(prefs.getString(key, null))
                    }
                    "deleteSecureValue" -> {
                        val args = call.arguments as? Map<*, *>
                        val key = args?.get("key")?.toString() ?: ""
                        val prefs = getSharedPreferences("smartcal_oauth_secure", Context.MODE_PRIVATE)
                        prefs.edit().remove(key).apply()
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun scheduleNotification(id: String, title: String, body: String, delaySeconds: Double) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val channelId = "smartcal_reminders"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel(channelId, "일정 및 할 일 미리 알림", NotificationManager.IMPORTANCE_HIGH)
            nm.createNotificationChannel(ch)
        }
        scheduledRunnables.remove(id)?.let { mainHandler.removeCallbacks(it) }
        val runnable = Runnable {
            scheduledRunnables.remove(id)
            val notif = NotificationCompat.Builder(this, channelId)
                .setSmallIcon(android.R.drawable.ic_menu_my_calendar)
                .setContentTitle(title)
                .setContentText(body)
                .setPriority(NotificationCompat.PRIORITY_HIGH)
                .setAutoCancel(true)
                .build()
            nm.notify(id.hashCode(), notif)
        }
        scheduledRunnables[id] = runnable
        mainHandler.postDelayed(runnable, (delaySeconds * 1000.0).toLong().coerceAtLeast(500L))
    }

    private fun cancelNotificationsByPrefix(prefix: String) {
        if (prefix.isEmpty()) return
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val keys = scheduledRunnables.keys.filter { it.startsWith(prefix) }
        for (k in keys) {
            scheduledRunnables.remove(k)?.let { mainHandler.removeCallbacks(it) }
            nm.cancel(k.hashCode())
        }
    }

    private fun readDeviceCalendarsAndEvents(): Map<String, Any> {
        val calendars = mutableListOf<Map<String, Any>>()
        val events = mutableListOf<Map<String, Any>>()
        try {
            val calCursor = contentResolver.query(
                CalendarContract.Calendars.CONTENT_URI,
                arrayOf(
                    CalendarContract.Calendars._ID,
                    CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
                    CalendarContract.Calendars.ACCOUNT_NAME
                ),
                null, null, null
            )
            calCursor?.use {
                while (it.moveToNext()) {
                    val id = it.getLong(0).toString()
                    val name = it.getString(1) ?: "기본 달력"
                    val account = it.getString(2) ?: "Local"
                    calendars.add(
                        mapOf(
                            "id" to "ek_$id",
                            "rawId" to id,
                            "name" to "$name ($account)",
                            "sourceTitle" to account
                        )
                    )
                }
            }

            val evCursor = contentResolver.query(
                CalendarContract.Events.CONTENT_URI,
                arrayOf(
                    CalendarContract.Events._ID,
                    CalendarContract.Events.CALENDAR_ID,
                    CalendarContract.Events.TITLE,
                    CalendarContract.Events.ALL_DAY,
                    CalendarContract.Events.DTSTART,
                    CalendarContract.Events.DTEND,
                    CalendarContract.Events.EVENT_LOCATION,
                    CalendarContract.Events.DESCRIPTION
                ),
                null, null, CalendarContract.Events.DTSTART + " DESC LIMIT 120"
            )
            evCursor?.use {
                while (it.moveToNext()) {
                    val id = it.getLong(0).toString()
                    val calId = it.getLong(1).toString()
                    val title = it.getString(2) ?: "(제목 없음)"
                    val allDay = it.getInt(3) == 1
                    val startMs = it.getLong(4)
                    val endMs = if (it.isNull(5)) startMs + 3600000L else it.getLong(5)
                    val loc = it.getString(6) ?: ""
                    val desc = it.getString(7) ?: ""
                    events.add(
                        mapOf(
                            "id" to "ek_ev_$id",
                            "calendarId" to "ek_$calId",
                            "title" to title,
                            "isAllDay" to allDay,
                            "startAtMs" to startMs,
                            "endAtMs" to endMs,
                            "location" to loc,
                            "notes" to desc
                        )
                    )
                }
            }
        } catch (_: Exception) {}
        return mapOf("granted" to true, "calendars" to calendars, "events" to events)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode == requestContactsCode) {
            val res = pendingContactsResult ?: return
            pendingContactsResult = null
            if (grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED) {
                res.success(readContactsList())
            } else {
                res.error("PERMISSION_DENIED", "연락처 접근 권한이 거부되었습니다.", null)
            }
        } else if (requestCode == requestCalendarCode) {
            val res = pendingCalendarResult ?: return
            pendingCalendarResult = null
            if (grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED) {
                res.success(readDeviceCalendarsAndEvents())
            } else {
                res.success(mapOf("granted" to false, "calendars" to emptyList<Any>(), "events" to emptyList<Any>()))
            }
        }
    }

    private fun readContactsList(): List<Map<String, String>> {
        val contacts = mutableListOf<Map<String, String>>()
        val cursor = contentResolver.query(
            ContactsContract.CommonDataKinds.Phone.CONTENT_URI,
            arrayOf(
                ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME,
                ContactsContract.CommonDataKinds.Phone.NUMBER
            ),
            null,
            null,
            ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME + " ASC"
        )
        cursor?.use {
            val nameIdx = it.getColumnIndex(ContactsContract.CommonDataKinds.Phone.DISPLAY_NAME)
            val numIdx = it.getColumnIndex(ContactsContract.CommonDataKinds.Phone.NUMBER)
            while (it.moveToNext()) {
                val name = if (nameIdx >= 0) it.getString(nameIdx) ?: "" else ""
                val phone = if (numIdx >= 0) it.getString(numIdx) ?: "" else ""
                if (phone.isNotBlank()) {
                    contacts.add(
                        mapOf(
                            "name" to (if (name.isBlank()) phone else name),
                            "phone" to phone
                        )
                    )
                }
            }
        }
        return contacts
    }
}
