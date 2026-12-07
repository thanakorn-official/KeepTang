package com.example.expense_tracker

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ColorSpace
import android.graphics.ImageDecoder
import android.graphics.Matrix
import android.graphics.Rect
import android.media.ExifInterface
import android.os.Build
import com.googlecode.tesseract.android.TessBaseAPI
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel
import io.flutter.plugin.common.StandardMethodCodec
import java.io.File
import java.io.IOException
import kotlin.math.max
import kotlin.math.roundToInt

internal class ThaiSlipTextRecognizer(private val context: Context) {
    companion object {
        private const val CHANNEL = "keeptang/slip_ocr"
        private const val MAX_IMAGE_SIDE = 2600
        private val modelCopyLock = Any()

        fun register(context: Context, messenger: BinaryMessenger): MethodChannel {
            val recognizer = ThaiSlipTextRecognizer(context)
            return MethodChannel(
                messenger,
                CHANNEL,
                StandardMethodCodec.INSTANCE,
                messenger.makeBackgroundTaskQueue(),
            ).apply {
                setMethodCallHandler { call, result ->
                    if (call.method != "recognizeThai" && call.method != "recognizeCode") {
                        result.notImplemented()
                        return@setMethodCallHandler
                    }
                    val path = call.argument<String>("path")
                    if (path.isNullOrBlank()) {
                        result.success(null)
                        return@setMethodCallHandler
                    }
                    try {
                        result.success(
                            if (call.method == "recognizeCode") {
                                recognizer.recognizeCode(File(path))
                            } else {
                                recognizer.recognize(File(path))
                            },
                        )
                    } catch (error: Exception) {
                        // Flutter will continue using its existing recognizer.
                        result.error("thai_ocr_failed", "Thai OCR was unavailable", null)
                    } catch (error: LinkageError) {
                        result.error("thai_ocr_unavailable", "Thai OCR was unavailable", null)
                    }
                }
            }
        }
    }

    private fun recognize(file: File): List<String>? {
        val dataDirectory = prepareModelFiles()
        val image = decodeImage(file) ?: return null
        try {
            val tesseract = TessBaseAPI()
            try {
                if (!tesseract.init(dataDirectory.absolutePath, "tha+eng", TessBaseAPI.OEM_LSTM_ONLY)) {
                    return null
                }
                tesseract.setPageSegMode(TessBaseAPI.PageSegMode.PSM_AUTO)
                tesseract.setImage(image)
                val text = tesseract.getUTF8Text()?.trim().orEmpty()
                if (text.isEmpty()) return null
                val rows = readAlignedRows(tesseract)
                return if (rows.isNotBlank() && rows != text) listOf(rows, text) else listOf(text)
            } finally {
                tesseract.recycle()
            }
        } finally {
            image.recycle()
        }
    }

    /**
     * Second look at the lower part of the slip, where the transaction code is
     * printed over a textured background. The crop is enlarged, stretched to
     * full contrast and thresholded at several levels; each level is read with
     * the English model and returned as its own text so the caller can vote.
     */
    private fun recognizeCode(file: File): List<String>? {
        val dataDirectory = prepareModelFiles()
        val image = decodeImage(file) ?: return null
        try {
            val crop = Bitmap.createBitmap(
                image,
                0,
                (image.height * 0.55).toInt(),
                (image.width * 0.75).toInt().coerceAtLeast(1),
                image.height - (image.height * 0.55).toInt(),
            )
            val scale = if (crop.width < 1500) 2 else 1
            val big = if (scale == 1) crop else Bitmap.createScaledBitmap(
                crop, crop.width * scale, crop.height * scale, true,
            )
            if (big !== crop) crop.recycle()
            try {
                val width = big.width
                val height = big.height
                val pixels = IntArray(width * height)
                big.getPixels(pixels, 0, width, 0, 0, width, height)
                val gray = IntArray(pixels.size) {
                    val p = pixels[it]
                    (((p shr 16) and 0xFF) * 299 + ((p shr 8) and 0xFF) * 587 + (p and 0xFF) * 114) / 1000
                }
                val histogram = IntArray(256)
                for (g in gray) histogram[g]++
                val cut = (gray.size * 0.02).toInt()
                var low = 0
                var seen = 0
                while (low < 255 && seen + histogram[low] <= cut) { seen += histogram[low]; low++ }
                var high = 255
                seen = 0
                while (high > 0 && seen + histogram[high] <= cut) { seen += histogram[high]; high-- }
                val range = (high - low).coerceAtLeast(1)

                val tesseract = TessBaseAPI()
                try {
                    if (!tesseract.init(dataDirectory.absolutePath, "eng", TessBaseAPI.OEM_LSTM_ONLY)) {
                        return null
                    }
                    tesseract.setPageSegMode(TessBaseAPI.PageSegMode.PSM_SINGLE_BLOCK)
                    val texts = mutableListOf<String>()
                    for (threshold in intArrayOf(110, 90, 135)) {
                        val out = IntArray(gray.size) {
                            val stretched = ((gray[it] - low) * 255 / range).coerceIn(0, 255)
                            if (stretched < threshold) 0xFF000000.toInt() else 0xFFFFFFFF.toInt()
                        }
                        val binary = Bitmap.createBitmap(width, height, Bitmap.Config.ARGB_8888)
                        try {
                            binary.setPixels(out, 0, width, 0, 0, width, height)
                            tesseract.setImage(binary)
                            val text = tesseract.getUTF8Text()?.trim().orEmpty()
                            if (text.isNotEmpty()) texts.add(text)
                        } finally {
                            binary.recycle()
                        }
                    }
                    return texts
                } finally {
                    tesseract.recycle()
                }
            } finally {
                big.recycle()
            }
        } finally {
            image.recycle()
        }
    }

