package com.bharneyjb.pebbly

import android.animation.AnimatorInflater
import android.animation.ValueAnimator
import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.text.TextUtils
import android.view.Gravity
import android.view.MotionEvent
import android.view.View
import android.view.ViewConfiguration
import android.view.animation.AccelerateInterpolator
import android.view.animation.LinearInterpolator
import android.view.animation.OvershootInterpolator
import android.widget.LinearLayout
import android.widget.TextView
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.hypot
import kotlin.math.roundToInt
import kotlin.math.sin

/**
 * A reminder built like a task's stack. A big stone carries the todo, two
 * or three are the buttons, and the person's pebble hops on top. [onAnswer] gets what
 * they chose, or null if they flicked it away.
 */
@SuppressLint("ViewConstructor")
class ReminderPopupView(
    context: Context,
    notice: Notice,
    private val onAnswer: (String?) -> Unit,
) : LinearLayout(context) {
    private val density = resources.displayMetrics.density
    private val slop = ViewConfiguration.get(context).scaledTouchSlop
    private var answered = false
    private var startX = 0f
    private var startY = 0f

    private val pebble = HoppingPebble(context)
    private val message = stone(notice.color, seed = 3).apply {
        setPadding(dp(30), dp(22), dp(30), dp(28))
        minimumHeight = dp(96)
        addView(text(notice.title, 19f, "700Bold", inkOn(notice.color), lines = 3))
        addView(text(notice.body, 14f, "400Regular", inkOn(notice.color), lines = 1))
        setOnClickListener { answer(ReminderNotification.OPEN) }
    }
    private val buttons = LinearLayout(context).apply {
        clipChildren = false
        clipToPadding = false
        val choices = buildList {
            add(button("Done", INK, seed = 5, ReminderNotification.DONE) to 0.42f)
            if (notice.ask) {
                add(button("More time", Color.WHITE, 9, ReminderNotification.LATER) to 0.55f)
                add(button("Tomorrow", Color.WHITE, 6, ReminderNotification.TOMORROW) to 0.56f)
            } else {
                add(button("Snooze 10 min", Color.WHITE, 9, ReminderNotification.SNOOZE) to 0.58f)
            }
        }
        // Three don't fit side by side in large text, so they stack up.
        val stacked = choices.size > 2 && resources.configuration.fontScale > 1.2f
        orientation = if (stacked) VERTICAL else HORIZONTAL
        for ((view, share) in choices) {
            addView(
                view,
                if (stacked) LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT)
                else LayoutParams(0, LayoutParams.MATCH_PARENT, share),
            )
        }
    }

    init {
        orientation = VERTICAL
        clipChildren = false
        clipToPadding = false
        setPadding(dp(12), 0, dp(12), dp(16))
        addView(
            pebble,
            LayoutParams(dp(PEBBLE), dp(PEBBLE * 0.86f + HEADROOM)).apply {
                gravity = Gravity.CENTER_HORIZONTAL
                bottomMargin = -dp(9) // Stands on the stone, not behind it.
            },
        )
        addView(message, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT))
        addView(
            buttons,
            LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT).apply {
                topMargin = -dp(3)
            },
        )
        pebble.translationZ = 1f
        // The big stone gives a little under each landing.
        pebble.onMove = { landing ->
            message.pivotY = message.height.toFloat()
            message.scaleY = 1 - 0.035f * landing
            pebble.translationY = message.height * 0.035f * landing
        }
    }

    // Coming and going

    /** Drops the stones in, bottom one first, and then the pebble. */
    fun enter(animate: Boolean) {
        if (!animate) return
        for ((order, stone) in listOf(buttons, message, pebble).withIndex()) {
            stone.translationY = -dp(380).toFloat()
            stone.rotation = if (order % 2 == 0) -5f else 5f
            stone.animate()
                .translationY(0f)
                .rotation(0f)
                .setStartDelay(order * 110L)
                .setDuration(480)
                .setInterpolator(OvershootInterpolator(0.9f))
                .withEndAction { if (stone === pebble) pebble.hop() }
        }
    }

    fun leave(then: () -> Unit) {
        pebble.stop()
        answered = true
        if (!ValueAnimator.areAnimatorsEnabled() || !isAttachedToWindow || alpha == 0f) {
            then()
            return
        }
        animate()
            .translationY(-height.toFloat())
            .setDuration(200)
            .setInterpolator(AccelerateInterpolator())
            .withEndAction(then)
    }

    private fun answer(action: String?) {
        if (answered) return
        answered = true
        onAnswer(action)
    }

    // Flicking it away

    override fun onInterceptTouchEvent(event: MotionEvent): Boolean {
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                startX = event.rawX
                startY = event.rawY
            }
            MotionEvent.ACTION_MOVE ->
                return hypot(event.rawX - startX, event.rawY - startY) > slop
        }
        return false
    }

    @SuppressLint("ClickableViewAccessibility") // Tapping is up to the stones.
    override fun onTouchEvent(event: MotionEvent): Boolean {
        if (answered) return true
        val x = event.rawX - startX
        val y = minOf(event.rawY - startY, 0f)
        when (event.actionMasked) {
            MotionEvent.ACTION_DOWN -> {
                startX = event.rawX
                startY = event.rawY
            }
            MotionEvent.ACTION_MOVE -> {
                translationX = x
                translationY = y
                rotation = x / width * 8
                alpha = 1 - (abs(x) / width).coerceAtMost(0.7f)
            }
            MotionEvent.ACTION_UP, MotionEvent.ACTION_CANCEL -> {
                val far = abs(x) > width * 0.3f || -y > dp(48)
                if (far && event.actionMasked == MotionEvent.ACTION_UP) {
                    animate()
                        .translationX(if (abs(x) > -y) (if (x > 0) 1 else -1) * width * 1.2f else x)
                        .alpha(0f)
                        .setDuration(140)
                        .withEndAction { answer(null) }
                } else {
                    animate().translationX(0f).translationY(0f).rotation(0f).alpha(1f)
                        .setDuration(220)
                        .setInterpolator(OvershootInterpolator())
                }
            }
        }
        return true
    }

    // Pieces

    private fun stone(color: Int, seed: Int) = LinearLayout(context).apply {
        orientation = VERTICAL
        gravity = Gravity.CENTER
        background = StoneDrawable(color, seed, density)
        isClickable = true
    }

    private fun button(label: String, color: Int, seed: Int, action: String) =
        text(label, 15f, "600SemiBold", inkOn(color), lines = 2).apply {
            background = StoneDrawable(color, seed, density)
            minimumHeight = dp(60)
            setPadding(dp(14), dp(8), dp(14), dp(16))
            stateListAnimator = AnimatorInflater.loadStateListAnimator(context, R.animator.press)
            accessibilityDelegate = ButtonRole
            setOnClickListener { answer(action) }
        }

    private fun text(words: String, size: Float, font: String, color: Int, lines: Int) =
        TextView(context).apply {
            text = words
            textSize = size
            typeface = font(font)
            setTextColor(color)
            gravity = Gravity.CENTER
            maxLines = lines
            ellipsize = TextUtils.TruncateAt.END
        }

    private fun font(name: String) = try {
        Typeface.createFromAsset(
            context.assets,
            "flutter_assets/assets/fonts/Lexend-$name.ttf",
        )
    } catch (_: RuntimeException) {
        Typeface.DEFAULT_BOLD
    }

    private fun dp(value: Int) = (value * density).roundToInt()

    private fun dp(value: Float) = (value * density).roundToInt()

    private object ButtonRole : AccessibilityDelegate() {
        override fun onInitializeAccessibilityNodeInfo(
            host: View,
            info: android.view.accessibility.AccessibilityNodeInfo,
        ) {
            super.onInitializeAccessibilityNodeInfo(host, info)
            info.className = android.widget.Button::class.java.name
        }
    }

    private companion object {
        const val PEBBLE = 92f
        const val HEADROOM = 46f // Space to hop in.
    }
}

