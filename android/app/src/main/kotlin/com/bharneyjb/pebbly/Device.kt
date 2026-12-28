package com.bharneyjb.pebbly

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ContentResolver
import android.content.ContentUris
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.provider.CalendarContract.Attendees
import android.provider.CalendarContract.Calendars
import android.provider.CalendarContract.Events
import android.provider.CalendarContract.Instances
import android.provider.OpenableColumns
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.IOException
import java.time.Instant
import java.time.ZoneOffset
import kotlin.concurrent.thread

/** Gives the app files, the phone's calendars and a voice. */
class Device(private val activity: Activity, messenger: BinaryMessenger) {
    private val channel = MethodChannel(messenger, "pebbly/device")
        .apply { setMethodCallHandler(::handle) }
    private val voice = Voice(activity) { method, about -> channel.invokeMethod(method, about) }

    /** Waits for someone to choose a file. */
    private var fileResult: MethodChannel.Result? = null

    /** Waits for someone to answer the calendar permission. */
    private var calendarResult: MethodChannel.Result? = null

    init {
        SharedFile.listener = { channel.invokeMethod("shared", null) }
    }

    fun close() {
        SharedFile.listener = null
        channel.setMethodCallHandler(null)
        voice.close()
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "takeShared" -> result.success(SharedFile.take())
            "pickFile" -> pickFile(result)
            "openLink" -> {
                try {
                    activity.startActivity(
                        Intent(Intent.ACTION_VIEW, Uri.parse(call.arguments as String)),
                    )
                } catch (_: ActivityNotFoundException) {
                    // A phone without a browser.
                }
                result.success(null)
            }
            "requestCalendars" -> requestCalendars(result)
            "calendars" -> result.success(
                if (canReadCalendars()) PhoneCalendars.all(activity) else null,
            )
            "events" -> result.success(
                if (canReadCalendars()) {
                    PhoneCalendars.events(
                        activity,
                        call.argument<String>("calendar")!!,
                        call.argument<Number>("from")!!.toLong(),
                        call.argument<Number>("to")!!.toLong(),
                    )
                } else {
                    null
                },
            )
            "speak" -> voice.speak(
                call.argument("parts")!!,
                call.argument<Number>("run")!!.toInt(),
                call.argument<Number>("speed")!!.toFloat(),
            ) { result.success(it) }
            "stopSpeaking" -> {
                voice.stop()
                result.success(null)
            }
            else -> result.notImplemented()
        }
    }

    // Files

    private fun pickFile(result: MethodChannel.Result) {
        fileResult?.success(null)
        fileResult = result
        // Phones disagree about what type a calendar file is, so allow any.
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT)
            .addCategory(Intent.CATEGORY_OPENABLE)
            .setType("*/*")
        try {
            activity.startActivityForResult(intent, PICK_FILE)
        } catch (_: ActivityNotFoundException) {
            fileResult = null
            result.error("file", "No app to choose files with", null)
        }
    }

    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        if (requestCode != PICK_FILE) return
        val result = fileResult ?: return
        fileResult = null
        val uri = data?.data.takeIf { resultCode == Activity.RESULT_OK }
        if (uri == null) {
            result.success(null)
            return
        }
        // The file may have to be downloaded first.
        thread {
            val file = SharedFile.read(activity.contentResolver, uri)
            activity.runOnUiThread {
                if (file == null) {
                    result.error("file", "Couldn't read the file", null)
                } else {
                    result.success(file)
                }
            }
        }
    }

    // Calendars

    private fun canReadCalendars() =
        activity.checkSelfPermission(Manifest.permission.READ_CALENDAR) ==
            PackageManager.PERMISSION_GRANTED

    private fun requestCalendars(result: MethodChannel.Result) {
        if (canReadCalendars()) {
            result.success(true)
            return
        }
        calendarResult?.success(false)
        calendarResult = result
        activity.requestPermissions(arrayOf(Manifest.permission.READ_CALENDAR), ASK_CALENDARS)
    }

    fun onRequestPermissionsResult(requestCode: Int) {
        if (requestCode != ASK_CALENDARS) return
        calendarResult?.success(canReadCalendars())
        calendarResult = null
    }

    private companion object {
        // MainActivity has 1.
        const val PICK_FILE = 2
        const val ASK_CALENDARS = 3
    }
}

