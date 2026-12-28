package com.bharneyjb.pebbly

import android.app.Application
import android.content.ContentProvider
import android.content.ContentValues
import android.content.Intent
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Looper
import android.provider.CalendarContract
import android.speech.tts.TextToSpeech
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.shadows.ShadowContentResolver
import org.robolectric.shadows.ShadowTextToSpeech

/** Files, calendars and speech. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [26, 33, 36], application = Application::class)
class DeviceTest {
    private val context: Application = RuntimeEnvironment.getApplication()
    private val plan = Uri.parse("content://files/plan.ics")

    @Before
    fun setUp() {
        SharedFile.take()
        shadowOf(context.contentResolver)
            .registerInputStreamSupplier(plan) { "BEGIN:VCALENDAR".byteInputStream() }
        shadowOf(context.packageManager).apply {
            val app = android.content.ComponentName(context, MainActivity::class.java)
            addActivityIfNotPresent(app)
            addIntentFilterForActivity(
                app,
                android.content.IntentFilter(Intent.ACTION_MAIN).apply {
                    addCategory(Intent.CATEGORY_LAUNCHER)
                },
            )
        }
    }

    private fun open(intent: Intent): Map<String, Any>? {
        val activity = Robolectric.buildActivity(OpenFileActivity::class.java, intent).create().get()
        repeat(100) {
            if (activity.isFinishing) return@repeat
            Thread.sleep(20)
            shadowOf(Looper.getMainLooper()).idle()
        }
        assertTrue(activity.isFinishing)
        val next = shadowOf(activity).nextStartedActivity
        assertEquals(MainActivity::class.java.name, next.component?.className)
        return SharedFile.take()
    }

    private fun text(file: Map<String, Any>?) = String(file!!["bytes"] as ByteArray)

    @Test
    fun `takes files and text from other apps`() {
        assertEquals("BEGIN:VCALENDAR", text(open(Intent(Intent.ACTION_VIEW, plan))))
        val sent = Intent(Intent.ACTION_SEND).putExtra(Intent.EXTRA_STREAM, plan)
        assertEquals("BEGIN:VCALENDAR", text(open(sent)))
        val words = Intent(Intent.ACTION_SEND).putExtra(Intent.EXTRA_TEXT, "Milk")
        assertEquals("Milk", text(open(words)))
    }

    @Test
    fun `gives up on files that are far too big`() {
        shadowOf(context.contentResolver)
            .registerInputStreamSupplier(plan) { ByteArray(6 * 1024 * 1024).inputStream() }
        assertNull(SharedFile.read(context.contentResolver, plan))
    }

    @Test
    fun `reads events except declined and cancelled ones`() {
        ShadowContentResolver.registerProviderInternal(
            CalendarContract.AUTHORITY,
            FakeCalendars(
                listOf(
                    arrayOf(1L, "Class", "Notes", 1_000L, 0, null, 0),
                    arrayOf(2L, "Holiday", null, 1_798_502_400_000L, 1, 1, 0),
                    arrayOf(3L, "Cancelled", null, 1_000L, 0, 2, 0),
                    arrayOf(4L, "Declined", null, 1_000L, 0, 1, 2),
                ),
            ),
        )
        assertEquals(
            listOf(
                mapOf("id" to "1", "title" to "Class", "notes" to "Notes", "start" to 1_000L, "day" to null),
                mapOf(
                    "id" to "2",
                    "title" to "Holiday",
                    "notes" to "",
                    "start" to 1_798_502_400_000L,
                    "day" to "2026-12-29",
                ),
            ),
            PhoneCalendars.events(context, "7", 0, 10),
        )
    }

    @Test
    fun `reads each part aloud and says when it is done`() {
        val news = mutableListOf<Pair<String, Map<String, Int>>>()
        val voice = Voice(context) { what, about -> news += what to about }
        var started: Boolean? = null
        voice.speak(listOf("One", "Two"), run = 7, speed = 1.25f) { started = it }
        val engine = ShadowTextToSpeech.getLastTextToSpeechInstance()
        assertNotNull(engine)
        shadowOf(engine).onInitListener.onInit(TextToSpeech.SUCCESS)
        repeat(5) { shadowOf(Looper.getMainLooper()).idle() }
        assertEquals(true, started)
        assertEquals(listOf("One", "Two"), shadowOf(engine).spokenTextList)
        assertEquals(
            listOf(
                "speaking" to mapOf("run" to 7, "part" to 0),
                "speaking" to mapOf("run" to 7, "part" to 1),
                "spoken" to mapOf("run" to 7),
            ),
            news,
        )
        voice.close()
        assertTrue(shadowOf(engine).isShutdown)
    }

    private class FakeCalendars(private val rows: List<Array<Any?>>) : ContentProvider() {
        override fun onCreate() = true

        override fun query(
            uri: Uri,
            projection: Array<out String>?,
            selection: String?,
            selectionArgs: Array<out String>?,
            sortOrder: String?,
        ): Cursor = MatrixCursor(projection).apply { rows.forEach(::addRow) }

        override fun getType(uri: Uri): String? = null
        override fun insert(uri: Uri, values: ContentValues?): Uri? = null
        override fun delete(uri: Uri, selection: String?, args: Array<out String>?) = 0
        override fun update(uri: Uri, values: ContentValues?, selection: String?, args: Array<out String>?) = 0
    }
}