    private data class TextLine(val text: String, val bounds: Rect)

    private fun readAlignedRows(tesseract: TessBaseAPI): String {
        val iterator = tesseract.getResultIterator() ?: return ""
        val level = TessBaseAPI.PageIteratorLevel.RIL_TEXTLINE
        val lines = mutableListOf<TextLine>()
        try {
            iterator.begin()
            do {
                val text = iterator.getUTF8Text(level)?.trim().orEmpty()
                val bounds = iterator.getBoundingRect(level)
                if (text.isNotEmpty() && bounds != null && !bounds.isEmpty) {
                    lines.add(TextLine(text, bounds))
                }
            } while (iterator.next(level))
        } finally {
            iterator.delete()
        }

        // Receipts often put labels and values in separate columns. OCR may
        // return the whole label column before the first value.
        val rows = mutableListOf<MutableList<TextLine>>()
        for (line in lines.sortedBy { it.bounds.centerY() }) {
            val currentRow = rows.lastOrNull()
            if (currentRow != null && currentRow.all { isSameRow(it.bounds, line.bounds) }) {
                currentRow.add(line)
            } else {
                rows.add(mutableListOf(line))
            }
        }
        return rows.joinToString("\n") { row ->
            row.sortedBy { it.bounds.left }.joinToString(" ") { it.text }
        }
    }

    private fun isSameRow(first: Rect, second: Rect): Boolean {
        val overlap = minOf(first.bottom, second.bottom) - max(first.top, second.top)
        return overlap * 2 >= minOf(first.height(), second.height()) &&
            (first.right <= second.left || second.right <= first.left)
    }

    private fun prepareModelFiles(): File = synchronized(modelCopyLock) {
        val dataDirectory = File(context.noBackupFilesDir, "tesseract-4.1.0")
        val modelDirectory = File(dataDirectory, "tessdata")
        if (!modelDirectory.isDirectory && !modelDirectory.mkdirs()) {
            throw IOException("Could not prepare OCR model directory")
        }
        for ((language, fileSize) in mapOf("tha" to 1_072_600L, "eng" to 4_113_088L)) {
            val name = "$language.traineddata"
            val model = File(modelDirectory, name)
            if (model.isFile && model.length() == fileSize) continue

            val staged = File.createTempFile(language, ".tmp", modelDirectory)
            try {
                context.assets.open("ocr/$name").use { source ->
                    staged.outputStream().use { output -> source.copyTo(output) }
                }
                if (staged.length() != fileSize || !staged.renameTo(model)) {
                    throw IOException("Could not install OCR model")
                }
            } finally {
                staged.delete()
            }
        }
        dataDirectory
    }

    private fun decodeImage(file: File): Bitmap? {
        if (!file.isFile) return null
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.P) {
            // ImageDecoder applies the image orientation before OCR.
            return ImageDecoder.decodeBitmap(ImageDecoder.createSource(file)) { decoder, info, _ ->
                decoder.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
                decoder.setTargetColorSpace(ColorSpace.get(ColorSpace.Named.SRGB))
                val maxSide = max(info.size.width, info.size.height)
                if (maxSide > MAX_IMAGE_SIDE) {
                    val ratio = MAX_IMAGE_SIDE.toDouble() / maxSide
                    decoder.setTargetSize(
                        (info.size.width * ratio).roundToInt().coerceAtLeast(1),
                        (info.size.height * ratio).roundToInt().coerceAtLeast(1),
                    )
                }
            }
        }

        val options = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(file.absolutePath, options)
        val maxSide = max(options.outWidth, options.outHeight)
        if (maxSide <= 0) return null
        var sampleSize = 1
        while (maxSide / sampleSize > MAX_IMAGE_SIDE) sampleSize *= 2
        options.inJustDecodeBounds = false
        options.inSampleSize = sampleSize
        val bitmap = BitmapFactory.decodeFile(file.absolutePath, options) ?: return null
        return applyExifOrientation(file, bitmap)
    }

    private fun applyExifOrientation(file: File, bitmap: Bitmap): Bitmap {
        val orientation = try {
            ExifInterface(file.absolutePath).getAttributeInt(
                ExifInterface.TAG_ORIENTATION,
                ExifInterface.ORIENTATION_NORMAL,
            )
        } catch (error: IOException) {
            ExifInterface.ORIENTATION_NORMAL
        }
        val transform = Matrix()
        when (orientation) {
            ExifInterface.ORIENTATION_FLIP_HORIZONTAL -> transform.setScale(-1f, 1f)
            ExifInterface.ORIENTATION_ROTATE_180 -> transform.setRotate(180f)
            ExifInterface.ORIENTATION_FLIP_VERTICAL -> transform.setScale(1f, -1f)
            ExifInterface.ORIENTATION_TRANSPOSE -> {
                transform.setRotate(90f)
                transform.postScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_ROTATE_90 -> transform.setRotate(90f)
            ExifInterface.ORIENTATION_TRANSVERSE -> {
                transform.setRotate(-90f)
                transform.postScale(-1f, 1f)
            }
            ExifInterface.ORIENTATION_ROTATE_270 -> transform.setRotate(-90f)
            else -> return bitmap
        }
        try {
            return Bitmap.createBitmap(bitmap, 0, 0, bitmap.width, bitmap.height, transform, true)
        } finally {
            bitmap.recycle()
        }
    }
}
