package com.openlawyer.android

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.ColorMatrix
import android.graphics.ColorMatrixColorFilter
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.pdf.PdfDocument
import android.net.Uri
import android.os.Build
import androidx.exifinterface.media.ExifInterface
import androidx.camera.core.ImageProxy
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.text.TextRecognition
import com.google.mlkit.vision.text.chinese.ChineseTextRecognizerOptions
import kotlinx.coroutines.suspendCancellableCoroutine
import org.opencv.android.OpenCVLoader
import org.opencv.android.Utils
import org.opencv.core.Core
import org.opencv.core.CvType
import org.opencv.core.Mat
import org.opencv.core.MatOfPoint
import org.opencv.core.MatOfPoint2f
import org.opencv.core.Point
import org.opencv.core.Size
import org.opencv.imgproc.Imgproc
import java.io.ByteArrayInputStream
import java.io.ByteArrayOutputStream
import kotlin.coroutines.resume
import kotlin.math.hypot
import kotlin.math.max
import kotlin.math.min

enum class ScanFilter(val label: String) {
    ORIGINAL("原图"),
    ENHANCE("增强"),
    GRAY("灰度"),
    BW("黑白"),
}

object ScanProcessor {
    // OpenCV 4.9+（Maven Central 官方包）使用 initLocal 加载内置 native 库
    private val opencvReady: Boolean by lazy {
        runCatching { OpenCVLoader.initLocal() }.getOrElse {
            runCatching { OpenCVLoader.initDebug() }.getOrDefault(false)
        }
    }

    fun ensureLoaded(): Boolean = opencvReady

    fun downscale(bitmap: Bitmap, maxSide: Int): Bitmap {
        val maxDim = max(bitmap.width, bitmap.height)
        if (maxDim <= maxSide || maxDim == 0) return bitmap
        val scale = maxSide.toFloat() / maxDim
        val width = (bitmap.width * scale).toInt().coerceAtLeast(1)
        val height = (bitmap.height * scale).toInt().coerceAtLeast(1)
        return Bitmap.createScaledBitmap(bitmap, width, height, true)
    }

