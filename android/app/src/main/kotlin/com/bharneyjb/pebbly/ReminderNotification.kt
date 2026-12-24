package com.bharneyjb.pebbly

import android.annotation.SuppressLint
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioAttributes
import android.net.Uri
import androidx.core.app.NotificationChannelCompat
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat

/** The notification for a notice. It makes the sound and the vibration. */
object ReminderNotification {
    /** What someone chose, named as in ReminderAction in Dart. */
    const val OPEN = "open"
    const val DONE = "done"
    const val SNOOZE = "snooze"
    const val LATER = "later"
    const val TOMORROW = "tomorrow"

    /** Nothing yet: the reminder filled the screen by itself. */
    const val RING = "ring"

    private const val ACTION_PREFIX = "com.bharneyjb.pebbly.REMINDER_"
    private const val ID = "todoId"

    /**
     * Shows a notice. If [quietly] is set, Android's own pop-up stays away
     * because the app shows something better. The sound is the same.
     */
    // Without permission Android ignores the notification, which is right.
    @SuppressLint("MissingPermission")
    fun show(context: Context, notice: Notice, quietly: Boolean) {
        val manager = NotificationManagerCompat.from(context)
        val channel = if (notice.message) messages(context)
        else channel(context, notice.ring, quietly)
        manager.createNotificationChannel(channel)
        val notification = NotificationCompat.Builder(context, channel.id)
            .setSmallIcon(R.drawable.ic_notification)
            .setLargeIcon(PebbleImages.awake(context))
            .setContentTitle(notice.title)
            .setContentText(notice.body)
            .setColor(notice.color)
            .setCategory(NotificationCompat.CATEGORY_REMINDER)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setContentIntent(pendingIntent(context, notice.id, OPEN))
            .setDeleteIntent(
                PendingIntent.getBroadcast(
                    context,
                    notice.id,
                    ReminderReceiver.intent(context, ReminderReceiver.DISMISSED, notice.id),
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                ),
            )
            .setAutoCancel(true)
            // Older versions of Android have no channels and use these instead.
            .setPriority(
                if (quietly || notice.message) NotificationCompat.PRIORITY_DEFAULT
                else NotificationCompat.PRIORITY_MAX,
            )
            .setSound(sound(context, notice.ring))
            .setVibrate(vibration(notice.ring))
            .setStyle(NotificationCompat.BigTextStyle().bigText(notice.body))
        for ((label, action) in when {
            notice.message -> emptyList()
            notice.ask -> listOf("Done" to DONE, "More time" to LATER, "Tomorrow" to TOMORROW)
            else -> listOf("Done" to DONE, "Snooze 10 min" to SNOOZE)
        }) {
            notification.addAction(0, label, pendingIntent(context, notice.id, action))
        }
        if (notice.ring && !quietly) {
            notification.setFullScreenIntent(pendingIntent(context, notice.id, RING), true)
        }
        manager.notify(notice.id, notification.build())
    }

    fun cancel(context: Context, id: Int) = NotificationManagerCompat.from(context).cancel(id)

    fun cancelAll(context: Context) = NotificationManagerCompat.from(context).cancelAll()

    /** Whether someone turned these reminders off in the phone's settings. */
    fun isOff(context: Context, ring: Boolean): Boolean {
        val manager = NotificationManagerCompat.from(context)
        val channel = manager.getNotificationChannelCompat(channelId(ring, quietly = false))
        return !manager.areNotificationsEnabled() ||
            channel?.importance == NotificationManagerCompat.IMPORTANCE_NONE
    }

    /** An intent that opens the app and tells it what someone chose. */
    fun intent(context: Context, id: Int, action: String): Intent =
        context.packageManager.getLaunchIntentForPackage(context.packageName)!!
            .setAction(ACTION_PREFIX + action)
            .putExtra(ID, id)

    /** What [intent] opened the app to do, or null if a reminder didn't open it. */
    fun choiceIn(intent: Intent?): Pair<Int, String>? {
        val action = intent?.action?.takeIf { it.startsWith(ACTION_PREFIX) } ?: return null
        return intent.getIntExtra(ID, 0) to action.removePrefix(ACTION_PREFIX)
    }

    private fun pendingIntent(context: Context, id: Int, action: String) =
        PendingIntent.getActivity(
            context,
            id,
            intent(context, id, action),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )

    private fun channelId(ring: Boolean, quietly: Boolean) =
        (if (ring) "ring" else "chime") + (if (quietly) "_popup_1" else "_1")

    private fun channel(context: Context, ring: Boolean, quietly: Boolean) =
        NotificationChannelCompat.Builder(
            channelId(ring, quietly),
            // Below high importance, Android doesn't show its own pop-up.
            if (quietly) NotificationManagerCompat.IMPORTANCE_DEFAULT
            else NotificationManagerCompat.IMPORTANCE_HIGH,
        )
            .setName(
                (if (ring) "Ringing reminders" else "Quiet reminders") +
                    (if (quietly) ", with Pebbly’s own pop-up" else ""),
            )
            .setDescription(if (ring) "Rings for half a minute" else "Chimes once")
            .setSound(
                sound(context, ring),
                AudioAttributes.Builder()
                    // Follows the ringer, so silent mode still means silent.
                    .setUsage(
                        if (ring) AudioAttributes.USAGE_NOTIFICATION_RINGTONE
                        else AudioAttributes.USAGE_NOTIFICATION,
                    )
                    .build(),
            )
            .setVibrationEnabled(true)
            .setVibrationPattern(vibration(ring))
            .build()

    private fun messages(context: Context) =
        NotificationChannelCompat.Builder(
            "messages_1",
            NotificationManagerCompat.IMPORTANCE_DEFAULT,
        )
            .setName("Encouragement and reports")
            .setDescription("A kind word each day, evening check-ins and the weekly report")
            .setSound(
                sound(context, ring = false),
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_NOTIFICATION)
                    .build(),
            )
            .setVibrationEnabled(true)
            .setVibrationPattern(vibration(ring = false))
            .build()

    private fun sound(context: Context, ring: Boolean): Uri {
        val name = if (ring) "pebble_ring" else "pebble_chime"
        return Uri.parse("android.resource://${context.packageName}/raw/$name")
    }

    /** A short knock, repeated on every bar of the ring. */
    private fun vibration(ring: Boolean): LongArray {
        val knock = listOf(120L, 90L, 120L, 90L, 260L)
        val pattern = mutableListOf(0L)
        repeat(if (ring) 16 else 1) { bar ->
            if (bar > 0) pattern += 1070L
            pattern += knock
        }
        return pattern.toLongArray()
    }
}
