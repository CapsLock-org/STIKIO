package com.capslockdev.stikio

import android.graphics.Bitmap
import android.graphics.ImageFormat
import android.media.Image
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.os.Build
import java.io.ByteArrayOutputStream
import java.nio.ByteBuffer
import kotlin.math.max
import kotlin.math.min
import kotlin.math.roundToInt

/**
 * Images d'une vidéo, en JPEG.
 *
 * Pourquoi un décodeur à nous : MediaMetadataRetriever (OPTION_CLOSEST) relance
 * un décodeur à chaque image et redécode depuis l'image clé précédente. Sur une
 * vidéo à images clés espacées (enregistrement d'écran : une toutes les
 * quelques secondes), 36 images coûtaient ~25 s alors que le fichier est local.
 * Ici : un seul décodeur, un seul passage dans l'ordre, et une conversion
 * YUV → RGB faite directement à la taille voulue.
 */
object VideoFrames {
    private const val TIMEOUT_US = 10_000L
    private const val TOLERANCE_US = 1_000L
    private val HDR_TRANSFERS = setOf(MediaFormat.COLOR_TRANSFER_ST2084, MediaFormat.COLOR_TRANSFER_HLG)

    /** Vidéo ou appareil non pris en charge par [sequence] (HDR, sortie illisible…). */
    class Unsupported(message: String) : Exception(message)

