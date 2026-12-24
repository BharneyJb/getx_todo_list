package com.bharneyjb.pebbly

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONArray
import org.json.JSONObject

/** A moment to tell someone something. */
data class Alarm(
    /** In milliseconds since 1970. */
    val time: Long,
    val title: String,
    val body: String,
    /** Asks whether the todo is done, instead of saying that it's time for it. */
    val ask: Boolean = false,
) {
    fun toJson() = JSONObject()
        .put("time", time)
        .put("title", title)
        .put("body", body)
        .put("ask", ask)

    companion object {
        fun fromJson(json: JSONObject) = Alarm(
            time = json.getLong("time"),
            title = json.getString("title"),
            body = json.getString("body"),
            ask = json.getBoolean("ask"),
        )
    }
}

/** Everything still to come for one todo, or for one kind of message. */
data class Reminder(
    val id: Int,
    /** The colour of the todo's task. */
    val color: Int,
    /** Rings for half a minute if set, and chimes once if not. */
    val ring: Boolean,
    /** Soonest first, and never empty. */
    val alarms: List<Alarm>,
    /** About everything at once, so there is no todo to answer for. */
    val message: Boolean = false,
) {
    fun toJson() = JSONObject()
        .put("id", id)
        .put("color", color)
        .put("ring", ring)
        .put("alarms", JSONArray(alarms.map { it.toJson() }))
        .put("message", message)

    companion object {
        fun fromJson(json: JSONObject): Reminder {
            val alarms = json.getJSONArray("alarms")
            return Reminder(
                id = json.getInt("id"),
                color = json.getInt("color"),
                ring = json.getBoolean("ring"),
                alarms = List(alarms.length()) { Alarm.fromJson(alarms.getJSONObject(it)) },
                message = json.getBoolean("message"),
            )
        }
    }
}

/** One alarm of a [Reminder], now that it has gone off. */
data class Notice(
    val id: Int,
    val color: Int,
    val ring: Boolean,
    val title: String,
    val body: String,
    val ask: Boolean = false,
    val message: Boolean = false,
)

/**
 * Keeps an alarm for the next moment of every reminder, and sets the one after
 * when it goes off. Android forgets alarms when the phone restarts, so they are
 * saved as well.
 */
object Reminders {
    private fun saved(context: Context) =
        context.getSharedPreferences("alarms", Context.MODE_PRIVATE)

    fun all(context: Context) = saved(context).all.values.map {
        Reminder.fromJson(JSONObject(it as String))
    }

    /** Replaces what is still to come, leaving alone one that has arrived. */
    fun schedule(context: Context, reminder: Reminder) {
        saved(context).edit()
            .putString("${reminder.id}", reminder.toJson().toString())
            .apply()
        setAlarm(context, reminder)
    }

    /** Cancels everything still to come, and silences what has arrived. */
    fun cancel(context: Context, id: Int) {
        saved(context).edit().remove("$id").apply()
        alarms(context).cancel(alarm(context, id))
        silence(context, id)
    }

    /** Takes away a reminder that has arrived. Later ones still come. */
    fun silence(context: Context, id: Int) {
        ReminderNotification.cancel(context, id)
        ReminderPopup.close(id)
    }

    fun cancelAll(context: Context) {
        all(context).forEach { cancel(context, it.id) }
        ReminderNotification.cancelAll(context)
        ReminderPopup.close()
    }

    /** Returns what is now due, forgets it and waits for the next. */
    fun take(context: Context, id: Int): Notice? {
        val json = saved(context).getString("$id", null) ?: return null
        val reminder = Reminder.fromJson(JSONObject(json))
        val now = System.currentTimeMillis()
        // Alarms can be a moment early.
        val (due, later) = reminder.alarms.partition { it.time <= now + 1000 }
        if (later.isEmpty()) {
            saved(context).edit().remove("$id").apply()
        } else {
            schedule(context, reminder.copy(alarms = later))
        }
        // If the phone was off for several, the last says it all.
        val alarm = due.lastOrNull() ?: return null
        // Yesterday's encouragement is no use today.
        if (reminder.message && now - alarm.time > MESSAGE_LASTS) return null
        return Notice(
            id = id,
            color = reminder.color,
            ring = reminder.ring && !alarm.ask,
            title = alarm.title,
            body = alarm.body,
            ask = alarm.ask,
            message = reminder.message,
        )
    }

    /** Sets the alarms again. Any that were missed go off right away. */
    fun restore(context: Context) = all(context).forEach { setAlarm(context, it) }

    fun canBeExact(context: Context) =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            alarms(context).canScheduleExactAlarms()

    private fun setAlarm(context: Context, reminder: Reminder) {
        val alarm = alarm(context, reminder.id)
        val time = reminder.alarms.first().time
        if (canBeExact(context)) {
            alarms(context)
                .setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time, alarm)
        } else {
            alarms(context)
                .setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, time, alarm)
        }
    }

    private const val MESSAGE_LASTS = 3 * 60 * 60 * 1000L

    private fun alarms(context: Context) = context.getSystemService(AlarmManager::class.java)

    private fun alarm(context: Context, id: Int) = PendingIntent.getBroadcast(
        context,
        id,
        ReminderReceiver.intent(context, ReminderReceiver.DUE, id),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
}

/** Hears from Android when a reminder is due or swiped away, or the phone restarts. */
class ReminderReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra(ID, 0)
        when (intent.action) {
            DUE -> Reminders.take(context, id)?.let { deliver(context, it) }
            DISMISSED -> ReminderPopup.close(id)
            Intent.ACTION_BOOT_COMPLETED, Intent.ACTION_MY_PACKAGE_REPLACED ->
                Reminders.restore(context)
        }
    }

    private fun deliver(context: Context, notice: Notice) {
        // The app opens its own reminder screen when it's in use.
        val appShowsIt = notice.ring && MainActivity.inUse
        val popUp = !appShowsIt && ReminderPopup.canShowNow(context, notice)
        ReminderNotification.show(context, notice, quietly = appShowsIt || popUp)
        if (popUp) ReminderPopup.show(context, notice)
    }

    companion object {
        const val DUE = "com.bharneyjb.pebbly.DUE"
        const val DISMISSED = "com.bharneyjb.pebbly.DISMISSED"
        private const val ID = "id"

        fun intent(context: Context, action: String, id: Int): Intent =
            Intent(context, ReminderReceiver::class.java).setAction(action).putExtra(ID, id)
    }
}