/** The person's pebble, moving like it does on the full-screen notice. */
private class HoppingPebble(context: Context) : View(context) {
    private val awake: Bitmap = PebbleImages.awake(context)
    private val blinking: Bitmap = PebbleImages.blinking(context)
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG or Paint.FILTER_BITMAP_FLAG)
    private val place = RectF()
    private val life = ValueAnimator.ofFloat(0f, 1f).apply {
        duration = 1750 // One bar of the ring.
        repeatCount = ValueAnimator.INFINITE
        interpolator = LinearInterpolator()
        addUpdateListener { pose(it.animatedValue as Float) }
    }
    private var lift = 0f
    private var squash = 0f
    private var lean = 0f
    private var blink = false

    /** Told how hard the pebble is landing, from 0 to 1. */
    var onMove: (Float) -> Unit = {}

    fun hop() = life.start()

    fun stop() = life.cancel()

    override fun onDetachedFromWindow() {
        stop()
        super.onDetachedFromWindow()
    }

    /** Two hops and a rest, as in reminder_page.dart. */
    private fun pose(t: Float) {
        lift = 0f
        squash = 0f
        lean = 0f
        var landed = 0f
        for ((start, length, size) in HOPS) {
            val hop = (t - start) / length
            if (hop > 0 && hop < 1) {
                lift = wave(hop) * size
                squash = -0.08f * wave(hop) * size
                lean = sin(hop * PI * 2).toFloat() * 4f * size
            }
            val landing = (t - start - length) / 0.09f
            if (landing > 0 && landing < 1) {
                squash = wave(landing) * 0.16f * size
                landed = wave(landing) * size
            }
        }
        blink = t in 0.82f..0.88f
        onMove(landed)
        invalidate()
    }

    private fun wave(t: Float) = sin(t * PI).toFloat()

    override fun onDraw(canvas: Canvas) {
        val tall = width * awake.height / awake.width.toFloat()
        // Leaves room for the stretch at the top of a hop.
        val headroom = (height - tall) * 0.82f
        canvas.translate(width / 2f, height - lift * headroom)
        canvas.rotate(lean)
        canvas.scale(1 + squash, 1 - squash)
        place.set(-width / 2f, -tall, width / 2f, 0f)
        canvas.drawBitmap(if (blink) blinking else awake, null, place, paint)
    }

    private companion object {
        val HOPS = listOf(Triple(0.05f, 0.26f, 1f), Triple(0.36f, 0.2f, 0.55f))
    }
}
