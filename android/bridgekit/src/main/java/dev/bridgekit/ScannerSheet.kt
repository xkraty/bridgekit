package dev.bridgekit

import android.animation.ValueAnimator
import android.annotation.SuppressLint
import android.app.Dialog
import android.content.Context
import android.content.DialogInterface
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.CornerPathEffect
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.util.TypedValue
import android.view.Gravity
import android.view.LayoutInflater
import android.view.View
import android.view.ViewGroup
import android.view.WindowManager
import android.widget.FrameLayout
import android.widget.ImageButton
import android.widget.TextView
import android.graphics.Matrix
import android.graphics.SurfaceTexture
import android.view.MotionEvent
import android.view.ScaleGestureDetector
import android.view.Surface
import android.view.TextureView
import androidx.annotation.OptIn
import androidx.camera.core.Camera
import androidx.camera.core.CameraSelector
import androidx.camera.core.DisplayOrientedMeteringPointFactory
import androidx.camera.core.ExperimentalGetImage
import androidx.camera.core.FocusMeteringAction
import androidx.camera.core.ImageAnalysis
import androidx.camera.core.ImageProxy
import androidx.camera.core.Preview
import androidx.camera.core.SurfaceRequest
import androidx.camera.core.resolutionselector.AspectRatioStrategy
import androidx.camera.core.resolutionselector.ResolutionSelector
import androidx.camera.lifecycle.ProcessCameraProvider
import com.google.mlkit.vision.common.InputImage
import java.util.concurrent.ExecutorService
import java.util.concurrent.Executors
import androidx.core.content.ContextCompat
import androidx.core.view.ViewCompat
import androidx.core.view.WindowCompat
import androidx.core.view.WindowInsetsCompat
import androidx.fragment.app.DialogFragment
import com.google.mlkit.vision.barcode.BarcodeScanner
import com.google.mlkit.vision.barcode.common.Barcode
import kotlin.math.hypot
import kotlin.math.min

/**
 * scan's camera screen: CameraX's preview full screen, a close button and a
 * torch, the viewfinder ([ViewfinderView]) and the outline on the code being
 * read. The first code inside the frame ends it: the outline turns solid with
 * a success haptic, holds [Scan.HOLD_MILLIS], and the screen closes.
 *
 * Back and the close button answer "cancelled". A screen Android recreates
 * (the activity rebuilt under it) has nobody to answer, so it closes; the one
 * it replaced already answered "cancelled" as it went.
 */
internal class ScannerSheet : DialogFragment() {
    private var reader: BarcodeScanner? = null
    private var options: Scan.ViewfinderOptions? = null
    private var wide = false
    private var onFinish: ((Scan.Reply) -> Unit)? = null

    private var camera: Camera? = null
    private var provider: ProcessCameraProvider? = null
    private var analysisExecutor: ExecutorService? = null
    private var overlay: ViewfinderView? = null
    private var read = false
    private var misses = 0
    private var torchOn = false

    fun setup(reader: BarcodeScanner, options: Scan.ViewfinderOptions?, wide: Boolean, onFinish: (Scan.Reply) -> Unit) {
        this.reader = reader
        this.options = options
        this.wide = wide
        this.onFinish = onFinish
    }

    /** Answers once and closes; later calls do nothing. */
    fun finish(reply: Scan.Reply) {
        val done = onFinish ?: return
        onFinish = null
        done(reply)
        if (isAdded) dismissAllowingStateLoss()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        if (onFinish == null) dismissAllowingStateLoss()
    }

    override fun onCreateDialog(savedInstanceState: Bundle?): Dialog {
        val dialog = Dialog(requireContext(), android.R.style.Theme_DeviceDefault_NoActionBar)
        dialog.window?.let { window ->
            window.setLayout(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT)
            window.setBackgroundDrawableResource(android.R.color.black)
            WindowCompat.setDecorFitsSystemWindows(window, false)
            @Suppress("DEPRECATION")
            window.statusBarColor = Color.TRANSPARENT
            @Suppress("DEPRECATION")
            window.navigationBarColor = Color.TRANSPARENT
            window.attributes.layoutInDisplayCutoutMode = WindowManager.LayoutParams.LAYOUT_IN_DISPLAY_CUTOUT_MODE_SHORT_EDGES
            WindowCompat.getInsetsController(window, window.decorView).isAppearanceLightStatusBars = false
            window.setWindowAnimations(android.R.style.Animation_Activity)
        }
        return dialog
    }

