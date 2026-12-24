package com.bharneyjb.pebbly

import android.app.AlarmManager
import android.app.Application
import android.app.Notification
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.os.Looper
import android.os.PowerManager
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.TextView
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import org.robolectric.shadows.ShadowSettings
import java.io.File
import java.time.Duration

/** What happens on the phone when a reminder is due. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [26, 33, 36], qualifiers = "w384dp-h854dp-xxhdpi", application = Application::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class ReminderTest {
    private val context: Application = RuntimeEnvironment.getApplication()
    private val notifications = context.getSystemService(NotificationManager::class.java)
    private val alarms = shadowOf(context.getSystemService(AlarmManager::class.java))
    private val alarm = Alarm(
        time = System.currentTimeMillis(),
        title = "Record a demo video",
        body = "A step towards Launch my portfolio",
    )
    private val reminder = Reminder(
        id = 7,
        color = 0xFF3056F5.toInt(),
        ring = true,
        alarms = listOf(alarm),
    )
    private val hour = 60 * 60 * 1000L

    @Before
    fun setUp() {
        shadowOf(context.packageManager).apply {
            val launch = Intent(Intent.ACTION_MAIN)
                .addCategory(Intent.CATEGORY_LAUNCHER)
                .setPackage(context.packageName)
            val app = android.content.ComponentName(context, MainActivity::class.java)
            addActivityIfNotPresent(app)
            addIntentFilterForActivity(
                app,
                android.content.IntentFilter(launch.action).apply {
                    addCategory(Intent.CATEGORY_LAUNCHER)
                },
            )
        }
        ShadowSettings.setCanDrawOverlays(true)
        if (android.os.Build.VERSION.SDK_INT >= 31) {
            org.robolectric.shadows.ShadowAlarmManager.setCanScheduleExactAlarms(true)
        }
    }

    @After
    fun tearDown() {
        ReminderPopup.close()
        idle(1000)
    }

    private fun idle(millis: Long) =
        shadowOf(Looper.getMainLooper()).idleFor(Duration.ofMillis(millis))

    private fun deliver(reminder: Reminder = this.reminder) {
        Reminders.schedule(context, reminder)
        ReminderReceiver().onReceive(
            context,
            ReminderReceiver.intent(context, ReminderReceiver.DUE, reminder.id),
        )
        idle(2000)
    }

    private val posted: Notification?
        get() = shadowOf(notifications).getNotification(reminder.id)

    /** The pop-up on screen, if there is one. */
    private val popup: ReminderPopupView?
        get() {
            val global = Class.forName("android.view.WindowManagerGlobal")
            val instance = global.getMethod("getInstance").invoke(null)
            val field = global.getDeclaredField("mViews").apply { isAccessible = true }
            return (field.get(instance) as List<*>).filterIsInstance<ReminderPopupView>()
                .firstOrNull()
        }

    private fun find(view: View, words: String): View? = when {
        view is TextView && view.text.toString() == words -> view
        view is ViewGroup ->
            (0 until view.childCount).firstNotNullOfOrNull { find(view.getChildAt(it), words) }
        else -> null
    }

    private fun importance() = notifications.getNotificationChannel(posted!!.channelId).importance

    @Test
    fun `sets an alarm, and again after a restart`() {
        Reminders.schedule(context, reminder)
        assertEquals(alarm.time, alarms.scheduledAlarms.single().triggerAtMs)
        assertEquals(listOf(reminder), Reminders.all(context))

        alarms.scheduledAlarms.clear()
        ReminderReceiver().onReceive(context, Intent(Intent.ACTION_BOOT_COMPLETED))
        assertEquals(alarm.time, alarms.scheduledAlarms.single().triggerAtMs)

        Reminders.cancel(context, reminder.id)
        assertTrue(alarms.scheduledAlarms.isEmpty())
        assertTrue(Reminders.all(context).isEmpty())
    }

    @Test
    fun `pops up over other apps, in place of the standard pop-up`() {
        deliver()
        assertNotNull(popup)
        assertNotNull(find(popup!!, alarm.title))
        assertEquals(NotificationManager.IMPORTANCE_DEFAULT, importance())
        assertNull(posted!!.fullScreenIntent)
        assertTrue(Reminders.all(context).isEmpty())
        // Then it waits with the other notifications.
        idle(31_000)
        assertNull(popup)
        assertNotNull(posted)
    }

    @Test
    fun `uses the standard pop-up without permission`() {
        ShadowSettings.setCanDrawOverlays(false)
        deliver()
        assertNull(popup)
        assertEquals(NotificationManager.IMPORTANCE_HIGH, importance())
        assertEquals(2, posted!!.actions.size)
    }

    @Test
    fun `fills the lock screen instead of popping up`() {
        shadowOf(context.getSystemService(android.app.KeyguardManager::class.java))
            .setKeyguardLocked(true)
        deliver()
        assertNull(popup)
        assertNotNull(posted!!.fullScreenIntent)
    }

    @Test
    fun `does not pop up while the screen is off or Do Not Disturb is on`() {
        val power = shadowOf(context.getSystemService(PowerManager::class.java))
        power.turnScreenOn(false)
        deliver()
        assertNull(popup)
        power.turnScreenOn(true)
        shadowOf(notifications).setNotificationPolicyAccessGranted(true)
        notifications.setInterruptionFilter(NotificationManager.INTERRUPTION_FILTER_PRIORITY)
        deliver()
        assertNull(popup)
    }

    @Test
    fun `answering opens the app with the choice`() {
        deliver()
        find(popup!!, "Done")!!.performClick()
        idle(1000)
        val opened = shadowOf(context).nextStartedActivity
        assertEquals(7 to "done", ReminderNotification.choiceIn(opened))
        assertNull(popup)
    }

    @Test
    fun `a new reminder replaces the last, and cancelling closes it`() {
        deliver(reminder.copy(id = 8, ring = false))
        deliver()
        assertNotNull(find(popup!!, alarm.title))
        Reminders.cancel(context, 8)
        idle(1000)
        assertNotNull(popup)
        Reminders.cancel(context, 7)
        idle(1000)
        assertNull(popup)
        assertNull(posted)
    }

    @Test
    fun `sets the next alarm when one goes off`() {
        val next = alarm.copy(time = alarm.time + hour, ask = true)
        val last = alarm.copy(time = alarm.time + 24 * hour)
        deliver(reminder.copy(alarms = listOf(alarm, next, last)))
        assertEquals(next.time, alarms.scheduledAlarms.single().triggerAtMs)
        assertEquals(listOf(next, last), Reminders.all(context).single().alarms)
        // Rescheduling, as the app does when it opens, doesn't silence it.
        Reminders.schedule(context, reminder.copy(alarms = listOf(next)))
        assertNotNull(popup)
        assertNotNull(posted)
    }

    @Test
    fun `only shows the last one missed while the phone was off`() {
        val old = alarm.copy(time = alarm.time - 5 * hour, title = "Old")
        deliver(reminder.copy(alarms = listOf(old, alarm)))
        assertNull(find(popup!!, "Old"))
        assertNotNull(find(popup!!, alarm.title))
    }

    @Test
    fun `asks quietly, with three answers`() {
        deliver(reminder.copy(alarms = listOf(alarm.copy(ask = true))))
        assertEquals("chime_popup_1", posted!!.channelId)
        assertEquals(
            listOf("Done", "More time", "Tomorrow"),
            posted!!.actions.map { it.title.toString() },
        )
        find(popup!!, "Tomorrow")!!.performClick()
        val opened = shadowOf(context).nextStartedActivity
        assertEquals(7 to "tomorrow", ReminderNotification.choiceIn(opened))
    }

    @Test
    fun `encouragement stays a plain notification, and is skipped if stale`() {
        deliver(reminder.copy(message = true, ring = false))
        assertNull(popup)
        assertEquals("messages_1", posted!!.channelId)
        assertNull(posted!!.actions)
        Reminders.silence(context, 7)
        deliver(
            reminder.copy(
                message = true,
                alarms = listOf(alarm.copy(time = alarm.time - 5 * hour)),
            ),
        )
        assertNull(posted)
    }

    @Test
    fun `flicking it away silences the reminder, but not later ones`() {
        deliver(reminder.copy(alarms = listOf(alarm, alarm.copy(time = alarm.time + hour))))
        val view = popup!!
        fun touch(action: Int, x: Float) {
            val event = android.view.MotionEvent.obtain(0, 0, action, x, 300f, 0)
            view.dispatchTouchEvent(event)
            event.recycle()
        }
        touch(android.view.MotionEvent.ACTION_DOWN, 500f)
        for (x in listOf(600f, 750f, 950f)) touch(android.view.MotionEvent.ACTION_MOVE, x)
        touch(android.view.MotionEvent.ACTION_UP, 950f)
        idle(1000)
        assertNull(popup)
        assertNull(posted)
        assertNull(shadowOf(context).nextStartedActivity)
        assertEquals(1, Reminders.all(context).single().alarms.size)
    }

    /** Fits, whatever the words and text size. Pictures go to build/popup in the project. */
    @Test
    fun `the words fit their stones`() {
        val long = "Email the landlord about the leaking kitchen tap and the broken window " +
            "before the end of the month"
        for ((name, scale, shown) in listOf(
            Triple("plain", 1f, reminder),
            Triple("ask", 1f, reminder.copy(alarms = listOf(alarm.copy(ask = true)))),
            Triple("long", 1f, reminder.copy(
                    alarms = listOf(alarm.copy(title = long, body = long)),
                    color = 0xFFFFB627.toInt(),
                )),
            Triple("large", 2f, reminder.copy(
                    alarms = listOf(alarm.copy(title = long, ask = true)),
                    color = 0xFF0B7A75.toInt(),
                )),
        )) {
            RuntimeEnvironment.setFontScale(scale)
            deliver(shown)
            val view = popup!!
            assertTrue(view.width > 0 && view.height < 854 * 3)
            for (label in listOf("Done", "Snooze 10 min", "More time", "Tomorrow")) {
                val text = find(view, label) as TextView? ?: continue
                val layout = text.layout
                if (' ' !in label) assertEquals(label, 1, layout.lineCount)
                assertFalse((0 until layout.lineCount).any { layout.getEllipsisCount(it) > 0 })
            }
            save(view, name)
        }
    }

    private fun save(view: View, name: String) {
        val image = Bitmap.createBitmap(view.width, view.height, Bitmap.Config.ARGB_8888)
        view.draw(Canvas(image).apply { drawColor(Color.rgb(0xE4, 0xE7, 0xEA)) })
        val folder = File("../../build/popup").apply { mkdirs() }
        File(folder, "$name-${android.os.Build.VERSION.SDK_INT}.png").outputStream().use {
            image.compress(Bitmap.CompressFormat.PNG, 100, it)
        }
    }
}