    /**
     * Image affichée à chaque instant de [timesMs] (croissants) — la première
     * dont l'horodatage atteint l'instant, comme un lecteur après un seek exact.
     * Un seul passage de décodage.
     */
    fun sequence(path: String, timesMs: LongArray, maxSize: Int, quality: Int): List<ByteArray> {
        if (timesMs.isEmpty()) return emptyList()
        val targetsUs = LongArray(timesMs.size) { timesMs[it] * 1000L }
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            extractor.setDataSource(path)
            val track = (0 until extractor.trackCount).firstOrNull {
                extractor.getTrackFormat(it).getString(MediaFormat.KEY_MIME)?.startsWith("video/") == true
            } ?: throw Unsupported("no_video_track")
            val format = extractor.getTrackFormat(track)
            if (format.intOr(MediaFormat.KEY_COLOR_TRANSFER, 0) in HDR_TRANSFERS) throw Unsupported("hdr")
            val mime = format.getString(MediaFormat.KEY_MIME) ?: throw Unsupported("no_mime")
            val rotation = format.intOr(MediaFormat.KEY_ROTATION, 0)
            extractor.selectTrack(track)
            extractor.seekTo(targetsUs[0], MediaExtractor.SEEK_TO_PREVIOUS_SYNC)

            // Sortie lisible par le processeur : Image YUV_420_888.
            format.setInteger(
                MediaFormat.KEY_COLOR_FORMAT,
                MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible,
            )
            val c = MediaCodec.createDecoderByType(mime)
            codec = c
            c.configure(format, null, null, 0)
            c.start()

            val converter = YuvConverter(maxSize)
            val jpeg = ByteArrayOutputStream()
            val info = MediaCodec.BufferInfo()
            val out = ArrayList<ByteArray>(targetsUs.size)
            var next = 0
            var inputDone = false
            var idle = 0
            var colors: YuvColors? = null
            var last: ByteArray? = null
            val deadline = System.nanoTime() + 30_000_000_000L

            while (next < targetsUs.size) {
                if (System.nanoTime() > deadline) throw Unsupported("timeout")
                if (!inputDone) {
                    val inIdx = c.dequeueInputBuffer(TIMEOUT_US)
                    if (inIdx >= 0) {
                        val buf = c.getInputBuffer(inIdx) ?: throw Unsupported("no_input_buffer")
                        val size = extractor.readSampleData(buf, 0)
                        if (size < 0) {
                            c.queueInputBuffer(inIdx, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        } else {
                            c.queueInputBuffer(inIdx, 0, size, extractor.sampleTime, 0)
                            extractor.advance()
                        }
                    }
                }
                val outIdx = c.dequeueOutputBuffer(info, TIMEOUT_US)
                when {
                    outIdx == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> colors = null
                    outIdx >= 0 -> {
                        idle = 0
                        val eos = (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0
                        val pts = info.presentationTimeUs
                        if (info.size > 0 && pts + TOLERANCE_US >= targetsUs[next]) {
                            val image = c.getOutputImage(outIdx) ?: throw Unsupported("no_image")
                            val bytes = try {
                                val col = colors ?: YuvColors.of(c.outputFormat, format, image).also { colors = it }
                                val bmp = converter.toBitmap(image, rotation, col)
                                jpeg.reset()
                                bmp.compress(Bitmap.CompressFormat.JPEG, quality, jpeg)
                                bmp.recycle()
                                jpeg.toByteArray()
                            } finally {
                                image.close()
                            }
                            // Une même image sert tous les instants qu'elle couvre.
                            while (next < targetsUs.size && targetsUs[next] <= pts + TOLERANCE_US) {
                                out.add(bytes)
                                next++
                            }
                            last = bytes
                        }
                        c.releaseOutputBuffer(outIdx, false)
                        if (eos) break
                    }
                    inputDone && ++idle > 300 -> break // ~3 s sans image après la fin
                }
            }
            // Vidéo terminée avant le dernier instant : on répète la dernière image.
            val tail = last ?: throw Unsupported("no_frame")
            while (out.size < targetsUs.size) out.add(tail)
            return out
        } finally {
            try { codec?.stop() } catch (_: Exception) {}
            try { codec?.release() } catch (_: Exception) {}
            try { extractor.release() } catch (_: Exception) {}
        }
    }

    /** Vignettes rapides : image clé la plus proche (un petit décodage chacune). */
    fun keyframes(path: String, timesMs: LongArray, maxSize: Int, quality: Int): List<ByteArray> =
        retrieverFrames(path, timesMs, maxSize, quality, MediaMetadataRetriever.OPTION_CLOSEST_SYNC)

    /** Ancienne méthode, en secours : image exacte, mais un décodage complet par image. */
    fun closest(path: String, timesMs: LongArray, maxSize: Int, quality: Int): List<ByteArray> =
        retrieverFrames(path, timesMs, maxSize, quality, MediaMetadataRetriever.OPTION_CLOSEST)

    private fun retrieverFrames(
        path: String,
        timesMs: LongArray,
        maxSize: Int,
        quality: Int,
        option: Int,
    ): List<ByteArray> {
        val retriever = MediaMetadataRetriever()
        try {
            retriever.setDataSource(path)
            val out = ArrayList<ByteArray>(timesMs.size)
            val jpeg = ByteArrayOutputStream()
            for (t in timesMs) {
                val bmp = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                    retriever.getScaledFrameAtTime(t * 1000L, option, maxSize, maxSize)
                } else {
                    retriever.getFrameAtTime(t * 1000L, option)
                }
                if (bmp == null) {
                    // Garde la place de l'image manquante.
                    out.lastOrNull()?.let { out.add(it) }
                    continue
                }
                val scaled = scaleDown(bmp, maxSize)
                jpeg.reset()
                scaled.compress(Bitmap.CompressFormat.JPEG, quality, jpeg)
                out.add(jpeg.toByteArray())
                if (scaled !== bmp) scaled.recycle()
                bmp.recycle()
            }
            return out
        } finally {
            try { retriever.release() } catch (_: Exception) {}
        }
    }

    private fun scaleDown(bmp: Bitmap, maxSize: Int): Bitmap {
        val largest = max(bmp.width, bmp.height)
        if (largest <= maxSize) return bmp
        val k = maxSize.toFloat() / largest
        return Bitmap.createScaledBitmap(
            bmp,
            max(1, (bmp.width * k).roundToInt()),
            max(1, (bmp.height * k).roundToInt()),
            true,
        )
    }