    override fun onCreateView(inflater: LayoutInflater, container: ViewGroup?, savedInstanceState: Bundle?): View {
        val context = requireContext()
        val root = FrameLayout(context).apply { setBackgroundColor(Color.BLACK) }
        val preview = CameraPreview(context).apply {
            contentDescription = options?.hintText ?: getString(R.string.bridgekit_scan_description)
        }
        root.addView(preview, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))

        val overlay = ViewfinderView(context, options, wide)
        this.overlay = overlay
        root.addView(overlay, FrameLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.MATCH_PARENT))

        val close = roundButton(context, R.drawable.bridgekit_close, getString(R.string.bridgekit_scan_close)) {
            finish(Scan.Reply("cancelled"))
        }
        val torch = roundButton(context, R.drawable.bridgekit_flash_off, getString(R.string.bridgekit_scan_torch)) {
            torchOn = !torchOn
            camera?.cameraControl?.enableTorch(torchOn)
            (it as ImageButton).setImageResource(if (torchOn) R.drawable.bridgekit_flash_on else R.drawable.bridgekit_flash_off)
            it.isSelected = torchOn
        }.apply { visibility = View.GONE }
        val size = dp(context, 48f).toInt()
        val margin = dp(context, 16f).toInt()
        root.addView(close, FrameLayout.LayoutParams(size, size, Gravity.TOP or Gravity.START).apply { setMargins(margin, margin, margin, margin) })
        root.addView(torch, FrameLayout.LayoutParams(size, size, Gravity.TOP or Gravity.END).apply { setMargins(margin, margin, margin, margin) })

        // The buttons clear the status bar and a cutout; the frame stays centred on the screen.
        ViewCompat.setOnApplyWindowInsetsListener(root) { _, insets ->
            val bars = insets.getInsets(WindowInsetsCompat.Type.systemBars() or WindowInsetsCompat.Type.displayCutout())
            for (button in listOf(close, torch)) {
                (button.layoutParams as FrameLayout.LayoutParams).apply {
                    topMargin = margin + bars.top
                    marginStart = margin + bars.left
                    marginEnd = margin + bars.right
                }
                button.requestLayout()
            }
            insets
        }

        startCamera(preview, torch)
        return root
    }

    /**
     * CameraX's core alone: a preview into [CameraPreview] and an analysis
     * the reader reads, both 4:3 so they see the same part of the sensor.
     * Tap to focus, pinch to zoom.
     */
    @SuppressLint("ClickableViewAccessibility")
    private fun startCamera(preview: CameraPreview, torch: View) {
        val reader = reader ?: return
        val context = requireContext()
        val main = ContextCompat.getMainExecutor(context)
        val ratio = ResolutionSelector.Builder()
            .setAspectRatioStrategy(AspectRatioStrategy.RATIO_4_3_FALLBACK_AUTO_STRATEGY)
            .build()
        val rotation = ContextCompat.getDisplayOrDefault(context).rotation
        val previewCase = Preview.Builder().setResolutionSelector(ratio).setTargetRotation(rotation).build()
        previewCase.setSurfaceProvider(main, preview::provide)
        val executor = Executors.newSingleThreadExecutor()
        analysisExecutor = executor
        val analysis = ImageAnalysis.Builder()
            .setResolutionSelector(ratio)
            .setTargetRotation(rotation)
            .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST)
            .build()
        analysis.setAnalyzer(executor) { image -> analyze(reader, image, preview) }

        val future = ProcessCameraProvider.getInstance(context)
        future.addListener({
            if (view == null) return@addListener
            try {
                val provider = future.get()
                this.provider = provider
                provider.unbindAll()
                val camera = provider.bindToLifecycle(viewLifecycleOwner, CameraSelector.DEFAULT_BACK_CAMERA, previewCase, analysis)
                this.camera = camera
                if (camera.cameraInfo.hasFlashUnit()) torch.visibility = View.VISIBLE
                gestures(preview, camera)
            } catch (error: Exception) {
                Log.w(TAG, "scan: the camera didn't start", error)
                finish(Scan.Reply("unavailable"))
            }
        }, main)
    }

    @OptIn(ExperimentalGetImage::class)
    private fun analyze(reader: BarcodeScanner, image: ImageProxy, preview: CameraPreview) {
        val media = image.image
        if (read || media == null) return image.close()
        val degrees = image.imageInfo.rotationDegrees
        val upright = if (degrees % 180 == 0) image.width to image.height else image.height to image.width
        reader.process(InputImage.fromMediaImage(media, degrees))
            .addOnSuccessListener(ContextCompat.getMainExecutor(preview.context)) { barcodes ->
                if (!read && overlay != null) found(barcodes, preview.mapper(upright.first, upright.second))
            }
            // Until Play services has the reader, every frame fails; keep the camera up.
            .addOnFailureListener { error -> Log.d(TAG, "scan: a frame wasn't read: ${error.message}") }
            .addOnCompleteListener { image.close() }
    }

    @SuppressLint("ClickableViewAccessibility")
    private fun gestures(preview: CameraPreview, camera: Camera) {
        val zoom = ScaleGestureDetector(preview.context, object : ScaleGestureDetector.SimpleOnScaleGestureListener() {
            override fun onScale(detector: ScaleGestureDetector): Boolean {
                val state = camera.cameraInfo.zoomState.value ?: return false
                val ratio = (state.zoomRatio * detector.scaleFactor).coerceIn(state.minZoomRatio, state.maxZoomRatio)
                camera.cameraControl.setZoomRatio(ratio)
                return true
            }
        })
        preview.setOnTouchListener { view, event ->
            zoom.onTouchEvent(event)
            if (event.actionMasked == MotionEvent.ACTION_UP && !zoom.isInProgress && event.eventTime - event.downTime < 300) {
                val display = view.display ?: return@setOnTouchListener true
                val factory = DisplayOrientedMeteringPointFactory(display, camera.cameraInfo, view.width.toFloat(), view.height.toFloat())
                camera.cameraControl.startFocusAndMetering(FocusMeteringAction.Builder(factory.createPoint(event.x, event.y)).build())
                view.performClick()
            }
            true
        }
    }

    /** One frame's codes, in the preview's pixels: outline the one inside the frame, read it. */
    private fun found(barcodes: List<Barcode>, toView: (Float, Float) -> Pair<Float, Float>) {
        val overlay = overlay ?: return
        val placed = barcodes.mapNotNull { barcode ->
            val corners = barcode.cornerPoints?.takeIf { it.size == 4 } ?: return@mapNotNull null
            barcode to corners.flatMap { toView(it.x.toFloat(), it.y.toFloat()).toList() }.toFloatArray()
        }
        val (inside, corners) = placed.firstOrNull { (_, points) ->
            overlay.accepts((points[0] + points[2] + points[4] + points[6]) / 4, (points[1] + points[3] + points[5] + points[7]) / 4)
        } ?: (null to null)
        if (inside == null) {
            // A frame or two without the code doesn't make the outline flicker.
            if (++misses > 3) overlay.hideOutline()
            return
        }
        misses = 0
        corners!!
        val value = inside.rawValue
        if (value.isNullOrEmpty()) {
            overlay.showOutline(corners)
            return
        }
        read = true
        overlay.showOutline(corners, read = true)
        Haptics.constant("success", Build.VERSION.SDK_INT)?.let(overlay::performHapticFeedback)
        val reply = Scan.reply(value, inside.format)
        overlay.postDelayed({ finish(reply) }, Scan.HOLD_MILLIS)
    }

    override fun onCancel(dialog: DialogInterface) {
        super.onCancel(dialog)
        finish(Scan.Reply("cancelled"))
    }

    override fun onDestroyView() {
        camera?.cameraControl?.enableTorch(false)
        provider?.unbindAll()
        analysisExecutor?.shutdown()
        camera = null
        provider = null
        overlay = null
        super.onDestroyView()
    }

    override fun onDestroy() {
        finish(Scan.Reply("cancelled"))
        reader?.close()
        super.onDestroy()
    }

    private fun roundButton(context: Context, icon: Int, label: String, onClick: (View) -> Unit) =
        ImageButton(context).apply {
            setImageResource(icon)
            contentDescription = label
            scaleType = android.widget.ImageView.ScaleType.CENTER
            background = GradientDrawable().apply {
                shape = GradientDrawable.OVAL
                setColor(Color.argb(0x73, 0, 0, 0))
            }
            val ripple = TypedValue()
            if (context.theme.resolveAttribute(android.R.attr.selectableItemBackgroundBorderless, ripple, true)) {
                foreground = ContextCompat.getDrawable(context, ripple.resourceId)
            }
            setOnClickListener(onClick)
        }
}

