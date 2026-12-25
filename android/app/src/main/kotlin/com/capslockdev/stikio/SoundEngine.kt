package com.capslockdev.stikio

import android.media.AudioFormat
import android.media.Image
import android.media.MediaCodec
import android.media.MediaCodecInfo
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMuxer
import java.nio.ByteBuffer
import java.nio.ByteOrder
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.exp
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.math.tanh

/**
 * Moteur des stickers sonores, 100 % MediaCodec (aucune dépendance FFmpeg) :
 *  - analyse d'un son (durée + forme d'onde),
 *  - découpe + effets de voix + volume + fondu → .m4a (AAC),
 *  - assemblage d'un MP4 H.264/AAC 512×512 (sticker + son) que l'éditeur
 *    « Créer un sticker » de WhatsApp sait transformer en sticker sonore.
 */
object SoundEngine {
    const val RATE = 44_100
    const val MAX_SOUND_US = 10_000_000L
    private const val MAX_ANALYZE_US = 10L * 60L * 1_000_000L
    private const val TIMEOUT_US = 10_000L
    private const val INPUT_WAIT_US = 2_000L
    private const val AAC = MediaFormat.MIMETYPE_AUDIO_AAC

    // ------------------------------------------------------------------ PCM

    private fun interface PcmSink {
        fun put(v: Float)
    }

    private class FloatBuf : PcmSink {
        var data = FloatArray(1 shl 16)
        var size = 0
        override fun put(v: Float) {
            if (size == data.size) data = data.copyOf(data.size * 2)
            data[size++] = v
        }
        fun toArray(): FloatArray = data.copyOf(size)
    }