    private fun MediaFormat.intOr(key: String, fallback: Int): Int =
        try {
            if (containsKey(key)) getInteger(key) else fallback
        } catch (_: Exception) {
            fallback
        }

    /** Coefficients YCbCr → RGB (virgule fixe, ×1024). */
    private class YuvColors(standard: Int, fullRange: Boolean) {
        val yOff = if (fullRange) 0 else 16
        val yMul: Int
        val rCr: Int
        val gCb: Int
        val gCr: Int
        val bCb: Int

        init {
            val (kr, kb) = when (standard) {
                MediaFormat.COLOR_STANDARD_BT709 -> 0.2126 to 0.0722
                MediaFormat.COLOR_STANDARD_BT2020 -> 0.2627 to 0.0593
                else -> 0.299 to 0.114
            }
            val kg = 1.0 - kr - kb
            val ys = if (fullRange) 1.0 else 255.0 / 219.0
            val cs = if (fullRange) 1.0 else 255.0 / 224.0
            yMul = (ys * 1024).roundToInt()
            rCr = (2 * (1 - kr) * cs * 1024).roundToInt()
            bCb = (2 * (1 - kb) * cs * 1024).roundToInt()
            gCb = (2 * kb * (1 - kb) / kg * cs * 1024).roundToInt()
            gCr = (2 * kr * (1 - kr) / kg * cs * 1024).roundToInt()
        }

        companion object {
            /** Couleurs annoncées par le décodeur, sinon le fichier, sinon le défaut d'Android. */
            fun of(output: MediaFormat?, input: MediaFormat, image: Image): YuvColors {
                fun read(key: String): Int =
                    listOfNotNull(output, input)
                        .map { it.intOr(key, 0) }
                        .firstOrNull { it != 0 } ?: 0
                val w = image.cropRect.width().takeIf { it > 0 } ?: image.width
                val h = image.cropRect.height().takeIf { it > 0 } ?: image.height
                val standard = read(MediaFormat.KEY_COLOR_STANDARD).takeIf { it != 0 } ?: defaultStandard(w, h)
                val range = read(MediaFormat.KEY_COLOR_RANGE)
                return YuvColors(standard, range == MediaFormat.COLOR_RANGE_FULL)
            }

            /** Même règle qu'Android (ColorUtils) : SD → BT.601, 4K → BT.2020, sinon BT.709. */
            private fun defaultStandard(w: Int, h: Int): Int {
                val big = max(w, h)
                val small = min(w, h)
                return when {
                    big >= 3840 || w.toLong() * h >= 3840L * 1634 -> MediaFormat.COLOR_STANDARD_BT2020
                    small <= 576 && big <= 720 -> MediaFormat.COLOR_STANDARD_BT601_PAL
                    else -> MediaFormat.COLOR_STANDARD_BT709
                }
            }
        }
    }

    /**
     * YUV_420_888 → Bitmap ARGB, rotation appliquée et réduite à [maxSize]
     * (moyenne sur k×k pixels pour éviter le crénelage).
     */
    private class YuvConverter(private val maxSize: Int) {
        private var yData = ByteArray(0)
        private var uData = ByteArray(0)
        private var vData = ByteArray(0)
        private var argb = IntArray(0)