/**
 * The camera's picture, filling the view and cropped to it (centre crop),
 * upright: a TextureView with the buffer's rotation and crop undone in its
 * transform. [mapper] places the analysis image's points the same way.
 */
internal class CameraPreview(context: Context) : TextureView(context), TextureView.SurfaceTextureListener {
    private var request: SurfaceRequest? = null
    private var rotationDegrees = 0
    private var cameraTransform = true
    private var buffer = android.util.Size(0, 0)

    init {
        surfaceTextureListener = this
    }

    /** Preview's SurfaceProvider: hands over a surface once the texture is there. */
    fun provide(request: SurfaceRequest) {
        this.request?.willNotProvideSurface()
        this.request = request
        buffer = request.resolution
        request.setTransformationInfoListener(ContextCompat.getMainExecutor(context)) { info ->
            rotationDegrees = info.rotationDegrees
            cameraTransform = info.hasCameraTransform()
            updateTransform()
        }
        surfaceTexture?.let(::attach)
    }

    private fun attach(texture: SurfaceTexture) {
        val request = request ?: return
        this.request = null
        texture.setDefaultBufferSize(buffer.width, buffer.height)
        val surface = Surface(texture)
        request.provideSurface(surface, ContextCompat.getMainExecutor(context)) { surface.release() }
        updateTransform()
    }