    /**
     * Décode la première piste audio de [path] en mono flottant, en ne gardant
     * que [startUs, endUs[. Renvoie la fréquence d'échantillonnage.
     */
    private fun decode(path: String, startUs: Long, endUs: Long, sink: PcmSink): Int {
        val extractor = MediaExtractor()
        var codec: MediaCodec? = null
        try {
            extractor.setDataSource(path)
            var track = -1
            for (i in 0 until extractor.trackCount) {
                val mime = extractor.getTrackFormat(i).getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("audio/")) {
                    track = i
                    break
                }
            }
            require(track >= 0) { "no_audio_track" }
            val format = extractor.getTrackFormat(track)
            extractor.selectTrack(track)
            if (startUs > 0) extractor.seekTo(startUs, MediaExtractor.SEEK_TO_PREVIOUS_SYNC)

            val dec = MediaCodec.createDecoderByType(format.getString(MediaFormat.KEY_MIME)!!)
            codec = dec
            dec.configure(format, null, null, 0)
            dec.start()

            var rate = format.getInteger(MediaFormat.KEY_SAMPLE_RATE)
            var channels = format.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
            var encoding = AudioFormat.ENCODING_PCM_16BIT
            val info = MediaCodec.BufferInfo()
            var inputDone = false
            var outputDone = false
            var idle = 0
            while (!outputDone) {
                // Tous les tampons libres d'un coup : le décodeur n'attend jamais.
                while (!inputDone) {
                    val idx = dec.dequeueInputBuffer(0)
                    if (idx < 0) break
                    val buf = dec.getInputBuffer(idx)!!
                    val size = extractor.readSampleData(buf, 0)
                    val t = extractor.sampleTime
                    if (size < 0 || t > endUs) {
                        dec.queueInputBuffer(idx, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                        inputDone = true
                    } else {
                        dec.queueInputBuffer(idx, 0, size, t, 0)
                        extractor.advance()
                    }
                }
                val o = dec.dequeueOutputBuffer(info, TIMEOUT_US)
                when {
                    o == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED -> {
                        val f = dec.outputFormat
                        rate = f.getInteger(MediaFormat.KEY_SAMPLE_RATE)
                        channels = f.getInteger(MediaFormat.KEY_CHANNEL_COUNT)
                        if (f.containsKey(MediaFormat.KEY_PCM_ENCODING)) {
                            encoding = f.getInteger(MediaFormat.KEY_PCM_ENCODING)
                        }
                    }
                    o >= 0 -> {
                        idle = 0
                        if (info.size > 0) {
                            val buf = dec.getOutputBuffer(o)!!
                            buf.position(info.offset)
                            buf.limit(info.offset + info.size)
                            val slice = buf.slice().order(ByteOrder.nativeOrder())
                            readFrames(slice, encoding, channels, rate, info.presentationTimeUs, startUs, endUs, sink)
                        }
                        dec.releaseOutputBuffer(o, false)
                        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) outputDone = true
                    }
                    o == MediaCodec.INFO_TRY_AGAIN_LATER && inputDone -> {
                        // Garde-fou : certains décodeurs n'émettent jamais l'EOS.
                        if (++idle > 300) outputDone = true
                    }
                }
            }
            return rate
        } finally {
            try { codec?.stop() } catch (_: Exception) {}
            try { codec?.release() } catch (_: Exception) {}
            try { extractor.release() } catch (_: Exception) {}
        }
    }

    private fun readFrames(
        b: ByteBuffer,
        encoding: Int,
        channels: Int,
        rate: Int,
        ptsUs: Long,
        startUs: Long,
        endUs: Long,
        sink: PcmSink,
    ) {
        val bytesPer = when (encoding) {
            AudioFormat.ENCODING_PCM_FLOAT -> 4
            AudioFormat.ENCODING_PCM_8BIT -> 1
            else -> 2
        }
        val ch = max(1, channels)
        val frames = b.remaining() / (bytesPer * ch)
        var first = 0
        if (ptsUs < startUs) {
            first = min(frames.toLong(), (startUs - ptsUs) * rate / 1_000_000L).toInt()
        }
        var last = frames
        if (endUs != Long.MAX_VALUE) {
            val lim = (endUs - ptsUs) * rate / 1_000_000L
            if (lim < last) last = max(0L, lim).toInt()
        }
        if (first >= last) return
        when (encoding) {
            AudioFormat.ENCODING_PCM_FLOAT -> {
                val fb = b.asFloatBuffer()
                for (f in first until last) {
                    var acc = 0f
                    for (c in 0 until ch) acc += fb.get(f * ch + c)
                    sink.put(acc / ch)
                }
            }
            AudioFormat.ENCODING_PCM_8BIT -> {
                for (f in first until last) {
                    var acc = 0f
                    for (c in 0 until ch) acc += ((b.get(f * ch + c).toInt() and 0xFF) - 128) / 128f
                    sink.put(acc / ch)
                }
            }
            else -> {
                val sb = b.asShortBuffer()
                for (f in first until last) {
                    var acc = 0f
                    for (c in 0 until ch) acc += sb.get(f * ch + c) / 32768f
                    sink.put(acc / ch)
                }
            }
        }
    }

    /** Décode [path] en mono flottant (au plus [maxUs]) : échantillons + fréquence. */
    fun decodeMono(path: String, maxUs: Long): Pair<FloatArray, Int> {
        val buf = FloatBuf()
        val rate = decode(path, 0L, maxUs, buf)
        return buf.toArray() to rate
    }

    /** Rééchantillonne [src] de [fromRate] vers [toRate] Hz. */
    fun resampleRate(src: FloatArray, fromRate: Int, toRate: Int): FloatArray =
        resample(src, fromRate.toDouble() / toRate)

    // -------------------------------------------------------------- Analyse

    /** Durée + crêtes normalisées (0..1) pour dessiner la forme d'onde. */
    /** Durée annoncée par le fichier (ms), sans rien décoder ; 0 si inconnue. */
    fun probe(path: String): Map<String, Any> {
        val extractor = MediaExtractor()
        try {
            extractor.setDataSource(path)
            for (i in 0 until extractor.trackCount) {
                val f = extractor.getTrackFormat(i)
                if (f.getString(MediaFormat.KEY_MIME)?.startsWith("audio/") != true) continue
                val us = if (f.containsKey(MediaFormat.KEY_DURATION)) f.getLong(MediaFormat.KEY_DURATION) else 0L
                return mapOf("durationMs" to us / 1000L)
            }
            throw IllegalArgumentException("no_audio_track")
        } finally {
            extractor.release()
        }
    }

    /**
     * Durée décodée et crêtes (0..1, une par barre). Avec [durationMs] > 0, seul
     * ce passage est lu et ses crêtes restent brutes : l'appelant met à
     * l'échelle quand il a réuni tous les morceaux.
     */
    fun analyze(path: String, buckets: Int, startMs: Long = 0L, durationMs: Long = 0L): Map<String, Any> {
        val part = durationMs > 0L
        val startUs = startMs * 1000L
        val endUs = if (part) startUs + durationMs * 1000L else MAX_ANALYZE_US
        // Crête par bloc de ~10 ms : quelques Ko même pour une chanson entière.
        val blocks = FloatBuf()
        var blockPeak = 0f
        var inBlock = 0
        var total = 0L
        val blockSize = 441
        val rate = decode(path, startUs, endUs) { v ->
            val a = abs(v)
            if (a > blockPeak) blockPeak = a
            total++
            if (++inBlock == blockSize) {
                blocks.put(blockPeak)
                blockPeak = 0f
                inBlock = 0
            }
        }
        if (inBlock > 0) blocks.put(blockPeak)
        val n = blocks.size
        val peaks = DoubleArray(buckets)
        if (n > 0) {
            for (i in 0 until buckets) {
                val a = (i.toLong() * n / buckets).toInt()
                val e = max(a + 1, ((i + 1).toLong() * n / buckets).toInt())
                var p = 0f
                for (k in a until min(e, n)) if (blocks.data[k] > p) p = blocks.data[k]
                peaks[i] = p.toDouble()
            }
        }
        val mx = if (part) 1.0 else peaks.maxOrNull() ?: 0.0
        return mapOf(
            "durationMs" to total * 1000L / max(1, rate),
            "peaks" to peaks.map { if (mx > 0) it / mx else 0.0 },
        )
    }

    // ------------------------------------------------------------- Effets

    /** Rééchantillonnage linéaire : lit la source avec un pas [step]. */
    private fun resample(src: FloatArray, step: Double): FloatArray {
        if (src.isEmpty()) return src
        if (abs(step - 1.0) < 1e-6) return src
        val n = ((src.size - 1) / step).toInt() + 1
        val out = FloatArray(max(1, n))
        for (i in out.indices) {
            val pos = i * step
            val k = pos.toInt()
            val frac = (pos - k).toFloat()
            val a = src[min(k, src.size - 1)]
            val b = src[min(k + 1, src.size - 1)]
            out[i] = a + (b - a) * frac
        }
        return out
    }

    private fun echo(x: FloatArray): FloatArray {
        val delay = (0.23 * RATE).toInt()
        val tail = (0.9 * RATE).toInt()
        val n = min(x.size + tail, (MAX_SOUND_US / 1_000_000L * RATE).toInt())
        val y = FloatArray(n)
        for (i in 0 until n) {
            val dry = if (i < x.size) x[i] else 0f
            y[i] = dry + if (i >= delay) 0.45f * y[i - delay] else 0f
        }
        return y
    }

    private fun robot(x: FloatArray): FloatArray {
        val d = (0.008 * RATE).toInt()
        val comb = FloatArray(x.size)
        for (i in x.indices) comb[i] = x[i] + if (i >= d) 0.5f * comb[i - d] else 0f
        val y = FloatArray(x.size)
        val w = 2.0 * PI * 50.0 / RATE
        for (i in x.indices) {
            val carrier = sin(w * i).toFloat()
            y[i] = 0.8f * comb[i] * carrier + 0.2f * comb[i]
        }
        return y
    }

    private fun megaphone(x: FloatArray): FloatArray {
        // Passe-haut ~600 Hz puis passe-bas ~3,2 kHz, et saturation douce.
        val hpA = exp(-2.0 * PI * 600.0 / RATE).toFloat()
        val lpA = exp(-2.0 * PI * 3200.0 / RATE).toFloat()
        val y = FloatArray(x.size)
        var hpPrevIn = 0f
        var hpPrevOut = 0f
        var lp = 0f
        val norm = tanh(3.0).toFloat()
        for (i in x.indices) {
            val hp = hpA * (hpPrevOut + x[i] - hpPrevIn)
            hpPrevIn = x[i]
            hpPrevOut = hp
            lp = (1 - lpA) * hp + lpA * lp
            y[i] = tanh(3.0 * lp * 2.2).toFloat() / norm
        }
        return y
    }

    private fun applyGain(s: FloatArray, gain: Float, normalize: Boolean) {
        var peak = 0f
        for (v in s) peak = max(peak, abs(v))
        if (peak <= 1e-6f) return
        val g = if (normalize) 0.97f / peak else gain
        for (i in s.indices) {
            val v = s[i] * g
            val a = abs(v)
            // Limiteur doux au-delà de 0,8 pour ne jamais saturer.
            s[i] = if (a <= 0.8f) v else (if (v > 0) 1f else -1f) * (0.8f + 0.2f * tanh((a - 0.8f) / 0.2f))
        }
    }

    private fun fade(s: FloatArray, inMs: Int, outMs: Int) {
        val fi = min(s.size, inMs * RATE / 1000)
        for (i in 0 until fi) s[i] *= i.toFloat() / fi
        val fo = min(s.size, outMs * RATE / 1000)
        for (i in 0 until fo) s[s.size - 1 - i] *= i.toFloat() / fo
    }

    /** Découpe + effet + volume + fondu, puis encode en AAC dans [output] (.m4a). */
    fun process(
        input: String,
        output: String,
        startMs: Long,
        durationMs: Long,
        effect: String,
        gain: Float,
        normalize: Boolean,
        fadeOutMs: Int,
    ): Long {
        val startUs = max(0L, startMs) * 1000L
        val endUs = startUs + min(durationMs * 1000L, MAX_SOUND_US)
        val buf = FloatBuf()
        val rate = decode(input, startUs, endUs, buf)
        var s = buf.toArray()
        require(s.isNotEmpty()) { "empty_audio" }

        val pitch = when (effect) {
            "chipmunk" -> 1.45
            "giant" -> 0.72
            else -> 1.0
        }
        s = resample(s, rate.toDouble() / RATE * pitch)
        s = when (effect) {
            "robot" -> robot(s)
            "echo" -> echo(s)
            "megaphone" -> megaphone(s)
            "reverse" -> s.reversedArray()
            else -> s
        }
        val cap = (MAX_SOUND_US / 1_000_000L * RATE).toInt()
        if (s.size > cap) s = s.copyOf(cap)
        applyGain(s, gain, normalize || effect == "robot" || effect == "megaphone")
        fade(s, 12, fadeOutMs)

        writeM4a(output, encodeAac(s))
        return s.size * 1000L / RATE
    }

    // ------------------------------------------------------------- AAC

    class AacChunk(val data: ByteArray, val ptsUs: Long)
    class AacTrack(val format: MediaFormat, val chunks: List<AacChunk>, val durationUs: Long)

    fun encodeAac(samples: FloatArray): AacTrack {
        val fmt = MediaFormat.createAudioFormat(AAC, RATE, 1).apply {
            setInteger(MediaFormat.KEY_AAC_PROFILE, MediaCodecInfo.CodecProfileLevel.AACObjectLC)
            setInteger(MediaFormat.KEY_BIT_RATE, 96_000)
            setInteger(MediaFormat.KEY_MAX_INPUT_SIZE, 16_384)
        }
        val codec = MediaCodec.createEncoderByType(AAC)
        try {
            codec.configure(fmt, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            codec.start()
            var outFormat: MediaFormat? = null
            val chunks = ArrayList<AacChunk>()
            val info = MediaCodec.BufferInfo()
            var pos = 0
            var inputDone = false
            var outputDone = false
            var idle = 0
            while (!outputDone) {
                if (!inputDone) {
                    val idx = codec.dequeueInputBuffer(INPUT_WAIT_US)
                    if (idx >= 0) {
                        val buf = codec.getInputBuffer(idx)!!
                        buf.clear()
                        buf.order(ByteOrder.nativeOrder())
                        val n = min(min(buf.capacity() / 2, 4096), samples.size - pos)
                        val pts = pos * 1_000_000L / RATE
                        if (n <= 0) {
                            codec.queueInputBuffer(idx, 0, 0, pts, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        } else {
                            for (i in 0 until n) {
                                val v = samples[pos + i].coerceIn(-1f, 1f)
                                buf.putShort((v * 32767f).toInt().toShort())
                            }
                            codec.queueInputBuffer(idx, 0, n * 2, pts, 0)
                            pos += n
                        }
                    }
                }
                // Toutes les sorties prêtes d'un coup : une seule par tour bloquait
                // l'encodeur faute de tampon d'entrée libre (≈ 10 ms par trame).
                var o = codec.dequeueOutputBuffer(info, if (inputDone) TIMEOUT_US else 0L)
                while (o != MediaCodec.INFO_TRY_AGAIN_LATER && !outputDone) {
                    if (o == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        outFormat = codec.outputFormat
                    } else if (o >= 0) {
                        idle = 0
                        val isConfig = info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0
                        if (!isConfig && info.size > 0) {
                            val buf = codec.getOutputBuffer(o)!!
                            buf.position(info.offset)
                            buf.limit(info.offset + info.size)
                            val bytes = ByteArray(info.size)
                            buf.get(bytes)
                            chunks.add(AacChunk(bytes, info.presentationTimeUs))
                        }
                        codec.releaseOutputBuffer(o, false)
                        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) outputDone = true
                    }
                    if (!outputDone) o = codec.dequeueOutputBuffer(info, 0L)
                }
                // Garde-fou : certains encodeurs n'émettent jamais l'EOS.
                if (inputDone && o == MediaCodec.INFO_TRY_AGAIN_LATER && ++idle > 300) outputDone = true
            }
            return AacTrack(
                outFormat ?: error("aac_no_format"),
                chunks,
                samples.size * 1_000_000L / RATE,
            )
        } finally {
            try { codec.stop() } catch (_: Exception) {}
            try { codec.release() } catch (_: Exception) {}
        }
    }

    fun writeM4a(output: String, track: AacTrack) {
        val muxer = MediaMuxer(output, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        try {
            val t = muxer.addTrack(track.format)
            muxer.start()
            writeAudio(muxer, t, track, 0, Long.MAX_VALUE, Long.MAX_VALUE)
            muxer.stop()
        } finally {
            try { muxer.release() } catch (_: Exception) {}
        }
    }

    /** Écrit les trames AAC de [from] jusqu'à [untilUs] (exclues au-delà de [capUs]). */
    fun writeAudio(muxer: MediaMuxer, trackIndex: Int, track: AacTrack, from: Int, untilUs: Long, capUs: Long): Int {
        var i = from
        val wi = MediaCodec.BufferInfo()
        while (i < track.chunks.size) {
            val c = track.chunks[i]
            if (c.ptsUs > untilUs) break
            if (c.ptsUs < capUs) {
                wi.set(0, c.data.size, c.ptsUs, MediaCodec.BUFFER_FLAG_KEY_FRAME)
                muxer.writeSampleData(trackIndex, ByteBuffer.wrap(c.data), wi)
            }
            i++
        }
        return i
    }

    /** N'importe quel son (mp3, ogg, m4a, wav…) → AAC mono 44,1 kHz ≤ 10 s. */
    fun loadAsAac(path: String): AacTrack {
        val buf = FloatBuf()
        val rate = decode(path, 0L, MAX_SOUND_US, buf)
        val s = resample(buf.toArray(), rate.toDouble() / RATE)
        require(s.isNotEmpty()) { "empty_audio" }
        fade(s, 5, 40)
        return encodeAac(s)
    }
}

/**
 * Assemble un MP4 H.264 (+ AAC) à partir d'images RGBA opaques.
 * L'animation boucle jusqu'à couvrir toute la durée du son.
 */
class StickerVideoBuilder(private val width: Int, private val height: Int) {
    private companion object {
        const val TIMEOUT_US = 10_000L
    }

    private val frames = ArrayList<ByteArray>()
    private val durationsUs = ArrayList<Long>()

    val frameCount: Int get() = frames.size

    fun addFrame(rgba: ByteArray, durationMs: Int) {
        require(rgba.size >= width * height * 4) { "bad_frame_size" }
        frames.add(rgbaToI420(rgba))
        durationsUs.add(max(20, durationMs) * 1000L)
    }

    /** Boucle d'animation (durée d'un cycle). */
    val loopUs: Long get() = durationsUs.sum()

    private fun rgbaToI420(rgba: ByteArray): ByteArray {
        val w = width
        val h = height
        val out = ByteArray(w * h * 3 / 2)
        val uOff = w * h
        val vOff = uOff + w * h / 4
        for (y in 0 until h) {
            for (x in 0 until w) {
                val i = (y * w + x) * 4
                val r = rgba[i].toInt() and 0xFF
                val g = rgba[i + 1].toInt() and 0xFF
                val b = rgba[i + 2].toInt() and 0xFF
                out[y * w + x] = (((66 * r + 129 * g + 25 * b + 128) shr 8) + 16).toByte()
            }
        }
        val cw = w / 2
        for (y in 0 until h / 2) {
            for (x in 0 until cw) {
                var r = 0
                var g = 0
                var b = 0
                for (dy in 0..1) {
                    for (dx in 0..1) {
                        val i = ((2 * y + dy) * w + 2 * x + dx) * 4
                        r += rgba[i].toInt() and 0xFF
                        g += rgba[i + 1].toInt() and 0xFF
                        b += rgba[i + 2].toInt() and 0xFF
                    }
                }
                r /= 4; g /= 4; b /= 4
                out[uOff + y * cw + x] = (((-38 * r - 74 * g + 112 * b + 128) shr 8) + 128).coerceIn(0, 255).toByte()
                out[vOff + y * cw + x] = (((112 * r - 94 * g - 18 * b + 128) shr 8) + 128).coerceIn(0, 255).toByte()
            }
        }
        return out
    }

    private fun copyPlane(plane: Image.Plane, src: ByteArray, off: Int, pw: Int, ph: Int) {
        val buf = plane.buffer
        val rs = plane.rowStride
        val ps = plane.pixelStride
        if (ps == 1) {
            for (row in 0 until ph) {
                buf.position(row * rs)
                buf.put(src, off + row * pw, pw)
            }
        } else {
            for (row in 0 until ph) {
                val base = row * rs
                val srcRow = off + row * pw
                for (col in 0 until pw) buf.put(base + col * ps, src[srcRow + col])
            }
        }
    }

    @Suppress("DEPRECATION")
    private fun fillInput(codec: MediaCodec, idx: Int, yuv: ByteArray): Int {
        val w = width
        val h = height
        val image = try { codec.getInputImage(idx) } catch (_: Exception) { null }
        if (image != null) {
            val p = image.planes
            copyPlane(p[0], yuv, 0, w, h)
            copyPlane(p[1], yuv, w * h, w / 2, h / 2)
            copyPlane(p[2], yuv, w * h + w * h / 4, w / 2, h / 2)
            return w * h * 3 / 2
        }
        // Repli : tampon brut, planaire (I420) ou semi-planaire (NV12).
        val buf = codec.getInputBuffer(idx)!!
        buf.clear()
        val cf = try {
            codec.inputFormat.getInteger(MediaFormat.KEY_COLOR_FORMAT)
        } catch (_: Exception) {
            MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Planar
        }
        val semiPlanar = cf == MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420SemiPlanar ||
            cf == MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420PackedSemiPlanar
        if (semiPlanar) {
            buf.put(yuv, 0, w * h)
            val q = w * h / 4
            for (i in 0 until q) {
                buf.put(yuv[w * h + i])
                buf.put(yuv[w * h + q + i])
            }
        } else {
            buf.put(yuv)
        }
        return w * h * 3 / 2
    }

    /** Encode la vidéo dans [output] ; renvoie sa durée en ms. */
    fun build(output: String, audio: SoundEngine.AacTrack?, targetUs: Long): Long {
        require(frames.isNotEmpty()) { "no_frames" }
        // Programme d'affichage : boucle d'animation, une image au moins toutes les 100 ms.
        val schedule = ArrayList<LongArray>() // [indexImage, pts]
        var t = 0L
        var i = 0
        val maxStep = 100_000L
        while (t < targetUs) {
            val d = durationsUs[i]
            var off = 0L
            while (off < d && t + off < targetUs) {
                schedule.add(longArrayOf(i.toLong(), t + off))
                off += maxStep
            }
            t += d
            i = (i + 1) % frames.size
        }
        if (schedule.isEmpty()) schedule.add(longArrayOf(0L, 0L))
        val lastPts = schedule.last()[1]

        val mime = MediaFormat.MIMETYPE_VIDEO_AVC
        val fmt = MediaFormat.createVideoFormat(mime, width, height).apply {
            setInteger(
                MediaFormat.KEY_COLOR_FORMAT,
                MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible,
            )
            setInteger(MediaFormat.KEY_BIT_RATE, 2_000_000)
            setInteger(MediaFormat.KEY_FRAME_RATE, 30)
            setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1)
        }
        val codec = MediaCodec.createEncoderByType(mime)
        val muxer = MediaMuxer(output, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
        var muxerStarted = false
        try {
            codec.configure(fmt, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            codec.start()
            var videoTrack = -1
            var audioTrack = -1
            var audioIdx = 0
            var next = 0
            var inputDone = false
            var outputDone = false
            val info = MediaCodec.BufferInfo()
            val wi = MediaCodec.BufferInfo()
            while (!outputDone) {
                if (!inputDone) {
                    val idx = codec.dequeueInputBuffer(TIMEOUT_US)
                    if (idx >= 0) {
                        if (next >= schedule.size) {
                            codec.queueInputBuffer(idx, 0, 0, lastPts + 1_000, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        } else {
                            val (f, pts) = schedule[next++].let { it[0].toInt() to it[1] }
                            val size = fillInput(codec, idx, frames[f])
                            codec.queueInputBuffer(idx, 0, size, pts, 0)
                        }
                    }
                }
                val o = codec.dequeueOutputBuffer(info, TIMEOUT_US)
                if (o == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                    videoTrack = muxer.addTrack(codec.outputFormat)
                    if (audio != null) audioTrack = muxer.addTrack(audio.format)
                    muxer.start()
                    muxerStarted = true
                } else if (o >= 0) {
                    val isConfig = info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0
                    if (!isConfig && info.size > 0 && muxerStarted) {
                        if (audioTrack >= 0) {
                            audioIdx = SoundEngine.writeAudio(
                                muxer, audioTrack, audio!!, audioIdx, info.presentationTimeUs, targetUs,
                            )
                        }
                        val buf = codec.getOutputBuffer(o)!!
                        buf.position(info.offset)
                        buf.limit(info.offset + info.size)
                        wi.set(
                            info.offset,
                            info.size,
                            info.presentationTimeUs,
                            info.flags and MediaCodec.BUFFER_FLAG_KEY_FRAME,
                        )
                        muxer.writeSampleData(videoTrack, buf, wi)
                    }
                    codec.releaseOutputBuffer(o, false)
                    if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) outputDone = true
                }
            }
            if (audioTrack >= 0) {
                SoundEngine.writeAudio(muxer, audioTrack, audio!!, audioIdx, Long.MAX_VALUE, targetUs)
            }
            check(muxerStarted) { "video_encoder_no_output" }
            muxer.stop()
            return targetUs / 1000L
        } finally {
            try { codec.stop() } catch (_: Exception) {}
            try { codec.release() } catch (_: Exception) {}
            try { muxer.release() } catch (_: Exception) {}
        }
    }
}