        fun toBitmap(image: Image, rotation: Int, colors: YuvColors): Bitmap {
            if (image.format != ImageFormat.YUV_420_888) throw Unsupported("image_format_${image.format}")
            val crop = image.cropRect
            val cl = crop.left.coerceIn(0, image.width - 1)
            val ct = crop.top.coerceIn(0, image.height - 1)
            val cw = (if (crop.width() > 0) crop.width() else image.width).coerceAtMost(image.width - cl)
            val ch = (if (crop.height() > 0) crop.height() else image.height).coerceAtMost(image.height - ct)

            val planes = image.planes
            yData = copy(planes[0].buffer, yData)
            uData = copy(planes[1].buffer, uData)
            vData = copy(planes[2].buffer, vData)
            val yRow = planes[0].rowStride
            val yPix = planes[0].pixelStride
            val uRow = planes[1].rowStride
            val uPix = planes[1].pixelStride
            val vRow = planes[2].rowStride
            val vPix = planes[2].pixelStride

            val rot = ((rotation % 360) + 360) % 360
            val swap = rot == 90 || rot == 270
            val rw = if (swap) ch else cw
            val rh = if (swap) cw else ch
            val s = min(1.0, maxSize.toDouble() / max(rw, rh))
            val ow = max(1, (rw * s).roundToInt())
            val oh = max(1, (rh * s).roundToInt())
            val k = min(min(cw, ch), (rw.toDouble() / ow).roundToInt().coerceIn(1, 4))

            // Coin du carré source pour chaque colonne (ox) / ligne (oy) de sortie.
            // Rotation horaire r : (sx, sy) = r0 (rx, ry) · r90 (ry, ch-rx)
            //                                 r180 (cw-rx, ch-ry) · r270 (cw-ry, rx)
            val fromOx = IntArray(ow) { ox ->
                val rx = (ox + 0.5) * rw / ow
                when (rot) {
                    0 -> boxStart(rx, cw, k)
                    90 -> boxStart(ch - rx, ch, k)
                    180 -> boxStart(cw - rx, cw, k)
                    else -> boxStart(rx, ch, k)
                }
            }
            val fromOy = IntArray(oh) { oy ->
                val ry = (oy + 0.5) * rh / oh
                when (rot) {
                    0 -> boxStart(ry, ch, k)
                    90 -> boxStart(ry, cw, k)
                    180 -> boxStart(ch - ry, ch, k)
                    else -> boxStart(cw - ry, cw, k)
                }
            }

            val n = ow * oh
            if (argb.size < n) argb = IntArray(n)
            val y = yData
            val u = uData
            val v = vData
            val half = k / 2
            val area = k * k
            for (oy in 0 until oh) {
                val rowBase = oy * ow
                for (ox in 0 until ow) {
                    val sx = if (swap) fromOy[oy] else fromOx[ox]
                    val sy = if (swap) fromOx[ox] else fromOy[oy]
                    var sum = 0
                    var row = (ct + sy) * yRow + (cl + sx) * yPix
                    for (j in 0 until k) {
                        var p = row
                        for (i in 0 until k) {
                            sum += y[p].toInt() and 0xFF
                            p += yPix
                        }
                        row += yRow
                    }
                    val cx = (cl + sx + half) shr 1
                    val cy = (ct + sy + half) shr 1
                    val cb = (u[cy * uRow + cx * uPix].toInt() and 0xFF) - 128
                    val cr = (v[cy * vRow + cx * vPix].toInt() and 0xFF) - 128
                    val l = (sum / area - colors.yOff) * colors.yMul
                    val r = (l + colors.rCr * cr + 512) shr 10
                    val g = (l - colors.gCb * cb - colors.gCr * cr + 512) shr 10
                    val b = (l + colors.bCb * cb + 512) shr 10
                    argb[rowBase + ox] = (0xFF shl 24) or (clamp(r) shl 16) or (clamp(g) shl 8) or clamp(b)
                }
            }
            return Bitmap.createBitmap(argb, 0, ow, ow, oh, Bitmap.Config.ARGB_8888)
        }

        private fun boxStart(center: Double, len: Int, k: Int): Int =
            (center - k / 2.0).toInt().coerceIn(0, max(0, len - k))

        private fun clamp(c: Int): Int = if (c < 0) 0 else if (c > 255) 255 else c

        private fun copy(src: ByteBuffer, dst: ByteArray): ByteArray {
            val b = src.duplicate()
            b.rewind()
            val n = b.remaining()
            val arr = if (dst.size >= n) dst else ByteArray(n)
            b.get(arr, 0, n)
            return arr
        }
    }
}
