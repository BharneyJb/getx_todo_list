package com.bharneyjb.pebbly

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import java.io.File

/**
 * Pictures of the person's own pebble. The app draws them with the same code
 * as its screens, and saves them here for reminders that arrive while it's
 * closed.
 */
object PebbleImages {
    fun save(context: Context, awake: ByteArray, blinking: ByteArray) {
        file(context, "awake").writeBytes(awake)
        file(context, "blinking").writeBytes(blinking)
    }

    fun awake(context: Context) = read(context, "awake")

    fun blinking(context: Context) = read(context, "blinking")

    private fun file(context: Context, name: String) = File(context.filesDir, "pebble_$name.png")

    private fun read(context: Context, name: String): Bitmap =
        BitmapFactory.decodeFile(file(context, name).path)
            ?: BitmapFactory.decodeResource(context.resources, R.drawable.splash_pebble)
}
