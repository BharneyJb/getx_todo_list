package com.bharneyjb.pebbly

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import org.json.JSONObject

data class Reminder(
    val id: Int,
    val title: String,
    val body: String,
    /** When it's due, in milliseconds since 1970. */
    val time: Long,
    /** The colour of the todo's task. */
    val color: Int,
    /** Rings for half a minute if set, and chimes once if not. */
    val ring: Boolean,
) {
    fun toJson() = JSONObject()
        .put("id", id)
        .put("title", title)
        .put("body", body)
        .put("time", time)
        .put("color", color)
        .put("ring", ring)

    companion object {
        fun fromJson(json: JSONObject) = Reminder(
            id = json.getInt("id"),
            title = json.getString("title"),
            body = json.getString("body"),
            time = json.getLong("time"),
            color = json.getInt("color"),
            ring = json.getBoolean("ring"),
        )
    }
}

/**
 * Keeps an alarm for every reminder to come. Android forgets alarms when the
 * phone restarts, so they are saved as well.
 */
object Reminders {
    private fun saved(context: Context) =
        context.getSharedPreferences("reminders", Context.MODE_PRIVATE)

    fun all(context: Context) = saved(context).all.values.map {
        Reminder.fromJson(JSONObject(it as String))
    }

    fun schedule(context: Context, reminder: Reminder) {
        cancel(context, reminder.id)
        saved(context).edit()
            .putString("${reminder.id}", reminder.toJson().toString())
            .apply()
        setAlarm(context, reminder)
    }

    /** Cancels a reminder, and silences it if it has already arrived. */
    fun cancel(context: Context, id: Int) {
        saved(context).edit().remove("$id").apply()
        alarms(context).cancel(alarm(context, id))
        ReminderNotification.cancel(context, id)
        ReminderPopup.close(id)
    }

    fun cancelAll(context: Context) {
        all(context).forEach { cancel(context, it.id) }
        ReminderNotification.cancelAll(context)
        ReminderPopup.close()
    }

    /** Returns a reminder that is now due, and forgets it. */
    fun take(context: Context, id: Int): Reminder? {
        val json = saved(context).getString("$id", null) ?: return null
        saved(context).edit().remove("$id").apply()
        return Reminder.fromJson(JSONObject(json))
    }

    /** Sets the alarms again. Any that were missed go off right away. */
    fun restore(context: Context) = all(context).forEach { setAlarm(context, it) }

    fun canBeExact(context: Context) =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.S ||
            alarms(context).canScheduleExactAlarms()

    private fun setAlarm(context: Context, reminder: Reminder) {
        val alarm = alarm(context, reminder.id)
        if (canBeExact(context)) {
            alarms(context)
                .setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, reminder.time, alarm)
        } else {
            alarms(context)
                .setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, reminder.time, alarm)
        }
    }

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

    private fun deliver(context: Context, reminder: Reminder) {
        // The app opens its own reminder screen when it's in use.
        val appShowsIt = reminder.ring && MainActivity.inUse
        val popUp = !appShowsIt && ReminderPopup.canShowNow(context, reminder)
        ReminderNotification.show(context, reminder, quietly = appShowsIt || popUp)
        if (popUp) ReminderPopup.show(context, reminder)
    }

    companion object {
        const val DUE = "com.bharneyjb.pebbly.DUE"
        const val DISMISSED = "com.bharneyjb.pebbly.DISMISSED"
        private const val ID = "id"

        fun intent(context: Context, action: String, id: Int): Intent =
            Intent(context, ReminderReceiver::class.java).setAction(action).putExtra(ID, id)
    }
}
