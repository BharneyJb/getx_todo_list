package com.bharneyjb.pebbly

import android.animation.ValueAnimator
import android.annotation.SuppressLint
import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.Context
import android.graphics.PixelFormat
import android.hardware.display.DisplayManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.view.Display
import android.view.Gravity
import android.view.WindowManager
import kotlin.math.roundToInt

/**
 * Pebbly's own reminder pop-up, on top of whatever app is open. Android can't
 * restyle its standard pop-up, so this is a window of its own. People have to
 * allow it in the phone's settings, and get the standard one if they don't.
 */
@SuppressLint("StaticFieldLeak") // Holds the view only while it's on screen.
object ReminderPopup {
    private val handler = Handler(Looper.getMainLooper())
    private var view: ReminderPopupView? = null
    private var windows: WindowManager? = null
    private var showing = 0

    fun isAllowed(context: Context) =
        Build.VERSION.SDK_INT >= Build.VERSION_CODES.O && Settings.canDrawOverlays(context)

    /** Whether the pop-up is allowed and would be seen, without disturbing anyone. */
    fun canShowNow(context: Context, notice: Notice): Boolean {
        val filter = context.getSystemService(NotificationManager::class.java)
            .currentInterruptionFilter
        return isAllowed(context) &&
            // Encouragement shouldn't get in the way of anything.
            !notice.message &&
            !ReminderNotification.isOff(context, notice.ring) &&
            filter <= NotificationManager.INTERRUPTION_FILTER_ALL &&
            context.getSystemService(PowerManager::class.java).isInteractive &&
            !context.getSystemService(KeyguardManager::class.java).isKeyguardLocked
    }

    fun show(context: Context, notice: Notice) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        close()
        val app = context.applicationContext
        val screen = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            val display = app.getSystemService(DisplayManager::class.java)
                .getDisplay(Display.DEFAULT_DISPLAY)
            app.createDisplayContext(display)
                .createWindowContext(WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY, null)
        } else {
            app
        }
        val popup = ReminderPopupView(screen, notice) { action ->
            if (action == null) {
                Reminders.silence(app, notice.id)
            } else {
                app.startActivity(ReminderNotification.intent(app, notice.id, action))
                close(notice.id)
            }
        }
        val metrics = screen.resources.displayMetrics
        val width = minOf(metrics.widthPixels, (MAX_WIDTH * metrics.density).roundToInt())
        val params = WindowManager.LayoutParams(
            width,
            WindowManager.LayoutParams.WRAP_CONTENT,
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY,
            // Leaves the keyboard and the rest of the screen to the app below.
            WindowManager.LayoutParams.FLAG_NOT_FOCUSABLE or
                WindowManager.LayoutParams.FLAG_HARDWARE_ACCELERATED,
            PixelFormat.TRANSLUCENT,
        )
        params.gravity = Gravity.TOP or Gravity.CENTER_HORIZONTAL
        params.title = "Pebbly reminder"
        val manager = screen.getSystemService(WindowManager::class.java)
        try {
            manager.addView(popup, params)
        } catch (_: WindowManager.BadTokenException) {
            // The permission went away. The notification is still there.
            return
        }
        view = popup
        windows = manager
        showing = notice.id
        popup.enter(animate = ValueAnimator.areAnimatorsEnabled())
        // Afterwards the reminder waits with the other notifications.
        handler.postDelayed({ close(notice.id) }, if (notice.ring) 30_000L else 15_000L)
    }

    /** Closes the pop-up, or only the one for [id]. */
    fun close(id: Int? = null) {
        val popup = view ?: return
        if (id != null && id != showing) return
        val manager = windows
        view = null
        windows = null
        handler.removeCallbacksAndMessages(null)
        popup.leave { manager?.removeView(popup) }
    }

    private const val MAX_WIDTH = 420
}
