package dev.bridgekit

import android.content.DialogInterface
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Color
import android.graphics.Outline
import android.graphics.drawable.ColorDrawable
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.text.InputType
import android.text.TextUtils
import android.util.Log
import android.util.LruCache
import android.util.TypedValue
import android.view.Gravity
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.view.ViewGroup.LayoutParams.MATCH_PARENT
import android.view.ViewGroup.LayoutParams.WRAP_CONTENT
import android.view.ViewOutlineProvider
import android.view.WindowManager
import android.view.inputmethod.EditorInfo
import android.widget.FrameLayout
import android.widget.ImageView
import android.widget.LinearLayout
import android.widget.ProgressBar
import android.widget.TextView
import androidx.core.content.ContextCompat
import androidx.core.view.ViewCompat
import androidx.core.view.WindowInsetsCompat
import androidx.core.view.updatePadding
import androidx.core.widget.addTextChangedListener
import androidx.recyclerview.widget.LinearLayoutManager
import androidx.recyclerview.widget.RecyclerView
import com.google.android.material.bottomsheet.BottomSheetBehavior
import com.google.android.material.bottomsheet.BottomSheetDialog
import com.google.android.material.bottomsheet.BottomSheetDialogFragment
import com.google.android.material.bottomsheet.BottomSheetDragHandleView
import com.google.android.material.color.MaterialColors
import com.google.android.material.textfield.TextInputEditText
import com.google.android.material.textfield.TextInputLayout
import java.net.HttpURLConnection
import java.net.URL
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * autocomplete's bottom sheet: a title, a search field and the options. It
 * opens a little over half the screen and drags to full height, where the
 * search field takes it too.
 *
 * Back, a tap outside and a drag down answer "cancelled". A sheet Android
 * recreates (the activity rebuilt under it) has nobody to answer, so it
 * closes; the one it replaced already answered as it went.
 */
internal class AutocompleteSheet : BottomSheetDialogFragment() {
    private var request = AutocompleteRequest(title = "")
    private var onReply: ((AutocompleteReply) -> Unit)? = null
    private val state = AutocompleteState()
    private val adapter = OptionsAdapter()

    private var list: RecyclerView? = null
    private var note: TextView? = null
    private var spinner: View? = null

    /** Until it has answered. */
    val isOpen: Boolean get() = onReply != null

    fun setup(request: AutocompleteRequest, onReply: (AutocompleteReply) -> Unit) {
        this.request = request
        this.onReply = onReply
    }

    /** Answers once and closes; later calls do nothing. */
    fun finish(reply: AutocompleteReply) {
        val answer = onReply ?: return
        onReply = null
        answer(reply)
        if (isAdded) dismissAllowingStateLoss()
    }

    fun show(results: AutocompleteResults) {
        if (state.show(results)) update()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (onReply == null) dismissAllowingStateLoss()
    }

    override fun onDismiss(dialog: DialogInterface) {
        super.onDismiss(dialog)
        finish(AutocompleteReply("cancelled"))
    }

    override fun onDestroyView() {
        list = null
        note = null
        spinner = null
        super.onDestroyView()
    }

    override fun onStart() {
        super.onStart()
        val dialog = dialog as? BottomSheetDialog ?: return
        @Suppress("DEPRECATION")
        dialog.window?.setSoftInputMode(WindowManager.LayoutParams.SOFT_INPUT_ADJUST_RESIZE)
        dialog.findViewById<View>(com.google.android.material.R.id.design_bottom_sheet)?.let { sheet ->
            sheet.layoutParams = sheet.layoutParams.apply { height = MATCH_PARENT }
        }
        dialog.behavior.peekHeight = (resources.displayMetrics.heightPixels * PEEK).roundToInt()
    }

