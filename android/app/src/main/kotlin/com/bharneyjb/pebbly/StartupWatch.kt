package com.bharneyjb.pebbly

import android.app.Activity
import android.app.AlertDialog
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.content.pm.ApplicationInfo
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.HandlerThread
import android.os.Looper
import android.os.Process
import android.os.SystemClock
import java.io.File
import java.io.IOException
import java.util.Collections

/**
 * Gets the app going again if it stays on its splash screen.
 *
 * Android keeps the splash screen up until Flutter draws. If something goes
 * wrong before that, the person is stuck. After [LONGEST] on screen this notes
 * what the app was doing and starts it again, with Flutter's older way of
 * drawing in case the phone's graphics are to blame. If that gets stuck too, it
 * says so.
 */
class StartupWatch(private val activity: Activity, private val restart: () -> Intent) {
    private val thread = HandlerThread("startup-watch").apply { start() }

    // Not the main thread, which may be what is stuck.
    private val handler = Handler(thread.looper)
    private val began = SystemClock.elapsedRealtime()
    private val steps = Collections.synchronizedList(mutableListOf<String>())
    private var over = false

    /** Remembers a step on the way to the first screen. */
    fun note(step: String) {
        if (!over && steps.size < 40) steps += "${SystemClock.elapsedRealtime() - began} ms: $step"
    }

    /** Only counts time on screen, because nothing is drawn while it's off. */
    fun onResume() {
        val debugging = activity.applicationInfo.flags and ApplicationInfo.FLAG_DEBUGGABLE != 0
        if (!over && !debugging) handler.postDelayed(::stuck, LONGEST)
    }

    fun onPause() = handler.removeCallbacksAndMessages(null)

    /** The app is on screen, or gone. */
    fun finish() {
        over = true
        handler.removeCallbacksAndMessages(null)
        thread.quitSafely()
    }

    private fun stuck() {
        val again = activity.intent.getBooleanExtra(RESTARTED, false)
        saveReport(activity, again, steps.toList())
        val next = Intent(activity, RestartActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_NO_ANIMATION)
            .putExtra(RestartActivity.PROCESS, Process.myPid())
        if (!again) {
            saved(activity).edit().putLong(SAFER_FOR, version(activity)).commit()
            next.putExtra(RestartActivity.NEXT, restart().putExtra(RESTARTED, true))
        }
        activity.startActivity(next)
    }

    companion object {
        private const val LONGEST = 10_000L
        private const val RESTARTED = "restarted"
        private const val SAFER_FOR = "saferDrawingFor"

        /** Whether this version of the app got stuck before on this phone. */
        fun drawsSafely(context: Context) =
            saved(context).getLong(SAFER_FOR, -1) == version(context)

        /** What the app was doing when it last got stuck, or null. */
        fun report(context: Context): String? =
            file(context).takeIf { it.exists() }?.readText()

        private fun saveReport(context: Context, again: Boolean, steps: List<String>) {
            val threads = Thread.getAllStackTraces().entries
                .sortedByDescending { it.key === Looper.getMainLooper().thread }
                .joinToString("\n\n") { (thread, stack) ->
                    (listOf("${thread.name} (${thread.state})") + stack.take(25))
                        .joinToString("\n  ")
                }
            val text = """
                |Pebbly ${version(context)}, Android ${Build.VERSION.RELEASE}
                |${Build.MANUFACTURER} ${Build.MODEL}, ${Build.HARDWARE}
                |Stuck while opening${if (again) ", again after a restart" else ""}
                |Safer drawing: ${drawsSafely(context)}
                |
                |${steps.joinToString("\n")}
                |
                |$threads
            """.trimMargin()
            try {
                // Keeps the first one, which says more about the cause.
                if (again && file(context).exists()) file(context).appendText("\n\n$text")
                else file(context).writeText(text)
            } catch (_: IOException) {
                // Getting the app going matters more.
            }
        }

        private fun file(context: Context) = File(context.filesDir, "startup_problem.txt")

        private fun saved(context: Context) =
            context.getSharedPreferences("startup", Context.MODE_PRIVATE)

        private fun version(context: Context): Long {
            val info = context.packageManager.getPackageInfo(context.packageName, 0)
            @Suppress("DEPRECATION")
            return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) info.longVersionCode
            else info.versionCode.toLong()
        }
    }
}

/**
 * Closes the stuck app and opens it again, or says that it can't be opened. It
 * has a process of its own, because an app can't reliably restart itself. The
 * message can't come from the stuck app either: its splash screen would hide it.
 */
class RestartActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        Process.killProcess(intent.getIntExtra(PROCESS, 0))
        @Suppress("DEPRECATION") // The new way needs Android 13.
        val next = intent.getParcelableExtra<Intent>(NEXT)
        if (next == null) {
            explain()
            return
        }
        startActivity(
            next.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TASK),
        )
        finish()
        Runtime.getRuntime().exit(0)
    }

    private fun explain() {
        AlertDialog.Builder(this, android.R.style.Theme_DeviceDefault_Light_Dialog_Alert)
            .setTitle("Pebbly couldn’t open")
            .setMessage(
                "Your tasks are still saved on this phone. Restarting the phone may help. " +
                    "If it doesn’t, copy the details and send them to the developer.",
            )
            .setPositiveButton("Copy details") { _, _ ->
                getSystemService(ClipboardManager::class.java)
                    .setPrimaryClip(ClipData.newPlainText("Pebbly", StartupWatch.report(this)))
            }
            .setNegativeButton("Close", null)
            .setOnDismissListener { finish() }
            .show()
    }

    companion object {
        const val PROCESS = "process"
        const val NEXT = "next"
    }
}
