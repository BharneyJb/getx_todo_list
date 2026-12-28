package com.bharneyjb.pebbly

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.Bundle
import kotlin.concurrent.thread

/**
 * Takes in a file or text that another app opens or shares with this one, and
 * hands it on.
 *
 * Android would otherwise start a second copy of the app inside the other one,
 * and the two would save over each other's tasks.
 */
class OpenFileActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val uri = intent.data ?: stream(intent)
        val text = intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()
        // Files may only be read until this activity finishes.
        thread {
            val file = when {
                uri != null -> SharedFile.read(contentResolver, uri)
                text != null -> mapOf("name" to "", "bytes" to text.toByteArray())
                else -> null
            }
            runOnUiThread {
                if (file != null) SharedFile.put(file)
                startActivity(packageManager.getLaunchIntentForPackage(packageName))
                finish()
            }
        }
    }

    private fun stream(intent: Intent): Uri? =
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            intent.getParcelableExtra(Intent.EXTRA_STREAM, Uri::class.java)
        } else {
            @Suppress("DEPRECATION")
            intent.getParcelableExtra(Intent.EXTRA_STREAM)
        }
}