    override fun onCreateView(inflater: LayoutInflater, container: ViewGroup?, savedInstanceState: Bundle?): View {
        val context = inflater.context
        val root = LinearLayout(context).apply { orientation = LinearLayout.VERTICAL }

        val title = TextView(context).apply {
            text = request.title
            appearance(com.google.android.material.R.attr.textAppearanceTitleLarge)
            setPadding(dp(24), 0, dp(24), dp(12))
            isAccessibilityHeading = true
        }

        val list = RecyclerView(context).apply {
            layoutManager = LinearLayoutManager(context)
            adapter = this@AutocompleteSheet.adapter
            clipToPadding = false
            itemAnimator = null
        }
        val note = TextView(context).apply {
            appearance(com.google.android.material.R.attr.textAppearanceBodyMedium)
            setTextColor(MaterialColors.getColor(this, com.google.android.material.R.attr.colorOnSurfaceVariant))
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(32), dp(32), dp(32), 0)
            accessibilityLiveRegion = View.ACCESSIBILITY_LIVE_REGION_POLITE
        }
        val spinner = ProgressBar(context)
        val body = FrameLayout(context).apply {
            addView(list, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
            addView(note, FrameLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
            addView(spinner, FrameLayout.LayoutParams(dp(40), dp(40), Gravity.CENTER_HORIZONTAL).apply { topMargin = dp(32) })
        }

        root.addView(BottomSheetDragHandleView(context), LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
        root.addView(title, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
        root.addView(searchField(context), LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT).apply {
            setMargins(root.dp(16), 0, root.dp(16), root.dp(8))
        })
        root.addView(body, LinearLayout.LayoutParams(MATCH_PARENT, 0, 1f))

        // The last options stay clear of the keyboard and the gesture bar.
        ViewCompat.setOnApplyWindowInsetsListener(root) { _, insets ->
            list.updatePadding(bottom = insets.getInsets(WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.ime()).bottom)
            insets
        }

        this.list = list
        this.note = note
        this.spinner = spinner
        update()
        return root
    }

    private fun searchField(context: android.content.Context): View {
        val layout = TextInputLayout(context, null, com.google.android.material.R.attr.textInputOutlinedStyle).apply {
            isHintEnabled = false
            setStartIconDrawable(R.drawable.bridgekit_search)
            endIconMode = TextInputLayout.END_ICON_CLEAR_TEXT
            val radius = dp(28).toFloat()
            setBoxCornerRadii(radius, radius, radius, radius)
        }
        val field = TextInputEditText(layout.context).apply {
            hint = request.placeholder ?: context.getString(R.string.bridgekit_search)
            inputType = InputType.TYPE_CLASS_TEXT or InputType.TYPE_TEXT_FLAG_NO_SUGGESTIONS
            imeOptions = EditorInfo.IME_ACTION_SEARCH or EditorInfo.IME_FLAG_NO_EXTRACT_UI
            // The view's text after a recreation is not the page's.
            isSaveEnabled = false
            addTextChangedListener { text ->
                state.typed(text?.toString().orEmpty())?.let { onReply?.invoke(AutocompleteReply("typing", query = it)) }
            }
            setOnFocusChangeListener { _, focused ->
                if (focused) (dialog as? BottomSheetDialog)?.behavior?.state = BottomSheetBehavior.STATE_EXPANDED
            }
        }
        layout.addView(field, LinearLayout.LayoutParams(MATCH_PARENT, WRAP_CONTENT))
        return layout
    }

    private fun update() {
        val list = list ?: return
        adapter.notifyDataSetChanged()
        list.scrollToPosition(0)
        spinner?.visibility = if (state.loading) View.VISIBLE else View.GONE
        note?.text = if (state.options.isEmpty()) state.results?.note.orEmpty() else ""
    }

    /** The options, and the page's note under them. */
    private inner class OptionsAdapter : RecyclerView.Adapter<RecyclerView.ViewHolder>() {
        private val hasNote: Boolean get() = state.options.isNotEmpty() && !state.results?.note.isNullOrEmpty()

        override fun getItemCount() = state.options.size + if (hasNote) 1 else 0

        override fun getItemViewType(position: Int) = if (position < state.options.size) OPTION else NOTE

        override fun onCreateViewHolder(parent: ViewGroup, viewType: Int): RecyclerView.ViewHolder {
            if (viewType == OPTION) return OptionHolder(OptionRow(parent.context))
            val note = TextView(parent.context).apply {
                layoutParams = RecyclerView.LayoutParams(MATCH_PARENT, WRAP_CONTENT)
                appearance(com.google.android.material.R.attr.textAppearanceBodySmall)
                setTextColor(MaterialColors.getColor(this, com.google.android.material.R.attr.colorOnSurfaceVariant))
                setPadding(dp(24), dp(12), dp(24), dp(12))
            }
            return object : RecyclerView.ViewHolder(note) {}
        }

        override fun onBindViewHolder(holder: RecyclerView.ViewHolder, position: Int) {
            if (holder !is OptionHolder) {
                (holder.itemView as TextView).text = state.results?.note
                return
            }
            val option = state.options[position]
            holder.row.bind(option, chosen = option.value == request.value)
            holder.row.setOnClickListener { finish(AutocompleteReply("picked", value = option.value)) }
        }
    }

    private class OptionHolder(val row: OptionRow) : RecyclerView.ViewHolder(row)

    private companion object {
        const val PEEK = 0.6f
        const val OPTION = 0
        const val NOTE = 1
    }
}

/** One option: its picture, initials or icon, the words, and a tick on the chosen one. */
private class OptionRow(context: android.content.Context) : LinearLayout(context) {
    private val initials = TextView(context)
    private val image = ImageView(context)
    private val avatar = FrameLayout(context)
    private val title = TextView(context)
    private val subtitle = TextView(context)
    private val tick = ImageView(context)
    private var picture: String? = null

    init {
        orientation = HORIZONTAL
        gravity = Gravity.CENTER_VERTICAL
        minimumHeight = dp(56)
        setPadding(dp(24), dp(8), dp(24), dp(8))
        layoutParams = RecyclerView.LayoutParams(MATCH_PARENT, WRAP_CONTENT)
        setBackgroundResource(TypedValue().also { context.theme.resolveAttribute(android.R.attr.selectableItemBackground, it, true) }.resourceId)

        initials.gravity = Gravity.CENTER
        initials.setTextColor(Color.WHITE)
        initials.setTextSize(TypedValue.COMPLEX_UNIT_DIP, 15f)
        initials.importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
        avatar.addView(initials, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
        avatar.addView(image, FrameLayout.LayoutParams(MATCH_PARENT, MATCH_PARENT))
        avatar.clipToOutline = true
        avatar.outlineProvider = object : ViewOutlineProvider() {
            override fun getOutline(view: View, outline: Outline) = outline.setOval(0, 0, view.width, view.height)
        }
        addView(avatar, LayoutParams(dp(40), dp(40)).apply { marginEnd = dp(16) })

        title.appearance(com.google.android.material.R.attr.textAppearanceBodyLarge)
        subtitle.appearance(com.google.android.material.R.attr.textAppearanceBodyMedium)
        subtitle.setTextColor(MaterialColors.getColor(this, com.google.android.material.R.attr.colorOnSurfaceVariant))
        val words = LinearLayout(context).apply { orientation = VERTICAL }
        for (line in listOf(title, subtitle)) {
            line.maxLines = 1
            line.ellipsize = TextUtils.TruncateAt.END
            words.addView(line, LayoutParams(MATCH_PARENT, WRAP_CONTENT))
        }
        addView(words, LayoutParams(0, WRAP_CONTENT, 1f))

        tick.setImageResource(R.drawable.bridgekit_check)
        tick.setColorFilter(Bridgekit.tint(context, null) ?: MaterialColors.getColor(this, androidx.appcompat.R.attr.colorPrimary))
        addView(tick, LayoutParams(dp(24), dp(24)).apply { marginStart = dp(16) })
    }

    fun bind(option: AutocompleteOption, chosen: Boolean) {
        title.text = option.title
        subtitle.text = option.subtitle
        subtitle.visibility = if (option.subtitle.isNullOrEmpty()) GONE else VISIBLE
        tick.visibility = if (chosen) VISIBLE else GONE
        isSelected = chosen

        val icon = Bridgekit.icon(context, option.androidIcon)?.mutate()
        val round = option.image != null || option.initials != null
        avatar.visibility = if (round || icon != null) VISIBLE else GONE
        initials.text = option.initials
        avatar.background = if (round) ColorDrawable(Bridgekit.color(context, option.color) ?: ContextCompat.getColor(context, android.R.color.darker_gray)) else null
        image.setImageDrawable(null)
        if (round) {
            image.scaleType = ImageView.ScaleType.CENTER_CROP
            image.clearColorFilter()
        } else if (icon != null) {
            image.scaleType = ImageView.ScaleType.CENTER_INSIDE
            image.setColorFilter(MaterialColors.getColor(this, com.google.android.material.R.attr.colorOnSurfaceVariant))
            image.setImageDrawable(icon)
        }

        // A row is reused as the list scrolls: only its own picture lands.
        picture = option.image
        option.image?.let { url ->
            RowPictures.load(url, dp(40)) { bitmap -> if (bitmap != null && picture == url) image.setImageBitmap(bitmap) }
        }
    }
}

/** Small pictures by URL, for the process's life. */
internal object RowPictures {
    private val cache = object : LruCache<String, Bitmap>(4 * 1024 * 1024) {
        override fun sizeOf(key: String, value: Bitmap) = value.byteCount
    }
    private val executor = Executors.newFixedThreadPool(4)
    private val main = Handler(Looper.getMainLooper())

    /** Calls [done] on the main thread with a bitmap at least [side] px on each side when the picture has them, or null. */
    fun load(url: String, side: Int, done: (Bitmap?) -> Unit) {
        cache.get(url)?.let {
            done(it)
            return
        }
        executor.execute {
            val bitmap = try {
                decode(download(url), side)
            } catch (error: Exception) {
                Log.w(TAG, "autocomplete: couldn't load $url", error)
                null
            }
            bitmap?.let { cache.put(url, it) }
            main.post { done(bitmap) }
        }
    }

    private fun download(url: String): ByteArray = (URL(url).openConnection() as HttpURLConnection).run {
        connectTimeout = 10_000
        readTimeout = 10_000
        try {
            inputStream.use { it.readBytes() }
        } finally {
            disconnect()
        }
    }

    private fun decode(bytes: ByteArray, side: Int): Bitmap? {
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        val options = BitmapFactory.Options().apply { inSampleSize = sampleSize(bounds.outWidth, bounds.outHeight, side) }
        return BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options)
    }

    /** The largest power of two that leaves both sides at least [side] px. */
    fun sampleSize(width: Int, height: Int, side: Int): Int {
        var sample = 1
        while (minOf(width, height) / (sample * 2) >= max(side, 1)) sample *= 2
        return sample
    }
}

private fun View.dp(value: Int): Int = (value * resources.displayMetrics.density).roundToInt()

private fun TextView.appearance(attribute: Int) {
    val value = TypedValue()
    if (context.theme.resolveAttribute(attribute, value, true)) setTextAppearance(value.resourceId)
}
