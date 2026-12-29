package com.bharneyjb.pebbly

import android.Manifest
import android.annotation.SuppressLint
import android.app.KeyguardManager
import android.app.NotificationManager
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.PowerManager
import android.provider.Settings
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel

/**
 * Connects the app to its reminders.
 *
 * It also lets a reminder, and nothing else, show on top of the lock screen.
 * Android only wakes an activity behind the lock screen if it was already
 * allowed to show there. So the app allows it while in the background, and
 * takes it back whenever it is open, so that locking the phone hides it.
 */
class MainActivity : FlutterActivity() {
    private val keyguard get() = getSystemService(KeyguardManager::class.java)
    private var channel: MethodChannel? = null

    /** What someone last chose on a reminder, until the app asks for it. */
    private var choice: Pair<Int, String>? = null

    /** The same, but kept in case the app has to start again. */
    private var lastChoice: Pair<Int, String>? = null

    private lateinit var watch: StartupWatch

    /** Waits for someone to answer the notification permission. */
    private var permissionResult: MethodChannel.Result? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        watch = StartupWatch(this) {
            lastChoice?.let { (id, action) -> ReminderNotification.intent(this, id, action) }
                ?: packageManager.getLaunchIntentForPackage(packageName)!!
        }
        // Before super, which starts the app that asks for the choice. An
        // intent from the recent apps list has been dealt with already.
        val old = (intent?.flags ?: 0) and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState == null && !old) receive(intent)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        receive(intent)
        super.onNewIntent(intent)
        channel?.invokeMethod("chosen", null)
    }

    private fun receive(intent: Intent?) {
        val (id, action) = ReminderNotification.choiceIn(intent) ?: return
        lastChoice = id to action
        watch.note("opened by $action")
        if (action == ReminderNotification.RING) {
            choice = id to ReminderNotification.OPEN
            if (keyguard.isKeyguardLocked) showOverLockScreen(true)
        } else {
            choice = id to action
            Reminders.silence(this, id)
        }
    }

    override fun onResume() {
        super.onResume()
        inUse = true
        watch.onResume()
        if (!keyguard.isKeyguardLocked) showOverLockScreen(false)
    }

    override fun onPause() {
        inUse = false
        watch.onPause()
        super.onPause()
    }

    override fun onDestroy() {
        watch.finish()
        super.onDestroy()
    }

    override fun onFlutterUiDisplayed() {
        super.onFlutterUiDisplayed()
        watch.finish()
    }

    override fun getFlutterEngineFlags(): List<String> = super.getFlutterEngineFlags() +
        if (StartupWatch.drawsSafely(this)) listOf("--enable-impeller=false") else emptyList()

    override fun onStop() {
        super.onStop()
        val leftForAnotherApp =
            getSystemService(PowerManager::class.java).isInteractive &&
                !keyguard.isKeyguardLocked
        if (leftForAnotherApp) showOverLockScreen(true)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        channel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "pebbly/reminders")
            .apply { setMethodCallHandler(::handle) }
    }

    private fun handle(call: MethodCall, result: MethodChannel.Result) {
        watch.note(call.method)
        when (call.method) {
            "takeChoice" -> {
                result.success(choice?.let { mapOf("id" to it.first, "action" to it.second) })
                choice = null
            }
            "requestPermission" -> requestPermission(result)
            "canBeExact" -> result.success(Reminders.canBeExact(this))
            "canFillScreen" -> result.success(canFillScreen())
            "canPopUp" -> result.success(ReminderPopup.isAllowed(this))
            "requestExact" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    openSetting(Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM)
                }
                result.success(null)
            }
            "requestFillScreen" -> {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                    openSetting(Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT)
                }
                result.success(null)
            }
            "requestPopUp" -> {
                openSetting(Settings.ACTION_MANAGE_OVERLAY_PERMISSION)
                result.success(null)
            }
            "leaveLockScreen" -> {
                showOverLockScreen(false)
                result.success(null)
            }
            "schedule" -> {
                Reminders.schedule(
                    this,
                    Reminder(
                        id = call.argument<Number>("id")!!.toInt(),
                        color = call.argument<Number>("color")!!.toInt(),
                        ring = call.argument("ring")!!,
                        alarms = call.argument<List<Map<String, Any>>>("alarms")!!.map {
                            Alarm(
                                time = (it["time"] as Number).toLong(),
                                title = it["title"] as String,
                                body = it["body"] as String,
                                ask = it["ask"] as Boolean,
                            )
                        },
                        message = call.argument<String>("kind") == "message",
                    ),
                )
                result.success(null)
            }
            "cancel" -> {
                Reminders.cancel(this, (call.arguments as Number).toInt())
                result.success(null)
            }
            "silence" -> {
                Reminders.silence(this, (call.arguments as Number).toInt())
                result.success(null)
            }
            "cancelAll" -> {
                Reminders.cancelAll(this)
                result.success(null)
            }
            "savePebble" -> {
                PebbleImages.save(this, call.argument("awake")!!, call.argument("blinking")!!)
                result.success(null)
            }
            "startFailed" -> {
                watch.note(call.arguments as String)
                result.success(null)
            }
            "problemReport" -> result.success(StartupWatch.report(this))
            else -> result.notImplemented()
        }
    }

    // Permissions

    private fun requestPermission(result: MethodChannel.Result) {
        val asks = Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
            PackageManager.PERMISSION_GRANTED
        if (!asks) {
            result.success(NotificationManagerCompat.from(this).areNotificationsEnabled())
            return
        }
        permissionResult?.success(false)
        permissionResult = result
        requestPermissions(arrayOf(Manifest.permission.POST_NOTIFICATIONS), PERMISSION_REQUEST)
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        if (requestCode != PERMISSION_REQUEST) return
        permissionResult?.success(
            grantResults.firstOrNull() == PackageManager.PERMISSION_GRANTED,
        )
        permissionResult = null
    }

    private fun canFillScreen() =
        Build.VERSION.SDK_INT < Build.VERSION_CODES.UPSIDE_DOWN_CAKE ||
            getSystemService(NotificationManager::class.java).canUseFullScreenIntent()

    @SuppressLint("QueryPermissionsNeeded") // Settings are always visible.
    private fun openSetting(action: String) {
        val setting = Intent(action, Uri.parse("package:$packageName"))
        if (setting.resolveActivity(packageManager) != null) startActivity(setting)
    }

    private fun showOverLockScreen(show: Boolean) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
            setShowWhenLocked(show)
            setTurnScreenOn(show)
        }
    }

    companion object {
        /** Whether the app is on screen. */
        var inUse = false
            private set

        private const val PERMISSION_REQUEST = 1
    }
}
