package com.bharneyjb.pebbly

import android.app.KeyguardManager
import android.app.NotificationManager
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.content.Intent
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/**
 * Lets a reminder, and nothing else, show on top of the lock screen.
 *
 * Android only wakes an activity behind the lock screen if it was already
 * allowed to show there. So the app allows it while in the background, and
 * takes it back whenever it is open, so that locking the phone hides it.
 */
class MainActivity : FlutterActivity() {
    private val keyguard get() = getSystemService(KeyguardManager::class.java)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (isReminder(intent) && keyguard.isKeyguardLocked) showOverLockScreen(true)
    }

    override fun onNewIntent(intent: Intent) {
        if (isReminder(intent) && keyguard.isKeyguardLocked) showOverLockScreen(true)
        super.onNewIntent(intent)
    }

    override fun onResume() {
        super.onResume()
        if (!keyguard.isKeyguardLocked) showOverLockScreen(false)
    }

    override fun onStop() {
        super.onStop()
        val leftForAnotherApp =
            getSystemService(PowerManager::class.java).isInteractive &&
                !keyguard.isKeyguardLocked
        if (leftForAnotherApp) showOverLockScreen(true)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pebbly/reminders")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "canFillScreen" -> result.success(canFillScreen())
                    "leaveLockScreen" -> {
                        showOverLockScreen(false)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun canFillScreen() =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE ||
            getSystemService(NotificationManager::class.java).canUseFullScreenIntent()

    /** The action the notifications package gives the intents it opens the app with. */
    private fun isReminder(intent: Intent?) = intent?.action == "SELECT_NOTIFICATION"

    private fun showOverLockScreen(show: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(show)
            setTurnScreenOn(show)
        }
    }
}