/** Something another app opened or shared with this one, until the app asks for it. */
object SharedFile {
    private const val MAX_BYTES = 5 * 1024 * 1024
    private var waiting: Map<String, Any>? = null
    var listener: (() -> Unit)? = null

    fun put(file: Map<String, Any>) {
        waiting = file
        listener?.invoke()
    }

    fun take() = waiting.also { waiting = null }

    /** Null if it can't be read, or is far too big to be a plan. */
    fun read(resolver: ContentResolver, uri: Uri): Map<String, Any>? = try {
        val name = resolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)
            ?.use { if (it.moveToFirst()) it.getString(0) else null }
        val bytes = resolver.openInputStream(uri)?.use { input ->
            val buffer = java.io.ByteArrayOutputStream()
            val chunk = ByteArray(64 * 1024)
            while (buffer.size() <= MAX_BYTES) {
                val read = input.read(chunk)
                if (read == -1) break
                buffer.write(chunk, 0, read)
            }
            buffer.toByteArray()
        }
        if (bytes == null || bytes.size > MAX_BYTES) {
            null
        } else {
            mapOf("name" to (name ?: uri.lastPathSegment ?: ""), "bytes" to bytes)
        }
    } catch (_: IOException) {
        null
    } catch (_: SecurityException) {
        null
    }
}

/** Reads the calendars that the phone keeps, such as those of a Google account. */
object PhoneCalendars {
    fun all(context: Context): List<Map<String, String>> {
        val columns = arrayOf(
            Calendars._ID,
            Calendars.CALENDAR_DISPLAY_NAME,
            Calendars.ACCOUNT_NAME,
        )
        val found = mutableListOf<Map<String, String>>()
        context.contentResolver.query(
            Calendars.CONTENT_URI,
            columns,
            null,
            null,
            "${Calendars.IS_PRIMARY} DESC, ${Calendars.CALENDAR_DISPLAY_NAME}",
        )?.use {
            while (it.moveToNext()) {
                found += mapOf(
                    "id" to it.getLong(0).toString(),
                    "name" to (it.getString(1) ?: it.getString(2).orEmpty()),
                    "account" to it.getString(2).orEmpty(),
                )
            }
        }
        return found
    }

    /** Every day of every event between two times, without any that were declined. */
    fun events(context: Context, calendar: String, from: Long, to: Long): List<Map<String, Any?>> {
        val columns = arrayOf(
            Instances.EVENT_ID,
            Instances.TITLE,
            Instances.DESCRIPTION,
            Instances.BEGIN,
            Instances.ALL_DAY,
            Instances.STATUS,
            Instances.SELF_ATTENDEE_STATUS,
        )
        val uri = Instances.CONTENT_URI.buildUpon()
            .also { ContentUris.appendId(it, from) }
            .also { ContentUris.appendId(it, to) }
            .build()
        val found = mutableListOf<Map<String, Any?>>()
        context.contentResolver.query(
            uri,
            columns,
            "${Instances.CALENDAR_ID} = ?",
            arrayOf(calendar),
            Instances.BEGIN,
        )?.use {
            while (it.moveToNext()) {
                if (it.getInt(5) == Events.STATUS_CANCELED && !it.isNull(5)) continue
                if (it.getInt(6) == Attendees.ATTENDEE_STATUS_DECLINED) continue
                val start = it.getLong(3)
                val wholeDay = it.getInt(4) == 1
                found += mapOf(
                    "id" to it.getLong(0).toString(),
                    "title" to it.getString(1).orEmpty(),
                    "notes" to it.getString(2).orEmpty(),
                    "start" to start,
                    // These begin at midnight in UTC, wherever the phone is.
                    "day" to if (wholeDay) {
                        Instant.ofEpochMilli(start).atZone(ZoneOffset.UTC).toLocalDate().toString()
                    } else {
                        null
                    },
                )
            }
        }
        return found
    }
}
