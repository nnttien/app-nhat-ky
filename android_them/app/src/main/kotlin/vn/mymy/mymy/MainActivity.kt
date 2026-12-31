package vn.mymy.mymy

import android.app.Activity
import android.content.ContentValues
import android.content.Intent
import android.graphics.*
import android.media.*
import android.net.Uri
import android.os.*
import android.provider.MediaStore
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import io.flutter.FlutterInjector
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import java.io.*
import java.util.concurrent.Executors
import java.util.zip.ZipEntry
import java.util.zip.ZipInputStream
import java.util.zip.ZipOutputStream
import kotlin.math.max
import kotlin.math.min

class MainActivity : FlutterActivity() {
    private lateinit var channel: MethodChannel
    private val pool = Executors.newSingleThreadExecutor()
    private val ui = Handler(Looper.getMainLooper())
    private var pending: MethodChannel.Result? = null
    private var source: File? = null

    override fun configureFlutterEngine(engine: FlutterEngine) {
        super.configureFlutterEngine(engine)
        channel = MethodChannel(engine.dartExecutor.binaryMessenger, "mymy")
        channel.setMethodCallHandler(::handle)
    }

    override fun onDestroy() {
        pool.shutdown()
        super.onDestroy()
    }

    private fun work(r: MethodChannel.Result, job: () -> Any?) {
        pool.execute {
            try {
                val v = job()
                ui.post { r.success(v) }
            } catch (e: Throwable) {
                ui.post { r.error("native", e.message ?: e.toString(), null) }
            }
        }
    }

    private fun handle(c: MethodCall, r: MethodChannel.Result) {
        when (c.method) {
            "saveAs" -> {
                if (pending != null) return r.error("busy", "Đang có hộp chọn file khác mở", null)
                pending = r
                source = File(c.argument<String>("path")!!)
                ask(CREATE, Intent(Intent.ACTION_CREATE_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE)
                    .setType(c.argument<String>("mime")).putExtra(Intent.EXTRA_TITLE, c.argument<String>("name")))
            }
            "openZip" -> {
                if (pending != null) return r.error("busy", "Đang có hộp chọn file khác mở", null)
                pending = r
                ask(OPEN, Intent(Intent.ACTION_OPEN_DOCUMENT).addCategory(Intent.CATEGORY_OPENABLE).setType("*/*")
                    .putExtra(Intent.EXTRA_MIME_TYPES, arrayOf("application/zip", "application/x-zip-compressed", "application/octet-stream")))
            }
            "saveVideo" -> work(r) { saveVideo(File(c.argument<String>("path")!!), c.argument<String>("name")!!) }
            "zip" -> work(r) { zip(File(c.argument<String>("out")!!), c.argument<List<Map<String, String>>>("items")!!); null }
            "jpeg" -> work(r) {
                val b = decode(File(c.argument<String>("path")!!), c.argument<Int>("max")!!)
                ByteArrayOutputStream().also { b.compress(Bitmap.CompressFormat.JPEG, 82, it) }.toByteArray()
            }
            "video" -> work(r) {
                video(c.argument<List<Map<String, String>>>("slides")!!, c.argument<String>("title")!!, c.argument<String>("subtitle")!!, c.argument<Int>("seconds")!!, c.argument<String>("out")!!)
                null
            }
            else -> r.notImplemented()
        }
    }

    @Suppress("DEPRECATION")
    private fun ask(code: Int, i: Intent) {
        try {
            startActivityForResult(i, code)
        } catch (e: Exception) {
            pending?.error("native", "Máy không có ứng dụng chọn file", null)
            pending = null
        }
    }

    @Deprecated("Deprecated in Java")
    @Suppress("DEPRECATION")
    override fun onActivityResult(code: Int, result: Int, data: Intent?) {
        if (code != CREATE && code != OPEN) return super.onActivityResult(code, result, data)
        val r = pending ?: return
        pending = null
        val uri = data?.data
        if (result != Activity.RESULT_OK || uri == null) return r.success(if (code == CREATE) false else null)
        if (code == CREATE) {
            val src = source!!
            work(r) {
                (contentResolver.openOutputStream(uri, "w") ?: throw IOException("Không ghi được file")).use { o -> src.inputStream().use { it.copyTo(o) } }
                true
            }
        } else work(r) { unzip(uri) }
    }