    override fun onSurfaceTextureAvailable(texture: SurfaceTexture, width: Int, height: Int) = attach(texture)
    override fun onSurfaceTextureSizeChanged(texture: SurfaceTexture, width: Int, height: Int) = updateTransform()
    override fun onSurfaceTextureDestroyed(texture: SurfaceTexture) = true
    override fun onSurfaceTextureUpdated(texture: SurfaceTexture) {}

    override fun onLayout(changed: Boolean, left: Int, top: Int, right: Int, bottom: Int) {
        super.onLayout(changed, left, top, right, bottom)
        updateTransform()
    }

    /**
     * The picture upright and cropped to fill the view. The view stretches
     * the texture over itself; the camera has usually rotated it upright for
     * the phone's natural orientation already (its transform), which leaves
     * the screen's own rotation to undo. Without that transform, the whole
     * rotation is ours.
     */
    private fun updateTransform() {
        if (width == 0 || height == 0 || buffer.width == 0) return
        val viewWidth = width.toFloat()
        val viewHeight = height.toFloat()
        val screen = when (display?.rotation) {
            Surface.ROTATION_90 -> 90
            Surface.ROTATION_180 -> 180
            Surface.ROTATION_270 -> 270
            else -> 0
        }
        // The texture as the view gets it, and what is left to turn.
        val (textureWidth, textureHeight) =
            if (cameraTransform) upright(buffer.width.toFloat(), buffer.height.toFloat(), rotationDegrees + screen)
            else buffer.width.toFloat() to buffer.height.toFloat()
        val turn = if (cameraTransform) -screen else rotationDegrees
        val (shownWidth, shownHeight) = upright(textureWidth, textureHeight, turn)
        val scale = maxOf(viewWidth / shownWidth, viewHeight / shownHeight)
        val matrix = Matrix().apply {
            setScale(textureWidth / viewWidth, textureHeight / viewHeight, viewWidth / 2, viewHeight / 2)
            postRotate(turn.toFloat(), viewWidth / 2, viewHeight / 2)
            postScale(scale, scale, viewWidth / 2, viewHeight / 2)
        }
        setTransform(matrix)
    }

