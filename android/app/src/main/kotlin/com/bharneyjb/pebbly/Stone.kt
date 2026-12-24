package com.bharneyjb.pebbly

import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorFilter
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PixelFormat
import android.graphics.Rect
import android.graphics.RectF
import android.graphics.drawable.Drawable
import androidx.core.graphics.ColorUtils
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.pow
import kotlin.math.sign
import kotlin.math.sin
import kotlin.random.Random

/** The more readable of ink and white on [background], as in theme.dart. */
fun inkOn(background: Int) =
    if (ColorUtils.calculateLuminance(background) > 0.22) INK else Color.WHITE

const val INK = 0xFF17191C.toInt()
private const val SHADE = 0xFF1B1030.toInt()

/**
 * A smooth stone to put words on. It matches paintStone in pebble.dart, but is
 * squarer so that text fits. Each [seed] gives a slightly different stone.
 */
class StoneDrawable(
    private val color: Int,
    private val seed: Int,
    private val density: Float,
) : Drawable() {
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val stone = Path()
    private val top = Path()
    private val area = RectF()

    override fun onBoundsChange(bounds: Rect) {
        area.set(bounds)
        area.bottom -= SHADOW * density
        stone.set(outline(area))
        stone.offset(-area.width() * 0.004f, -5 * density, top)
    }

    private fun outline(rect: RectF): Path {
        val random = Random(seed)
        val lean = random.nextDouble() * PI * 2
        val bump = random.nextDouble() * PI * 2
        val path = Path()
        fun curve(v: Double) = v.sign * abs(v).pow(0.52)
        for (i in 0 until STEPS) {
            val angle = i * PI * 2 / STEPS
            val wobble = 0.975 + 0.014 * sin(2 * angle + lean) + 0.011 * sin(3 * angle + bump)
            val x = rect.centerX() + rect.width() / 2 * curve(cos(angle)) * wobble
            val y = rect.centerY() + rect.height() / 2 * curve(sin(angle)) * wobble
            if (i == 0) path.moveTo(x.toFloat(), y.toFloat())
            else path.lineTo(x.toFloat(), y.toFloat())
        }
        path.close()
        return path
    }

    override fun draw(canvas: Canvas) {
        // A shadow, so the stone stands out from whatever app is behind it.
        for (i in 1..SHADOW) {
            canvas.save()
            canvas.translate(0f, i * density)
            paint.color = ColorUtils.setAlphaComponent(Color.BLACK, 14)
            canvas.drawPath(stone, paint)
            canvas.restore()
        }
        paint.color = ColorUtils.blendARGB(color, SHADE, 0.16f)
        canvas.drawPath(stone, paint)
        canvas.save()
        canvas.clipPath(stone)
        paint.color = color
        canvas.drawPath(top, paint)
        val random = Random(seed + 1)
        paint.color =
            ColorUtils.setAlphaComponent(ColorUtils.blendARGB(color, SHADE, 0.22f), 178)
        repeat(6) {
            canvas.drawCircle(
                area.left + area.width() * (0.08f + 0.84f * random.nextFloat()),
                area.top + area.height() * (0.72f + 0.18f * random.nextFloat()),
                density * (0.8f + 0.8f * random.nextFloat()),
                paint,
            )
        }
        paint.color = ColorUtils.setAlphaComponent(Color.WHITE, 90)
        val shine = area.height() * 0.07f
        val left = area.left + area.width() * 0.1f
        canvas.drawOval(
            left,
            area.top + area.height() * 0.08f,
            left + area.width() * 0.15f,
            area.top + area.height() * 0.08f + shine,
            paint,
        )
        canvas.restore()
    }

    override fun setAlpha(alpha: Int) = Unit

    override fun setColorFilter(filter: ColorFilter?) = Unit

    @Deprecated("Deprecated in Java")
    override fun getOpacity() = PixelFormat.TRANSLUCENT

    private companion object {
        const val STEPS = 96
        const val SHADOW = 5
    }
}