    fun rotateBitmap(bitmap: Bitmap, degrees: Float): Bitmap {
        val normalized = ((degrees % 360f) + 360f) % 360f
        if (normalized == 0f) return bitmap
        val matrix = Matrix().apply { postRotate(normalized) }
        return Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, matrix, true)
    }

    fun loadBitmap(context: Context, uri: Uri, maxSide: Int = 2400): Bitmap? {
        return runCatching {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
                val source = ImageDecoder.createSource(context.contentResolver, uri)
                val decoded = ImageDecoder.decodeBitmap(source) { decoder, info, _ ->
                    decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                    val w = info.size.width
                    val h = info.size.height
                    val maxDim = max(w, h)
                    if (maxDim > maxSide && maxDim > 0) {
                        val scale = maxSide.toFloat() / maxDim
                        decoder.setTargetSize((w * scale).toInt().coerceAtLeast(1), (h * scale).toInt().coerceAtLeast(1))
                    }
                }
                downscale(decoded, maxSide)
            } else {
                val bytes = context.contentResolver.openInputStream(uri)?.use { it.readBytes() } ?: return null
                val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
                BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
                var sample = 1
                while (max(bounds.outWidth, bounds.outHeight) / sample > maxSide * 2) sample *= 2
                val options = BitmapFactory.Options().apply { inSampleSize = sample }
                val decoded = BitmapFactory.decodeByteArray(bytes, 0, bytes.size, options) ?: return null
                val orientation = runCatching {
                    ExifInterface(ByteArrayInputStream(bytes)).getAttributeInt(
                        ExifInterface.TAG_ORIENTATION,
                        ExifInterface.ORIENTATION_NORMAL
                    )
                }.getOrDefault(ExifInterface.ORIENTATION_NORMAL)
                val rotated = when (orientation) {
                    ExifInterface.ORIENTATION_ROTATE_90 -> rotateBitmap(decoded, 90f)
                    ExifInterface.ORIENTATION_ROTATE_180 -> rotateBitmap(decoded, 180f)
                    ExifInterface.ORIENTATION_ROTATE_270 -> rotateBitmap(decoded, 270f)
                    else -> decoded
                }
                downscale(rotated, maxSide)
            }
        }.getOrNull()
    }

    fun orderCorners(points: List<Point>): List<Point> {
        if (points.size != 4) return points
        val topLeft = points.minByOrNull { it.x + it.y } ?: points[0]
        val bottomRight = points.maxByOrNull { it.x + it.y } ?: points[2]
        val topRight = points.maxByOrNull { it.x - it.y } ?: points[1]
        val bottomLeft = points.minByOrNull { it.x - it.y } ?: points[3]
        return listOf(topLeft, topRight, bottomRight, bottomLeft)
    }

    /// 使用 OpenCV 自动检测文档四角，返回原图像素坐标 [左上, 右上, 右下, 左下]
    fun detectQuad(bitmap: Bitmap): List<Point>? {
        if (!opencvReady) return null
        return runCatching {
            val source = Mat()
            Utils.bitmapToMat(bitmap, source)
            val maxDim = 720.0
            val scale = min(1.0, maxDim / max(source.cols(), source.rows()))
            val small = Mat()
            if (scale < 1.0) {
                Imgproc.resize(source, small, Size(source.cols() * scale, source.rows() * scale), 0.0, 0.0, Imgproc.INTER_AREA)
            } else {
                source.copyTo(small)
            }
            val gray = Mat()
            Imgproc.cvtColor(small, gray, Imgproc.COLOR_RGBA2GRAY)
            val blurred = Mat()
            Imgproc.GaussianBlur(gray, blurred, Size(5.0, 5.0), 0.0)
            val edges = Mat()
            Imgproc.Canny(blurred, edges, 45.0, 140.0)
            val kernel = Imgproc.getStructuringElement(Imgproc.MORPH_RECT, Size(3.0, 3.0))
            Imgproc.dilate(edges, edges, kernel)
            val contours = ArrayList<MatOfPoint>()
            Imgproc.findContours(edges, contours, Mat(), Imgproc.RETR_LIST, Imgproc.CHAIN_APPROX_SIMPLE)
            val imageArea = small.cols().toDouble() * small.rows()
            var bestPoints: List<Point>? = null
            var bestArea = 0.0
            for (contour in contours) {
                val area = Imgproc.contourArea(contour)
                if (area < imageArea * 0.12) continue
                val curve = MatOfPoint2f(*contour.toArray())
                val approx = MatOfPoint2f()
                Imgproc.approxPolyDP(curve, approx, 0.02 * Imgproc.arcLength(curve, true), true)
                val points = approx.toArray()
                if (points.size == 4 && Imgproc.isContourConvex(MatOfPoint(*points)) && area > bestArea) {
                    bestArea = area
                    bestPoints = points.toList()
                }
            }
            runCatching {
                source.release(); small.release(); gray.release(); blurred.release()
                edges.release(); kernel.release()
            }
            val found = bestPoints ?: return null
            val mapped = found.map { Point(it.x / scale, it.y / scale) }
            orderCorners(mapped)
        }.getOrNull()
    }

    /// 实时分析相机预览帧：检测文档四边形并返回其在画面中的覆盖比例（0f 表示未检测到）。
    /// 供「自动连拍」判断文档已对准且稳定；只做轻量边缘检测，不阻塞预览。
    fun detectDocumentCoverage(image: ImageProxy): Float {
        if (!opencvReady) return 0f
        return runCatching {
            val plane = image.planes[0]
            val width = image.width
            val height = image.height
            if (width < 2 || height < 2) return 0f
            val buffer = plane.buffer
            val rowStride = plane.rowStride
            val pixelStride = plane.pixelStride
            val limit = buffer.limit()
            if (rowStride <= 0 || pixelStride <= 0) return 0f
            val bytes = ByteArray(width * height)
            var out = 0
            for (row in 0 until height) {
                var idx = row * rowStride
                for (col in 0 until width) {
                    bytes[out++] = if (idx < limit) buffer.get(idx) else 0
                    idx += pixelStride
                }
            }
            val src = Mat(height, width, CvType.CV_8UC1)
            src.put(0, 0, bytes)
            val maxDim = 640.0
            val scale = min(1.0, maxDim / max(width, height))
            val small = Mat()
            if (scale < 1.0) {
                Imgproc.resize(src, small, Size(width * scale, height * scale), 0.0, 0.0, Imgproc.INTER_AREA)
            } else {
                src.copyTo(small)
            }
            val blurred = Mat()
            Imgproc.GaussianBlur(small, blurred, Size(5.0, 5.0), 0.0)
            val edges = Mat()
            Imgproc.Canny(blurred, edges, 50.0, 150.0)
            val kernel = Imgproc.getStructuringElement(Imgproc.MORPH_RECT, Size(3.0, 3.0))
            Imgproc.dilate(edges, edges, kernel)
            val contours = ArrayList<MatOfPoint>()
            Imgproc.findContours(edges, contours, Mat(), Imgproc.RETR_LIST, Imgproc.CHAIN_APPROX_SIMPLE)
            val imageArea = small.cols().toDouble() * small.rows()
            var bestArea = 0.0
            for (contour in contours) {
                val area = Imgproc.contourArea(contour)
                if (area < imageArea * 0.16) continue
                val curve = MatOfPoint2f(*contour.toArray())
                val approx = MatOfPoint2f()
                Imgproc.approxPolyDP(curve, approx, 0.02 * Imgproc.arcLength(curve, true), true)
                val pts = approx.toArray()
                if (pts.size == 4 && Imgproc.isContourConvex(MatOfPoint(*pts))) {
                    bestArea = max(bestArea, area)
                }
            }
            runCatching {
                src.release(); small.release(); blurred.release(); edges.release(); kernel.release()
            }
            if (bestArea <= 0.0) 0f else (bestArea / imageArea).toFloat()
        }.getOrDefault(0f)
    }

    /// 四点透视矫正；OpenCV 不可用时回退到 Android 原生 Matrix.setPolyToPoly
    fun warp(bitmap: Bitmap, points: List<Point>): Bitmap {
        if (points.size != 4) return bitmap
        val ordered = orderCorners(points)
        if (!opencvReady) return warpFallback(bitmap, ordered)
        return runCatching {
            val tl = ordered[0]
            val tr = ordered[1]
            val br = ordered[2]
            val bl = ordered[3]
            val width = max(hypot(tr.x - tl.x, tr.y - tl.y), hypot(br.x - bl.x, br.y - bl.y)).toInt().coerceAtLeast(1)
            val height = max(hypot(bl.x - tl.x, bl.y - tl.y), hypot(br.x - tr.x, br.y - tr.y)).toInt().coerceAtLeast(1)
            val src = MatOfPoint2f(tl, tr, br, bl)
            val dst = MatOfPoint2f(
                Point(0.0, 0.0),
                Point(width - 1.0, 0.0),
                Point(width - 1.0, height - 1.0),
                Point(0.0, height - 1.0)
            )
            val transform = Imgproc.getPerspectiveTransform(src, dst)
            val source = Mat()
            Utils.bitmapToMat(bitmap, source)
            val output = Mat()
            Imgproc.warpPerspective(source, output, transform, Size(width.toDouble(), height.toDouble()))
            val result = Bitmap.createBitmap(output.cols(), output.rows(), Bitmap.Config.ARGB_8888)
            Utils.matToBitmap(output, result)
            runCatching { source.release(); output.release() }
            result
        }.getOrElse { warpFallback(bitmap, ordered) }
    }

    private fun warpFallback(bitmap: Bitmap, ordered: List<Point>): Bitmap {
        return runCatching {
            val tl = ordered[0]
            val tr = ordered[1]
            val br = ordered[2]
            val bl = ordered[3]
            val width = max(hypot(tr.x - tl.x, tr.y - tl.y), hypot(br.x - bl.x, br.y - bl.y)).toInt().coerceAtLeast(1)
            val height = max(hypot(bl.x - tl.x, bl.y - tl.y), hypot(br.x - tr.x, br.y - tr.y)).toInt().coerceAtLeast(1)
            val output = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(output)
            canvas.drawColor(Color.WHITE)
            val src = floatArrayOf(
                tl.x.toFloat(), tl.y.toFloat(),
                tr.x.toFloat(), tr.y.toFloat(),
                br.x.toFloat(), br.y.toFloat(),
                bl.x.toFloat(), bl.y.toFloat()
            )
            val dst = floatArrayOf(
                0f, 0f,
                (width - 1).toFloat(), 0f,
                (width - 1).toFloat(), (height - 1).toFloat(),
                0f, (height - 1).toFloat()
            )
            val matrix = Matrix()
            matrix.setPolyToPoly(src, 0, dst, 0, 4)
            canvas.drawBitmap(bitmap, matrix, Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG))
            output
        }.getOrDefault(bitmap)
    }

    fun applyFilter(bitmap: Bitmap, filter: ScanFilter): Bitmap {
        if (filter == ScanFilter.ORIGINAL) return bitmap
        if (!opencvReady) return fallbackFilter(bitmap, filter)
        return runCatching {
            val source = Mat()
            Utils.bitmapToMat(bitmap, source)
            val output = Mat()
            when (filter) {
                ScanFilter.ENHANCE -> {
                    val rgb = Mat()
                    Imgproc.cvtColor(source, rgb, Imgproc.COLOR_RGBA2RGB)
                    val lab = Mat()
                    Imgproc.cvtColor(rgb, lab, Imgproc.COLOR_RGB2Lab)
                    val channels = ArrayList<Mat>()
                    Core.split(lab, channels)
                    val clahe = Imgproc.createCLAHE(2.0, Size(8.0, 8.0))
                    val enhancedL = Mat()
                    clahe.apply(channels[0], enhancedL)
                    channels[0] = enhancedL
                    Core.merge(channels, lab)
                    val enhanced = Mat()
                    Imgproc.cvtColor(lab, enhanced, Imgproc.COLOR_Lab2RGB)
                    val blurred = Mat()
                    Imgproc.GaussianBlur(enhanced, blurred, Size(0.0, 0.0), 2.0)
                    Core.addWeighted(enhanced, 1.35, blurred, -0.35, 0.0, output)
                    runCatching { rgb.release(); lab.release(); enhanced.release(); blurred.release() }
                }
                ScanFilter.GRAY -> {
                    val gray = Mat()
                    Imgproc.cvtColor(source, gray, Imgproc.COLOR_RGBA2GRAY)
                    val clahe = Imgproc.createCLAHE(2.0, Size(8.0, 8.0))
                    val equalized = Mat()
                    clahe.apply(gray, equalized)
                    Imgproc.cvtColor(equalized, output, Imgproc.COLOR_GRAY2RGBA)
                    runCatching { gray.release(); equalized.release() }
                }
                ScanFilter.BW -> {
                    val gray = Mat()
                    Imgproc.cvtColor(source, gray, Imgproc.COLOR_RGBA2GRAY)
                    val blurred = Mat()
                    Imgproc.GaussianBlur(gray, blurred, Size(3.0, 3.0), 0.0)
                    var block = min(gray.cols(), gray.rows()) / 40
                    if (block < 15) block = 15
                    if (block % 2 == 0) block += 1
                    val binary = Mat()
                    Imgproc.adaptiveThreshold(
                        blurred, binary, 255.0,
                        Imgproc.ADAPTIVE_THRESH_GAUSSIAN_C, Imgproc.THRESH_BINARY,
                        block, 10.0
                    )
                    Imgproc.cvtColor(binary, output, Imgproc.COLOR_GRAY2RGBA)
                    runCatching { gray.release(); blurred.release(); binary.release() }
                }
                else -> source.copyTo(output)
            }
            val result = Bitmap.createBitmap(output.cols(), output.rows(), Bitmap.Config.ARGB_8888)
            Utils.matToBitmap(output, result)
            runCatching { source.release(); output.release() }
            result
        }.getOrElse { fallbackFilter(bitmap, filter) }
    }

    private fun fallbackFilter(bitmap: Bitmap, filter: ScanFilter): Bitmap {
        return runCatching {
            val output = Bitmap.createBitmap(bitmap.width, bitmap.height, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(output)
            val saturation = if (filter == ScanFilter.ENHANCE) 0.25f else 0f
            val contrast = when (filter) {
                ScanFilter.ENHANCE -> 1.22f
                ScanFilter.GRAY -> 1.18f
                ScanFilter.BW -> 2.1f
                else -> 1f
            }
            val brightness = when (filter) {
                ScanFilter.ENHANCE -> 8f
                ScanFilter.GRAY -> 4f
                ScanFilter.BW -> 20f
                else -> 0f
            }
            val colorMatrix = ColorMatrix().apply {
                setSaturation(saturation)
        }
            val scale = contrast
            val translate = (-0.5f * scale + 0.5f) * 255f + brightness
            val contrastMatrix = ColorMatrix(floatArrayOf(
                scale, 0f, 0f, 0f, translate,
                0f, scale, 0f, 0f, translate,
                0f, 0f, scale, 0f, translate,
                0f, 0f, 0f, 1f, 0f
            ))
            colorMatrix.postConcat(contrastMatrix)
            val paint = Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG)
            paint.colorFilter = ColorMatrixColorFilter(colorMatrix)
            canvas.drawBitmap(bitmap, 0f, 0f, paint)
            output
        }.getOrDefault(bitmap)
    }

    /// ML Kit 端侧中文 OCR（模型内置在 App 内，离线可用）
    suspend fun recognizeText(bitmap: Bitmap): String {
        if (bitmap.width == 0 || bitmap.height == 0) return ""
        val scaled = if (max(bitmap.width, bitmap.height) > 2400) downscale(bitmap, 2400) else bitmap
        val recognizer = TextRecognition.getClient(ChineseTextRecognizerOptions.Builder().build())
        return try {
            suspendCancellableCoroutine { continuation ->
                val image = InputImage.fromBitmap(scaled, 0)
                recognizer.process(image)
                    .addOnSuccessListener { result ->
                        val text = result.textBlocks.joinToString("\n") { block ->
                            block.lines.joinToString("\n") { it.text }
                        }
                        if (continuation.isActive) continuation.resume(text.trim())
                    }
                    .addOnFailureListener {
                        if (continuation.isActive) continuation.resume("")
                    }
            }
        } finally {
            runCatching { recognizer.close() }
        }
    }

    /// A4 PDF：每页一张扫描图，白底居中，边距 16pt
    fun createPdf(pages: List<Bitmap>): ByteArray {
        val document = PdfDocument()
        val pageWidth = 595
        val pageHeight = 842
        val margin = 16f
        pages.forEachIndexed { index, source ->
            val pageBitmap = if (max(source.width, source.height) > 1700) downscale(source, 1700) else source
            val pageInfo = PdfDocument.PageInfo.Builder(pageWidth, pageHeight, index + 1).create()
            val page = document.startPage(pageInfo)
            val canvas = page.canvas
            canvas.drawColor(Color.WHITE)
            val availableWidth = pageWidth - margin * 2
            val availableHeight = pageHeight - margin * 2
            val scale = min(
                availableWidth / pageBitmap.width.toFloat(),
                availableHeight / pageBitmap.height.toFloat()
            )
            val drawWidth = pageBitmap.width * scale
            val drawHeight = pageBitmap.height * scale
            val left = (pageWidth - drawWidth) / 2f
            val top = (pageHeight - drawHeight) / 2f
            val paint = Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG)
            canvas.drawBitmap(pageBitmap, null, RectF(left, top, left + drawWidth, top + drawHeight), paint)
            document.finishPage(page)
        }
        val out = ByteArrayOutputStream()
        document.writeTo(out)
        document.close()
        return out.toByteArray()
    }
}
