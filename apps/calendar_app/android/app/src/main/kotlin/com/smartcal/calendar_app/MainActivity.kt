package com.smartcal.calendar_app

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ClipData
import android.content.ContentUris
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.provider.CalendarContract
import android.provider.ContactsContract
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.File
import java.util.Calendar
import java.util.TimeZone

class MainActivity : FlutterActivity() {
    private val contactsChannelName = "com.smartcal/contacts"
    private val nativeChannelName = "com.smartcal/native"
    private val requestContactsCode = 4101
    private val requestCalendarCode = 4102
    private val requestNotifCode = 4103
    private var pendingContactsResult: MethodChannel.Result? = null
    private var pendingCalendarResult: MethodChannel.Result? = null
    private var pendingOAuthResult: MethodChannel.Result? = null
    private var pendingOAuthScheme: String? = null

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val uri = intent.data
        val expectedScheme = pendingOAuthScheme
        if (uri != null && expectedScheme != null && uri.scheme == expectedScheme) {
            val res = pendingOAuthResult
            pendingOAuthResult = null
            pendingOAuthScheme = null
            res?.success(uri.toString())
        }
    }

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
                    "createDeviceEvent" -> {
                        val args = call.arguments as? Map<*, *>
                        if (args == null) {
                            result.success(false)
                        } else if (ContextCompat.checkSelfPermission(this, Manifest.permission.WRITE_CALENDAR)
                            != PackageManager.PERMISSION_GRANTED
                        ) {
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.READ_CALENDAR, Manifest.permission.WRITE_CALENDAR),
                                requestCalendarCode
                            )
                            result.success(false)
                        } else {
                            result.success(writeDeviceCalendarEvent(args))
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
                        schedulePersistentAlarm(id, title, body, delaySec)
                        result.success(true)
                    }
                    "cancelNotificationsByPrefix" -> {
                        val args = call.arguments as? Map<*, *>
                        val prefix = args?.get("prefix")?.toString() ?: ""
                        cancelAlarmsByPrefix(prefix)
                        result.success(true)
                    }
                    "cancelAllNotifications" -> {
                        cancelAllAlarms()
                        result.success(true)
                    }
                    "shareNative" -> {
                        val args = call.arguments as? Map<*, *>
                        val text = args?.get("text")?.toString() ?: ""
                        val imageBytes = args?.get("imageBytes") as? ByteArray
                        shareTextAndOptionalImage(text, imageBytes)
                        result.success(true)
                    }
                    "shareToTargetApp" -> {
                        val args = call.arguments as? Map<*, *>
                        val target = args?.get("target")?.toString() ?: ""
                        val text = args?.get("text")?.toString() ?: ""
                        val imageBytes = args?.get("imageBytes") as? ByteArray
                        result.success(shareToTargetApp(target, text, imageBytes))
                    }
                    "composeSms" -> {
                        val args = call.arguments as? Map<*, *>
                        val phones = (args?.get("phones") as? List<*>)?.mapNotNull { it?.toString() } ?: emptyList()
                        val body = args?.get("body")?.toString() ?: ""
                        result.success(openSmsComposer(phones, body))
                    }
                    "launchOAuthAndWaitRedirect" -> {
                        val args = call.arguments as? Map<*, *>
                        val authUrl = args?.get("authUrl")?.toString() ?: ""
                        val scheme = args?.get("callbackScheme")?.toString() ?: ""
                        if (authUrl.isEmpty() || scheme.isEmpty()) {
                            result.success(null)
                        } else {
                            pendingOAuthResult?.success(null)
                            pendingOAuthResult = result
                            pendingOAuthScheme = scheme
                            try {
                                val browserIntent = Intent(Intent.ACTION_VIEW, android.net.Uri.parse(authUrl))
                                startActivity(browserIntent)
                            } catch (_: Exception) {
                                pendingOAuthResult = null
                                pendingOAuthScheme = null
                                result.success(null)
                            }
                        }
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

    /// Google 메시지 · 삼성 메시지 · 기본 문자 앱 모두에서 본문이 정확히 채워지는 표준 ACTION_SENDTO 호출
    private fun openSmsComposer(phones: List<String>, body: String): Boolean {
        val joined = phones
            .map { it.replace(Regex("[^0-9+]"), "") }
            .filter { it.isNotEmpty() }
            .joinToString(";")
        if (joined.isEmpty()) return false

        val smstoIntent = Intent(Intent.ACTION_SENDTO).apply {
            data = android.net.Uri.parse("smsto:$joined")
            putExtra("sms_body", body)
            putExtra(Intent.EXTRA_TEXT, body)
        }
        if (tryStartActivity(smstoIntent)) return true

        // 일부 구형/커스텀 문자 앱 폴백: sms: 스킴 + address/sms_body Extra
        val smsFallback = Intent(Intent.ACTION_VIEW).apply {
            data = android.net.Uri.parse("sms:$joined")
            putExtra("address", joined)
            putExtra("sms_body", body)
            putExtra(Intent.EXTRA_TEXT, body)
        }
        return tryStartActivity(smsFallback)
    }

    /// 스마트 카드 PNG 이미지 + 텍스트 동시 네이티브 공유 (FileProvider)
    private fun shareTextAndOptionalImage(text: String, imageBytes: ByteArray?) {
        try {
            if (imageBytes != null && imageBytes.isNotEmpty()) {
                val cardFile = File(cacheDir, "ShareCal_Card.png")
                cardFile.writeBytes(imageBytes)
                val uri = FileProvider.getUriForFile(
                    this,
                    "$packageName.fileprovider",
                    cardFile
                )
                val sendIntent = Intent(Intent.ACTION_SEND).apply {
                    type = "image/png"
                    putExtra(Intent.EXTRA_STREAM, uri)
                    if (text.isNotBlank()) {
                        putExtra(Intent.EXTRA_TEXT, text)
                    }
                    clipData = ClipData.newRawUri("ShareCal Card", uri)
                    addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                }
                startActivity(Intent.createChooser(sendIntent, "ShareCal 일정 공유"))
                return
            }
        } catch (_: Exception) {
            // 이미지 공유 실패 시 텍스트 공유로 안전 폴백
        }

        val fallbackIntent = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, text)
        }
        startActivity(Intent.createChooser(fallbackIntent, "ShareCal 일정 공유"))
    }

    /// SNS/메신저 앱별 스토리 · 포스트 · 메시지 전용 Intent 직접 호출
    private fun shareToTargetApp(target: String, text: String, imageBytes: ByteArray?): Boolean {
        val packageNameForTarget = when {
            target.startsWith("instagram_") -> "com.instagram.android"
            target == "facebook_messenger" -> "com.facebook.orca"
            target.startsWith("facebook_") -> "com.facebook.katana"
            target.startsWith("threads_") -> "com.instagram.barcelona"
            target.startsWith("x_") -> "com.twitter.android"
            target == "kakao" -> "com.kakao.talk"
            target == "line" -> "jp.naver.line.android"
            else -> return false
        }

        if (!isPackageInstalled(packageNameForTarget)) {
            return false
        }

        val cardUri = writeCardImageToCacheUri(imageBytes)

        // 1) Instagram 스토리 (공식 ADD_TO_STORY Intent)
        if (target == "instagram_story" && cardUri != null) {
            val storyIntent = Intent("com.instagram.share.ADD_TO_STORY").apply {
                setDataAndType(cardUri, "image/png")
                `package` = "com.instagram.android"
                putExtra("top_background_color", "#E1EDE1")
                putExtra("bottom_background_color", "#CBD5E1")
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            grantUriPermission("com.instagram.android", cardUri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            if (tryStartActivity(storyIntent)) return true
        }

        // 2) Instagram 포스트(피드) (공식 ADD_TO_FEED 우선 -> ACTION_SEND image/png 폴백)
        if (target == "instagram_post" && cardUri != null) {
            val feedIntent = Intent("com.instagram.share.ADD_TO_FEED").apply {
                type = "image/png"
                putExtra(Intent.EXTRA_STREAM, cardUri)
                if (text.isNotBlank()) putExtra(Intent.EXTRA_TEXT, text)
                `package` = "com.instagram.android"
                clipData = ClipData.newRawUri("ShareCal Card", cardUri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            grantUriPermission("com.instagram.android", cardUri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            if (tryStartActivity(feedIntent)) return true
        }

        // 3) Facebook 스토리 (공식 ADD_TO_STORY Intent)
        if (target == "facebook_story" && cardUri != null) {
            val fbStoryIntent = Intent("com.facebook.stories.ADD_TO_STORY").apply {
                setDataAndType(cardUri, "image/png")
                `package` = "com.facebook.katana"
                putExtra("com.facebook.platform.extra.APPLICATION_ID", packageName)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            grantUriPermission("com.facebook.katana", cardUri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            if (tryStartActivity(fbStoryIntent)) return true
        }

        // 4) 텍스트 중심 타깃(Instagram DM, Threads/X 텍스트 포스트, DM)
        val preferTextOnly = target == "instagram_dm" ||
            target == "threads_post" ||
            target == "threads_dm" ||
            target == "x_post" ||
            target == "x_dm"

        if (preferTextOnly) {
            val textIntent = Intent(Intent.ACTION_SEND).apply {
                type = "text/plain"
                putExtra(Intent.EXTRA_TEXT, text)
                `package` = packageNameForTarget
            }
            if (tryStartActivity(textIntent)) return true
        }

        // 5) 이미지 + 텍스트 공유 (포스트, 카드 공유, Messenger, 카카오톡, LINE 등)
        if (cardUri != null) {
            val mediaIntent = Intent(Intent.ACTION_SEND).apply {
                type = "image/png"
                putExtra(Intent.EXTRA_STREAM, cardUri)
                if (text.isNotBlank()) putExtra(Intent.EXTRA_TEXT, text)
                `package` = packageNameForTarget
                clipData = ClipData.newRawUri("ShareCal Card", cardUri)
                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
            }
            grantUriPermission(packageNameForTarget, cardUri, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            if (tryStartActivity(mediaIntent)) return true
        }

        // 6) 최후 폴백: 해당 패키지로 text/plain 직접 공유
        val textFallback = Intent(Intent.ACTION_SEND).apply {
            type = "text/plain"
            putExtra(Intent.EXTRA_TEXT, text)
            `package` = packageNameForTarget
        }
        return tryStartActivity(textFallback)
    }

    private fun writeCardImageToCacheUri(imageBytes: ByteArray?): android.net.Uri? {
        if (imageBytes == null || imageBytes.isEmpty()) return null
        return try {
            val cardFile = File(cacheDir, "ShareCal_Card.png")
            cardFile.writeBytes(imageBytes)
            FileProvider.getUriForFile(this, "$packageName.fileprovider", cardFile)
        } catch (_: Exception) {
            null
        }
    }

    private fun isPackageInstalled(pkg: String): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                packageManager.getPackageInfo(pkg, PackageManager.PackageInfoFlags.of(0))
            } else {
                @Suppress("DEPRECATION")
                packageManager.getPackageInfo(pkg, 0)
            }
            true
        } catch (_: Exception) {
            false
        }
    }

    private fun tryStartActivity(intent: Intent): Boolean {
        return try {
            if (intent.resolveActivity(packageManager) != null) {
                startActivity(intent)
                true
            } else {
                false
            }
        } catch (_: Exception) {
            false
        }
    }

    /// 백그라운드/Doze 모드에서도 유지되는 AlarmManager 기반 로컬 알림 예약
    private fun schedulePersistentAlarm(id: String, title: String, body: String, delaySeconds: Double) {
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val ch = NotificationChannel(
                ReminderReceiver.CHANNEL_ID,
                "일정 및 할 일 미리 알림",
                NotificationManager.IMPORTANCE_HIGH
            )
            nm.createNotificationChannel(ch)
        }

        val triggerAtMs = System.currentTimeMillis() + (delaySeconds * 1000.0).toLong().coerceAtLeast(500L)
        val intent = Intent(this, ReminderReceiver::class.java).apply {
            putExtra(ReminderReceiver.EXTRA_ID, id)
            putExtra(ReminderReceiver.EXTRA_TITLE, title)
            putExtra(ReminderReceiver.EXTRA_BODY, body)
        }
        val pi = PendingIntent.getBroadcast(
            this,
            id.hashCode(),
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        alarmManager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, triggerAtMs, pi)

        val prefs = getSharedPreferences(ReminderReceiver.PREFS_ALARMS, Context.MODE_PRIVATE)
        val stored = prefs.getStringSet(ReminderReceiver.KEY_IDS, emptySet())?.toMutableSet() ?: mutableSetOf()
        stored.add(id)
        prefs.edit().putStringSet(ReminderReceiver.KEY_IDS, stored).apply()
    }

    private fun cancelAlarmsByPrefix(prefix: String) {
        if (prefix.isEmpty()) return
        val prefs = getSharedPreferences(ReminderReceiver.PREFS_ALARMS, Context.MODE_PRIVATE)
        val stored = prefs.getStringSet(ReminderReceiver.KEY_IDS, emptySet())?.toMutableSet() ?: mutableSetOf()
        val matched = stored.filter { it.startsWith(prefix) }
        val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        for (id in matched) {
            val intent = Intent(this, ReminderReceiver::class.java)
            val pi = PendingIntent.getBroadcast(
                this,
                id.hashCode(),
                intent,
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
            )
            if (pi != null) {
                alarmManager.cancel(pi)
                pi.cancel()
            }
            nm.cancel(id.hashCode())
            stored.remove(id)
        }
        prefs.edit().putStringSet(ReminderReceiver.KEY_IDS, stored).apply()
    }

    private fun cancelAllAlarms() {
        val prefs = getSharedPreferences(ReminderReceiver.PREFS_ALARMS, Context.MODE_PRIVATE)
        val stored = prefs.getStringSet(ReminderReceiver.KEY_IDS, emptySet()) ?: emptySet()
        val alarmManager = getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val nm = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager

        for (id in stored) {
            val intent = Intent(this, ReminderReceiver::class.java)
            val pi = PendingIntent.getBroadcast(
                this,
                id.hashCode(),
                intent,
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
            )
            if (pi != null) {
                alarmManager.cancel(pi)
                pi.cancel()
            }
        }
        nm.cancelAll()
        prefs.edit().remove(ReminderReceiver.KEY_IDS).apply()
    }

    /// 안드로이드 기기 기본 달력(CalendarContract)에 새 일정 및 미리 알림 역저장
    private fun writeDeviceCalendarEvent(args: Map<*, *>): Boolean {
        try {
            val targetCalId = findPrimaryWritableCalendarId() ?: return false
            val title = args["title"]?.toString()?.takeIf { it.isNotBlank() } ?: "(제목 없음)"
            val isAllDay = args["isAllDay"] as? Boolean ?: false
            val startAtMs = (args["startAtMs"] as? Number)?.toLong() ?: System.currentTimeMillis()
            val rawEndMs = (args["endAtMs"] as? Number)?.toLong() ?: (startAtMs + 3600_000L)
            val endAtMs = if (rawEndMs <= startAtMs) startAtMs + 3600_000L else rawEndMs
            val location = args["location"]?.toString() ?: ""
            val notes = args["notes"]?.toString() ?: ""

            val values = ContentValues().apply {
                put(CalendarContract.Events.CALENDAR_ID, targetCalId)
                put(CalendarContract.Events.TITLE, title)
                put(CalendarContract.Events.ALL_DAY, if (isAllDay) 1 else 0)
                put(CalendarContract.Events.DTSTART, startAtMs)
                put(CalendarContract.Events.DTEND, endAtMs)
                put(CalendarContract.Events.EVENT_TIMEZONE, TimeZone.getDefault().id)
                if (location.isNotBlank()) put(CalendarContract.Events.EVENT_LOCATION, location)
                if (notes.isNotBlank()) put(CalendarContract.Events.DESCRIPTION, notes)
            }

            val insertedUri = contentResolver.insert(CalendarContract.Events.CONTENT_URI, values)
                ?: return false
            val eventId = insertedUri.lastPathSegment?.toLongOrNull()

            val reminders = args["reminderMinutes"] as? List<*>
            if (eventId != null && reminders != null) {
                for (rem in reminders) {
                    val mins = (rem as? Number)?.toInt() ?: continue
                    val remValues = ContentValues().apply {
                        put(CalendarContract.Reminders.EVENT_ID, eventId)
                        put(CalendarContract.Reminders.MINUTES, mins.coerceAtLeast(0))
                        put(CalendarContract.Reminders.METHOD, CalendarContract.Reminders.METHOD_ALERT)
                    }
                    contentResolver.insert(CalendarContract.Reminders.CONTENT_URI, remValues)
                }
            }
            return true
        } catch (_: Exception) {
            return false
        }
    }

    private fun findPrimaryWritableCalendarId(): Long? {
        val projection = arrayOf(
            CalendarContract.Calendars._ID,
            CalendarContract.Calendars.IS_PRIMARY,
            CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL
        )
        var fallbackId: Long? = null
        val cursor = contentResolver.query(
            CalendarContract.Calendars.CONTENT_URI,
            projection,
            "${CalendarContract.Calendars.CALENDAR_ACCESS_LEVEL} >= ?",
            arrayOf(CalendarContract.Calendars.CAL_ACCESS_CONTRIBUTOR.toString()),
            null
        )
        cursor?.use {
            while (it.moveToNext()) {
                val id = it.getLong(0)
                val isPrimary = !it.isNull(1) && it.getInt(1) == 1
                if (isPrimary) return id
                if (fallbackId == null) fallbackId = id
            }
        }
        return fallbackId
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
                    CalendarContract.Calendars.ACCOUNT_NAME,
                    CalendarContract.Calendars.CALENDAR_COLOR
                ),
                null, null, null
            )
            calCursor?.use {
                while (it.moveToNext()) {
                    val id = it.getLong(0).toString()
                    val name = it.getString(1) ?: "기본 달력"
                    val account = it.getString(2) ?: "Local"
                    val color = if (it.isNull(3)) null else it.getInt(3)
                    val calMap = mutableMapOf<String, Any>(
                        "id" to "ek_$id",
                        "rawId" to id,
                        "name" to "$name ($account)",
                        "sourceTitle" to account
                    )
                    if (color != null) calMap["colorValue"] = (color or 0xFF000000.toInt())
                    calendars.add(calMap)
                }
            }

            // CalendarContract.Instances로 과거 1년 ~ 미래 2년(총 3년) 구간의 모든 단일·반복 일정 전개 조회 (LIMIT 없음)
            val nowMs = System.currentTimeMillis()
            val startRangeMs = nowMs - 365L * 24 * 60 * 60 * 1000
            val endRangeMs = nowMs + 730L * 24 * 60 * 60 * 1000
            val instancesUri = CalendarContract.Instances.CONTENT_URI.buildUpon().apply {
                ContentUris.appendId(this, startRangeMs)
                ContentUris.appendId(this, endRangeMs)
            }.build()

            val utcCal = Calendar.getInstance(TimeZone.getTimeZone("UTC"))
            val localCal = Calendar.getInstance()
            val seenIds = HashSet<String>()

            val evCursor = contentResolver.query(
                instancesUri,
                arrayOf(
                    CalendarContract.Instances.EVENT_ID,
                    CalendarContract.Instances.CALENDAR_ID,
                    CalendarContract.Instances.TITLE,
                    CalendarContract.Instances.ALL_DAY,
                    CalendarContract.Instances.BEGIN,
                    CalendarContract.Instances.END,
                    CalendarContract.Instances.EVENT_LOCATION,
                    CalendarContract.Instances.DESCRIPTION
                ),
                "${CalendarContract.Instances.STATUS} != ?",
                arrayOf(CalendarContract.Events.STATUS_CANCELED.toString()),
                "${CalendarContract.Instances.BEGIN} ASC"
            )
            evCursor?.use {
                while (it.moveToNext()) {
                    val evId = it.getLong(0).toString()
                    val calId = it.getLong(1).toString()
                    val title = it.getString(2) ?: "(제목 없음)"
                    val allDay = it.getInt(3) == 1
                    val rawBeginMs = it.getLong(4)
                    val rawEndMs = if (it.isNull(5)) rawBeginMs + 3600000L else it.getLong(5)
                    val loc = it.getString(6) ?: ""
                    val desc = it.getString(7) ?: ""

                    var startMs = rawBeginMs
                    var endMs = rawEndMs
                    if (allDay) {
                        // Android 종일 일정은 UTC 00:00 기준 + 종료일 exclusive -> 로컬 날짜 00:00 ~ 23:59로 정확 보정
                        utcCal.timeInMillis = rawBeginMs
                        localCal.set(
                            utcCal.get(Calendar.YEAR),
                            utcCal.get(Calendar.MONTH),
                            utcCal.get(Calendar.DAY_OF_MONTH),
                            0, 0, 0
                        )
                        localCal.set(Calendar.MILLISECOND, 0)
                        startMs = localCal.timeInMillis

                        val inclusiveEndUtcMs = (rawEndMs - 1000L).coerceAtLeast(rawBeginMs)
                        utcCal.timeInMillis = inclusiveEndUtcMs
                        localCal.set(
                            utcCal.get(Calendar.YEAR),
                            utcCal.get(Calendar.MONTH),
                            utcCal.get(Calendar.DAY_OF_MONTH),
                            23, 59, 59
                        )
                        localCal.set(Calendar.MILLISECOND, 0)
                        endMs = localCal.timeInMillis
                    }

                    val uniqueId = "ek_ev_${evId}_$startMs"
                    if (!seenIds.add(uniqueId)) continue

                    events.add(
                        mapOf(
                            "id" to uniqueId,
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