    private fun saveVideo(src: File, name: String): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q) return false
        val v = ContentValues().apply {
            put(MediaStore.Video.Media.DISPLAY_NAME, name)
            put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
            put(MediaStore.Video.Media.RELATIVE_PATH, "Movies/MyMy")
            put(MediaStore.Video.Media.IS_PENDING, 1)
        }
        val uri = contentResolver.insert(MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY), v) ?: throw IOException("Không tạo được file video")
        try {
            contentResolver.openOutputStream(uri)!!.use { o -> src.inputStream().use { it.copyTo(o) } }
            contentResolver.update(uri, ContentValues().apply { put(MediaStore.Video.Media.IS_PENDING, 0) }, null, null)
        } catch (e: Exception) {
            contentResolver.delete(uri, null, null)
            throw e
        }
        return true
    }

    private fun zip(out: File, items: List<Map<String, String>>) {
        ZipOutputStream(BufferedOutputStream(out.outputStream())).use { z ->
            z.setLevel(1) // Ảnh vốn đã nén.
            for (i in items) {
                z.putNextEntry(ZipEntry(i["name"]!!))
                val t = i["text"]
                if (t != null) z.write(t.toByteArray()) else File(i["path"]!!).inputStream().use { it.copyTo(z) }
                z.closeEntry()
            }
        }
    }

    private fun unzip(uri: Uri): String {
        val dir = File(cacheDir, "nhap-" + System.currentTimeMillis())
        val photos = File(dir, "anh").apply { mkdirs() }
        try {
            ZipInputStream(BufferedInputStream(contentResolver.openInputStream(uri) ?: throw IOException("Không đọc được file"))).use { z ->
                while (true) {
                    val e = z.nextEntry ?: break
                    // Chỉ nhận đúng hai loại file, tên phẳng, để file lạ không ghi ra ngoài thư mục tạm.
                    val target = when {
                        e.name == "data.json" -> File(dir, "data.json")
                        PHOTO.matches(e.name) -> File(photos, e.name.substring(4))
                        else -> null
                    }
                    target?.outputStream()?.use { z.copyTo(it) }
                }
            }
        } catch (e: Exception) {
            dir.deleteRecursively()
            throw e
        }
        return dir.path
    }

    private fun decode(f: File, max: Int): Bitmap {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            return ImageDecoder.decodeBitmap(ImageDecoder.createSource(f)) { d, info, _ ->
                d.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                val big = max(info.size.width, info.size.height)
                if (big > max) d.setTargetSize(max(1, info.size.width * max / big), max(1, info.size.height * max / big))
            }
        }
        val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(f.path, o)
        o.inJustDecodeBounds = false
        o.inSampleSize = 1
        while (max(o.outWidth, o.outHeight) / (o.inSampleSize * 2) >= max) o.inSampleSize *= 2
        val b = BitmapFactory.decodeFile(f.path, o) ?: throw IOException("Không đọc được ảnh")
        val deg = when (ExifInterface(f.path).getAttributeInt(ExifInterface.TAG_ORIENTATION, 1)) {
            ExifInterface.ORIENTATION_ROTATE_90 -> 90f
            ExifInterface.ORIENTATION_ROTATE_180 -> 180f
            ExifInterface.ORIENTATION_ROTATE_270 -> 270f
            else -> return b
        }
        return Bitmap.createBitmap(b, 0, 0, b.width, b.height, Matrix().apply { postRotate(deg) }, true)
    }

    // ---- Video ----

    private fun video(slides: List<Map<String, String>>, title: String, subtitle: String, seconds: Int, out: String) {
        val enc = MediaCodec.createEncoderByType(MIME)
        val fmt = MediaFormat.createVideoFormat(MIME, W, H).apply {
            setInteger(MediaFormat.KEY_COLOR_FORMAT, MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible)
            setInteger(MediaFormat.KEY_BIT_RATE, 5_000_000)
            setInteger(MediaFormat.KEY_FRAME_RATE, FPS)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
        }
        val mux = MediaMuxer(out, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        var track = -1
        val info = MediaCodec.BufferInfo()
        fun drain(end: Boolean) {
            var idle = 0
            while (true) {
                val i = enc.dequeueOutputBuffer(info, if (end) 10_000L else 0L)
                if (i == MediaCodec.INFO_TRY_AGAIN_LATER) {
                    if (!end) return
                    if (++idle > 500) throw IOException("Bộ tạo video không phản hồi")
                } else if (i == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    track = mux.addTrack(enc.outputFormat)
                    mux.start()
                } else if (i >= 0) {
                    idle = 0
                    val b = enc.getOutputBuffer(i)!!
                    if (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG == 0 && info.size > 0) mux.writeSampleData(track, b, info)
                    enc.releaseOutputBuffer(i, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) return
                }
            }
        }

        val per = seconds * FPS
        val intro = 2 * FPS
        val total = intro + slides.size * per
        val px = IntArray(W * H)
        var n = 0
        fun input(): Int {
            var tries = 0
            while (true) {
                val i = enc.dequeueInputBuffer(10_000)
                drain(false)
                if (i >= 0) return i
                if (++tries > 500) throw IOException("Bộ tạo video không phản hồi")
            }
        }
        fun feed(b: Bitmap) {
            b.getPixels(px, 0, W, 0, 0, W, H)
            val i = input()
            val size = fill(enc.getInputImage(i)!!, px)
            enc.queueInputBuffer(i, 0, size, n * 1_000_000L / FPS, 0)
            n++
            if (n % 6 == 0) ui.post { channel.invokeMethod("progress", n.toDouble() / total) }
        }

        try {
            enc.configure(fmt, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            enc.start()
            val frame = Bitmap.createBitmap(W, H, Bitmap.Config.ARGB_8888)
            val cv = Canvas(frame)
            val face = Typeface.createFromAsset(assets, FlutterInjector.instance().flutterLoader().getLookupKeyForAsset("fonts/Mali-Bold.ttf"))
            cv.drawColor(BROWN)
            val a = text(title, face, 66f, Layout.Alignment.ALIGN_CENTER)
            val s = text(subtitle, face, 38f, Layout.Alignment.ALIGN_CENTER)
            draw(cv, a, H / 2f - a.height)
            draw(cv, s, H / 2f + 20)
            repeat(intro) { feed(frame) }

            val smooth = Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG)
            val shade = Paint().apply { shader = LinearGradient(0f, H * .68f, 0f, H.toFloat(), 0, 0xE621130B.toInt(), Shader.TileMode.CLAMP) }
            for (slide in slides) {
                val prev = frame.copy(Bitmap.Config.ARGB_8888, false)
                val photo = decode(File(slide["path"]!!), 1400)
                // Nền: chính ảnh đó, thu thật nhỏ rồi phóng to để thành mờ.
                val tiny = Bitmap.createScaledBitmap(photo, 18, max(1, 18 * photo.height / photo.width), true)
                val back = Bitmap.createBitmap(W, H, Bitmap.Config.ARGB_8888)
                Canvas(back).apply {
                    drawBitmap(tiny, null, box(tiny, max(W / tiny.width.toFloat(), H / tiny.height.toFloat())), smooth)
                    drawColor(0x6621130B)
                }
                val cap = slide["caption"].orEmpty().takeIf { it.isNotBlank() }?.let { text(it, face, 42f, Layout.Alignment.ALIGN_NORMAL) }
                val fit = min(W / photo.width.toFloat(), H / photo.height.toFloat())
                for (k in 0 until per) {
                    cv.drawBitmap(back, 0f, 0f, null)
                    cv.drawBitmap(photo, null, box(photo, fit * (1f + .1f * k / per)), smooth)
                    if (cap != null) {
                        cv.drawRect(0f, H * .68f, W.toFloat(), H.toFloat(), shade)
                        draw(cv, cap, H - 56f - cap.height)
                    }
                    if (k < FADE) cv.drawBitmap(prev, 0f, 0f, Paint().apply { alpha = 255 - 255 * (k + 1) / FADE })
                    feed(frame)
                }
                listOf(prev, photo, tiny, back).forEach { it.recycle() }
            }
            enc.queueInputBuffer(input(), 0, 0, n * 1_000_000L / FPS, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
            drain(true)
            mux.stop()
            frame.recycle()
        } finally {
            runCatching { enc.stop() }
            enc.release()
            runCatching { mux.release() }
        }
    }

    private fun box(b: Bitmap, s: Float): RectF {
        val w = b.width * s
        val h = b.height * s
        return RectF((W - w) / 2, (H - h) / 2, (W + w) / 2, (H + h) / 2)
    }

    private fun text(s: String, f: Typeface, size: Float, al: Layout.Alignment): StaticLayout {
        val p = TextPaint(Paint.ANTI_ALIAS_FLAG).apply { typeface = f; textSize = size; color = Color.WHITE }
        return StaticLayout.Builder.obtain(s, 0, s.length, p, W - 96).setAlignment(al).setMaxLines(6).build()
    }

    private fun draw(c: Canvas, l: StaticLayout, y: Float) {
        c.save()
        c.translate(48f, y)
        l.draw(c)
        c.restore()
    }

    /** Đổi RGB sang YUV 4:2:0 (BT.601) theo đúng cách xếp bộ nhớ của từng máy. Trả về kích thước dữ liệu. */
    private fun fill(img: Image, px: IntArray): Int {
        val (y, u, v) = img.planes
        val yb = y.buffer
        val yBase = yb.position()
        val row = ByteArray(W)
        for (j in 0 until H) {
            val o = j * W
            for (i in 0 until W) {
                val c = px[o + i]
                row[i] = (((66 * (c shr 16 and 255) + 129 * (c shr 8 and 255) + 25 * (c and 255) + 128) shr 8) + 16).toByte()
            }
            yb.position(yBase + j * y.rowStride)
            yb.put(row, 0, W)
        }
        val ub = u.buffer
        val vb = v.buffer
        val uBase = ub.position()
        val vBase = vb.position()
        for (j in 0 until H / 2) {
            for (i in 0 until W / 2) {
                val c = px[j * 2 * W + i * 2]
                val r = c shr 16 and 255
                val g = c shr 8 and 255
                val b = c and 255
                ub.put(uBase + j * u.rowStride + i * u.pixelStride, (((-38 * r - 74 * g + 112 * b + 128) shr 8) + 128).toByte())
                vb.put(vBase + j * v.rowStride + i * v.pixelStride, (((112 * r - 94 * g - 18 * b + 128) shr 8) + 128).toByte())
            }
        }
        return y.rowStride * H * 3 / 2
    }

    companion object {
        const val CREATE = 7101
        const val OPEN = 7102
        const val MIME = "video/avc"
        const val W = 720
        const val H = 1280
        const val FPS = 24
        const val FADE = 12
        val BROWN = 0xFF6B4329.toInt()
        val PHOTO = Regex("""anh/[A-Za-z0-9._-]+""")
    }
}
