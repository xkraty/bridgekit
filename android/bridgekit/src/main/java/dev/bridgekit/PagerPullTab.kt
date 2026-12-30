package dev.bridgekit

import android.annotation.SuppressLint
import android.content.Context
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.Paint
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.text.TextUtils
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.TextView
import com.google.android.material.R
import com.google.android.material.color.MaterialColors
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * What is past the end of a pager's page, while it is pulled: an arrow in a
 * ring that fills, and who or what letting go leads to. TalkBack has the
 * page's own link.
 */
@SuppressLint("ViewConstructor")
internal class PagerPullTab(context: Context, isBelow: Boolean) : LinearLayout(context) {
    private val density = resources.displayMetrics.density
    private val primary = MaterialColors.getColor(this, androidx.appcompat.R.attr.colorPrimary, 0xFF6750A4.toInt())
    private val quiet = MaterialColors.getColor(this, R.attr.colorOnSurfaceVariant, Color.GRAY)
    private val surface = MaterialColors.getColor(this, R.attr.colorSurfaceVariant, 0xFFE7E0EC.toInt())
    private val onSurface = MaterialColors.getColor(this, R.attr.colorOnSurface, 0xFF1C1B1F.toInt())
    private val card = GradientDrawable().apply { cornerRadius = 16 * density }
    private val hint = text(12f, quiet)
    private val label = text(16f, onSurface).apply { setTypeface(typeface, Typeface.BOLD) }
    private val detail = text(14f, quiet)
    private val ring = PagerPullRing(context, isBelow, primary, quiet)

    val tall = 64 * density
    val gap = 12 * density

    init {
        gravity = Gravity.CENTER_VERTICAL
        layoutDirection = resources.configuration.layoutDirection
        background = card
        val side = (16 * density).roundToInt()
        setPadding(side, 0, side, 0)
        addView(ring, LayoutParams((30 * density).roundToInt(), (30 * density).roundToInt()).apply { marginEnd = (12 * density).roundToInt() })
        val name = LinearLayout(context).apply {
            addView(label, LayoutParams(LayoutParams.WRAP_CONTENT, LayoutParams.WRAP_CONTENT).apply { marginEnd = (8 * density).roundToInt() })
            addView(detail)
        }
        addView(LinearLayout(context).apply {
            orientation = VERTICAL
            addView(hint)
            addView(name)
        }, LayoutParams(0, LayoutParams.WRAP_CONTENT, 1f))
    }

    fun placement() = FrameLayout.LayoutParams(FrameLayout.LayoutParams.MATCH_PARENT, tall.roundToInt(), Gravity.TOP).apply {
        marginStart = (16 * density).roundToInt()
        marginEnd = marginStart
    }

    fun show(other: PagerOther, words: String?, progress: Float) {
        val isFull = progress >= 1f
        hint.textOrGone(words)
        label.textOrGone(other.label)
        detail.textOrGone(other.detail)
        card.setColor(if (isFull) MaterialColors.layer(surface, primary, 0.2f) else surface)
        ring.progress = progress
        alpha = min(1f, progress * 3)
    }

    private fun TextView.textOrGone(words: String?) {
        // Setting the same text lays out again, on every move.
        if (text.toString() != words.orEmpty()) text = words
        visibility = if (words.isNullOrEmpty()) View.GONE else View.VISIBLE
    }

    private fun text(size: Float, color: Int) = TextView(context).apply {
        setTextSize(TypedValue.COMPLEX_UNIT_DIP, size)
        setTextColor(color)
        maxLines = 1
        ellipsize = TextUtils.TruncateAt.END
    }
}

@SuppressLint("ViewConstructor")
private class PagerPullRing(context: Context, private val isBelow: Boolean, private val full: Int, private val quiet: Int) : View(context) {
    private val stroke = 2 * resources.displayMetrics.density
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        style = Paint.Style.STROKE
        strokeWidth = stroke
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
    }

    var progress = 0f
        set(value) {
            if (field == value) return
            field = value
            invalidate()
        }

    override fun onDraw(canvas: Canvas) {
        val size = width.toFloat()
        val middle = size / 2
        paint.color = MaterialColors.compositeARGBWithAlpha(quiet, 60)
        canvas.drawCircle(middle, middle, middle - stroke, paint)
        paint.color = full
        canvas.drawArc(stroke, stroke, size - stroke, size - stroke, -90f, 360 * progress, false, paint)

        // The arrow points where the finger goes.
        paint.color = if (progress >= 1f) full else quiet
        val reach = size * 0.2f
        val head = if (isBelow) middle - reach else middle + reach
        val back = if (isBelow) head + reach else head - reach
        canvas.drawLine(middle, middle - reach, middle, middle + reach, paint)
        canvas.drawLine(middle, head, middle - reach, back, paint)
        canvas.drawLine(middle, head, middle + reach, back, paint)
    }
}