    /** From an upright analysis image of this size to the view's points, cropped as the preview is. */
    fun mapper(imageWidth: Int, imageHeight: Int): (Float, Float) -> Pair<Float, Float> {
        val scale = maxOf(width / imageWidth.toFloat(), height / imageHeight.toFloat())
        return { x, y -> ((x - imageWidth / 2f) * scale + width / 2f) to ((y - imageHeight / 2f) * scale + height / 2f) }
    }

    companion object {
        fun upright(width: Float, height: Float, degrees: Int) =
            if (((degrees % 360) + 360) % 180 == 0) width to height else height to width
    }
}

private fun dp(context: Context, value: Float) =
    TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, value, context.resources.displayMetrics)

/**
 * The frame to aim with (the camera dimmed around it, corner marks on it,
 * a hint under it) and the outline on the code being read. Touches go
 * through to the preview (tap to focus, pinch to zoom).
 */
@SuppressLint("ViewConstructor")
internal class ViewfinderView(
    context: Context,
    private val options: Scan.ViewfinderOptions?,
    private val wide: Boolean
) : FrameLayout(context) {
    private val density = resources.displayMetrics.density
    private val frameRect = RectF()
    private var frame: RectF? = null
    /** The dimmed screen with the frame cut out, and the frame's corner marks; made on layout. */
    private val hole = Path().apply { fillType = Path.FillType.EVEN_ODD }
    private val marks = Path()
    private val outline = Path()
    private val oval = RectF()

    private val dimPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = Color.BLACK
        alpha = ((options?.dimAlpha ?: 0f) * 255).toInt()
        style = Paint.Style.FILL
    }
    private val marksPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = options?.strokeColor ?: Color.WHITE
        style = Paint.Style.STROKE
        strokeWidth = 4 * density
        strokeCap = Paint.Cap.ROUND
        strokeJoin = Paint.Join.ROUND
    }
    private val outlineColor = Color.rgb(0xFF, 0xD6, 0x0A) // iOS's systemYellow, as there
    private val outlineStroke = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = outlineColor
        style = Paint.Style.STROKE
        strokeWidth = 3 * density
        strokeJoin = Paint.Join.ROUND
        setShadowLayer(3 * density, 0f, 0f, Color.argb(0x59, 0, 0, 0))
    }
    private val outlineFill = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        color = outlineColor
        alpha = (0.18f * 255).toInt()
        style = Paint.Style.FILL
    }
    private val hint = TextView(context).apply {
        text = options?.hintText
        visibility = if (options?.hintText == null) GONE else VISIBLE
        setTextColor(Color.WHITE)
        setTextSize(TypedValue.COMPLEX_UNIT_SP, 17f)
        typeface = android.graphics.Typeface.create("sans-serif-medium", android.graphics.Typeface.NORMAL)
        gravity = Gravity.CENTER_HORIZONTAL
        maxLines = 2
        setShadowLayer(3 * density, 0f, 0f, Color.argb(0x80, 0, 0, 0))
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
    }

    /** The outline's corners as drawn (x, y × 4), animating toward [target]. */
    private var shown: FloatArray? = null
    private var target: FloatArray? = null
    private var animator: ValueAnimator? = null

    init {
        setWillNotDraw(false)
        isClickable = false
        isFocusable = false
        importantForAccessibility = IMPORTANT_FOR_ACCESSIBILITY_NO
        addView(hint, LayoutParams(LayoutParams.MATCH_PARENT, LayoutParams.WRAP_CONTENT))
        setLayerType(LAYER_TYPE_HARDWARE, null)
    }

    /** Whether a code centred here is read: inside the frame, or anywhere with none. */
    fun accepts(x: Float, y: Float): Boolean = frame?.contains(x, y) ?: true

    override fun onLayout(changed: Boolean, left: Int, top: Int, right: Int, bottom: Int) {
        val width = (right - left) / density
        val height = (bottom - top) / density
        frame = options?.let {
            val f = Scan.viewfinderFrame(width, height, wide, it.aspect, it.width)
            frameRect.apply { set(f.left * density, f.top * density, f.right * density, f.bottom * density) }
        }
        val side = (32 * density).toInt()
        val hintTop = frame?.let { (it.bottom + 20 * density).toInt() } ?: 0
        hint.measure(
            MeasureSpec.makeMeasureSpec(right - left - 2 * side, MeasureSpec.EXACTLY),
            MeasureSpec.makeMeasureSpec(0, MeasureSpec.UNSPECIFIED)
        )
        hint.layout(side, hintTop, right - left - side, hintTop + hint.measuredHeight)

        hole.reset()
        marks.reset()
        frame?.let { frame ->
            val radius = min(options!!.cornerRadius * density, min(frame.width(), frame.height()) / 2)
            hole.addRect(0f, 0f, (right - left).toFloat(), (bottom - top).toFloat(), Path.Direction.CW)
            hole.addRoundRect(frame, radius, radius, Path.Direction.CW)
            corners(marks, frame, radius, min(frame.width(), frame.height()) / 5)
        }
    }

    override fun onDraw(canvas: Canvas) {
        super.onDraw(canvas)
        if (frame != null) {
            canvas.drawPath(hole, dimPaint)
            canvas.drawPath(marks, marksPaint)
        }
        shown?.let { points ->
            outlinePath(points)
            canvas.drawPath(outline, outlineFill)
            canvas.drawPath(outline, outlineStroke)
        }
    }

    /** The corner rounding follows the code's size; set when the outline moves, not on each draw. */
    private fun rounding(points: FloatArray) {
        var shortest = Float.MAX_VALUE
        for (i in 0 until 4) {
            val j = (i + 1) % 4
            shortest = min(shortest, hypot(points[2 * i] - points[2 * j], points[2 * i + 1] - points[2 * j + 1]))
        }
        val effect = CornerPathEffect(min(6 * density, shortest / 4))
        outlineStroke.pathEffect = effect
        outlineFill.pathEffect = effect
    }

    /** Moves the outline to these corners, animating from where it was; solid once read. */
    fun showOutline(corners: FloatArray, read: Boolean = false) {
        if (read) {
            outlineFill.alpha = (0.4f * 255).toInt()
            outlineStroke.strokeWidth = 4 * density
        }
        val from = shown
        target = corners
        rounding(corners)
        animator?.cancel()
        if (from == null || !ValueAnimator.areAnimatorsEnabled()) {
            shown = corners
            invalidate()
            return
        }
        animator = ValueAnimator.ofFloat(0f, 1f).apply {
            duration = 120
            addUpdateListener { animation ->
                val t = animation.animatedValue as Float
                shown = FloatArray(8) { from[it] + (corners[it] - from[it]) * t }
                invalidate()
            }
            start()
        }
    }

    fun hideOutline() {
        if (shown == null) return
        animator?.cancel()
        shown = null
        target = null
        invalidate()
    }

    /** A closed path through the corners, into [outline]; [rounding] rounds it. */
    private fun outlinePath(points: FloatArray) {
        outline.reset()
        outline.moveTo(points[0], points[1])
        for (i in 1 until 4) outline.lineTo(points[2 * i], points[2 * i + 1])
        outline.close()
    }

    /** The four corner marks: each a rounded corner with a short arm both ways. */
    private fun corners(path: Path, frame: RectF, radius: Float, length: Float) = path.apply {
        val arm = radius + length
        val d = radius * 2
        moveTo(frame.left, frame.top + arm)
        arcTo(oval.apply { set(frame.left, frame.top, frame.left + d, frame.top + d) }, 180f, 90f, false)
        lineTo(frame.left + arm, frame.top)
        moveTo(frame.right - arm, frame.top)
        arcTo(oval.apply { set(frame.right - d, frame.top, frame.right, frame.top + d) }, 270f, 90f, false)
        lineTo(frame.right, frame.top + arm)
        moveTo(frame.right, frame.bottom - arm)
        arcTo(oval.apply { set(frame.right - d, frame.bottom - d, frame.right, frame.bottom) }, 0f, 90f, false)
        lineTo(frame.right - arm, frame.bottom)
        moveTo(frame.left + arm, frame.bottom)
        arcTo(oval.apply { set(frame.left, frame.bottom - d, frame.left + d, frame.bottom) }, 90f, 90f, false)
        lineTo(frame.left, frame.bottom - arm)
    }
}
