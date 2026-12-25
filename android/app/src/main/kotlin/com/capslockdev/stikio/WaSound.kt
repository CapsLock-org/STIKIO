package com.capslockdev.stikio

import android.content.Context
import android.media.MediaCodec
import android.media.MediaCodecList
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.os.Build
import android.util.Log
import androidx.core.content.pm.PackageInfoCompat
import java.io.File
import java.io.FileOutputStream
import java.io.OutputStream
import java.nio.ByteOrder
import java.util.concurrent.ConcurrentHashMap
import kotlin.math.abs
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sqrt

/**
 * Son d'un sticker dans un pack WhatsApp (« Sticker sounds » de
 * WhatsApp/stickers, 10 déc. 2026 ; WhatsApp Android 2.26.48.10 ou plus).
 *
 * Règles de WhatsApp :
 *  - Opus dans un conteneur Ogg (.opus, recommandé) ou AAC dans un MP4
 *    (.m4a) sans liste d'édition (boîte edts) ; l'extension dit le vrai format ;
 *  - 1 000 000 octets et 10 s au plus ; nom de 128 caractères au plus ;
 *  - mono et volume homogène conseillés.
 * Un seul son refusé et WhatsApp refuse TOUT le pack : [inspect] refait donc
 * ses contrôles, et le ContentProvider ne déclare jamais un son qui les rate.
 */
object WaSound {
    private const val TAG = "WaSound"
    const val MAX_BYTES = 1_000_000L
    const val MAX_DURATION_MS = 10_000L
    private const val MAX_NAME_CHARS = 128

    /** On garde un peu moins de 10 s : arrondis et amorce AAC. */
    private const val KEEP_US = 9_900_000L
    private const val OPUS_RATE = 48_000
    private const val OPUS_BITRATE = 32_000
    private const val DEFAULT_PRE_SKIP = 312
    private const val TIMEOUT_US = 10_000L
    private const val INPUT_WAIT_US = 2_000L

    /** Volume visé : RMS ≈ −18 dBFS, crête ≤ −1 dBFS. */
    private const val TARGET_RMS = 0.126f
    private const val PEAK_CEILING = 0.89f

    class Verdict(val error: String?, val durationMs: Long)

    fun isSupportedName(name: String?): Boolean {
        if (name.isNullOrEmpty() || name.length > MAX_NAME_CHARS) return false
        if (name.contains('/') || name.contains("..")) return false
        val ext = when {
            name.endsWith(".opus") -> ".opus"
            name.endsWith(".m4a") -> ".m4a"
            else -> return false
        }
        return name.length > ext.length
    }

    fun mimeType(name: String): String = if (name.endsWith(".m4a")) "audio/mp4" else "audio/ogg"

    // ----------------------------------------------------------- Conversion

    /**
     * Convertit n'importe quel son en son de sticker WhatsApp :
     * [outputBase].opus (Android 10+) ou, à défaut, [outputBase].m4a.
     * Le fichier est contrôlé comme WhatsApp le fait, puis relu par le
     * décodeur d'Android ; un Opus raté se rabat sur l'AAC.
     */
    fun prepare(input: String, outputBase: String): Map<String, Any> {
        val t0 = System.nanoTime()
        val (raw, rate) = SoundEngine.decodeMono(input, KEEP_US)
        require(raw.isNotEmpty()) { "empty_audio" }
        val opusFile = File("$outputBase.opus")
        val m4aFile = File("$outputBase.m4a")
        opusFile.delete()
        m4aFile.delete()
        val tDecode = System.nanoTime()

        val s48 = shape(SoundEngine.resampleRate(raw, rate, OPUS_RATE), OPUS_RATE)
        val opus = encodeOpus(s48)
        val tEncode = System.nanoTime()
        if (opus != null) {
            try {
                writeOggOpus(opusFile, opus, s48.size)
                val v = inspectFile(opusFile)
                val err = v.error ?: verifyDecodes(opusFile, s48.size * 1000L / OPUS_RATE)
                Log.i(
                    TAG,
                    "${opusFile.name} : ${opusFile.length()} o, ${v.durationMs} ms ; décodage " +
                        "${(tDecode - t0) / 1_000_000} ms, Opus ${(tEncode - tDecode) / 1_000_000} ms, " +
                        "contrôle ${(System.nanoTime() - tEncode) / 1_000_000} ms" + (err?.let { " → $it" } ?: ""),
                )
                if (err == null) return describe(opusFile, "opus", v.durationMs)
                Log.w(TAG, "Opus refusé ($err) : repli AAC")
            } catch (e: Exception) {
                Log.w(TAG, "Opus impossible ($e) : repli AAC")
            }
            opusFile.delete()
        }

        val s44 = shape(SoundEngine.resampleRate(raw, rate, SoundEngine.RATE), SoundEngine.RATE)
        SoundEngine.writeM4a(m4aFile.path, SoundEngine.encodeAac(s44))
        val v = inspectFile(m4aFile)
        if (v.error != null) {
            m4aFile.delete()
            error("wa_sound_${v.error}")
        }
        return describe(m4aFile, "m4a", v.durationMs)
    }

    private fun describe(f: File, format: String, durationMs: Long): Map<String, Any> = mapOf(
        "path" to f.path,
        "name" to f.name,
        "bytes" to f.length(),
        "durationMs" to durationMs,
        "format" to format,
    )

    /** ≤ 9,9 s, volume homogène, micro-fondus contre les clics. */
    private fun shape(src: FloatArray, rate: Int): FloatArray {
        val keep = (KEEP_US * rate / 1_000_000L).toInt()
        val s = if (src.size > keep) src.copyOf(keep) else src.copyOf()
        var peak = 0f
        var sum = 0.0
        for (v in s) {
            val a = abs(v)
            if (a > peak) peak = a
            sum += (v * v).toDouble()
        }
        if (peak > 1e-4f && s.isNotEmpty()) {
            val rms = sqrt(sum / s.size).toFloat()
            var g = (if (rms > 1e-5f) TARGET_RMS / rms else 1f).coerceIn(0.25f, 8f)
            if (peak * g > PEAK_CEILING) g = PEAK_CEILING / peak
            for (i in s.indices) s[i] *= g
        }
        val fi = min(s.size, rate / 200)
        for (i in 0 until fi) s[i] *= i.toFloat() / fi
        val fo = min(s.size, rate / 50)
        for (i in 0 until fo) s[s.size - 1 - i] *= i.toFloat() / fo
        return s
    }

    /** Relit le fichier avec le décodeur d'Android : durée attendue à ±120 ms. */
    private fun verifyDecodes(file: File, expectedMs: Long): String? = try {
        val (pcm, rate) = SoundEngine.decodeMono(file.path, MAX_DURATION_MS * 1000L + 500_000L)
        val ms = pcm.size * 1000L / max(1, rate)
        if (abs(ms - expectedMs) > 120) "decode_${ms}ms" else null
    } catch (e: Exception) {
        "decode_failed"
    }

    // ------------------------------------------------------------ Opus / Ogg

    private class OpusStream(val packets: List<ByteArray>, val preSkip: Int)

    /** Encodeur Opus d'Android (Android 10+), 48 kHz mono, 32 kbit/s. */
    private fun encodeOpus(samples: FloatArray): OpusStream? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q || samples.isEmpty()) return null
        val format = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_OPUS, OPUS_RATE, 1).apply {
            setInteger(MediaFormat.KEY_BIT_RATE, OPUS_BITRATE)
        }
        val name = try {
            MediaCodecList(MediaCodecList.REGULAR_CODECS).findEncoderForFormat(format)
        } catch (_: Exception) {
            null
        } ?: return null
        val codec = try {
            MediaCodec.createByCodecName(name)
        } catch (_: Exception) {
            return null
        }
        try {
            codec.configure(format, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE)
            codec.start()
            val packets = ArrayList<ByteArray>()
            var preSkip = -1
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
                        val n = min(min(buf.capacity() / 2, 960 * 4), samples.size - pos)
                        val pts = pos * 1_000_000L / OPUS_RATE
                        if (n <= 0) {
                            codec.queueInputBuffer(idx, 0, 0, pts, MediaCodec.BUFFER_FLAG_END_OF_STREAM)
                            inputDone = true
                        } else {
                            for (i in 0 until n) {
                                buf.putShort((samples[pos + i].coerceIn(-1f, 1f) * 32767f).toInt().toShort())
                            }
                            codec.queueInputBuffer(idx, 0, n * 2, pts, 0)
                            pos += n
                        }
                    }
                }
                // Toutes les sorties prêtes d'un coup (sinon l'entrée se bloque).
                var o = codec.dequeueOutputBuffer(info, if (inputDone) TIMEOUT_US else 0L)
                while (o != MediaCodec.INFO_TRY_AGAIN_LATER && !outputDone) {
                    if (o >= 0) {
                        idle = 0
                        val out = codec.getOutputBuffer(o)
                        if (out != null && info.size > 0) {
                            out.position(info.offset)
                            out.limit(info.offset + info.size)
                            val bytes = ByteArray(info.size)
                            out.get(bytes)
                            if (info.flags and MediaCodec.BUFFER_FLAG_CODEC_CONFIG != 0) {
                                if (preSkip < 0) preSkip = preSkipOf(bytes)
                            } else {
                                packets.add(bytes)
                            }
                        }
                        codec.releaseOutputBuffer(o, false)
                        if (info.flags and MediaCodec.BUFFER_FLAG_END_OF_STREAM != 0) outputDone = true
                    } else if (o == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED) {
                        val csd = codec.outputFormat.getByteBuffer("csd-0")
                        if (csd != null && preSkip < 0) {
                            val b = ByteArray(csd.remaining())
                            csd.duplicate().get(b)
                            preSkip = preSkipOf(b)
                        }
                    }
                    if (!outputDone) o = codec.dequeueOutputBuffer(info, 0L)
                }
                // Garde-fou : certains encodeurs n'émettent jamais l'EOS.
                if (inputDone && o == MediaCodec.INFO_TRY_AGAIN_LATER && ++idle > 300) outputDone = true
            }
            if (packets.isEmpty()) return null
            return OpusStream(packets, if (preSkip in 0..65535) preSkip else DEFAULT_PRE_SKIP)
        } catch (e: Exception) {
            Log.w(TAG, "Encodeur Opus : $e")
            return null
        } finally {
            try { codec.stop() } catch (_: Exception) {}
            try { codec.release() } catch (_: Exception) {}
        }
    }

    /** Pré-saut de l'en-tête OpusHead, seul ou dans le format à marqueurs « AOPUSHDR ». */
    private fun preSkipOf(config: ByteArray): Int {
        val i = indexOf(config, "OpusHead")
        if (i < 0 || i + 12 > config.size) return -1
        return (config[i + 10].toInt() and 0xFF) or ((config[i + 11].toInt() and 0xFF) shl 8)
    }

    /** Ogg Opus (RFC 7845) : OpusHead, OpusTags, puis l'audio ; fin coupée au bon échantillon. */
    private fun writeOggOpus(file: File, stream: OpusStream, sampleCount: Int) {
        var total = 0L
        for (p in stream.packets) total += opusPacketSamples(p)
        val finalGranule = min(total, stream.preSkip.toLong() + sampleCount)
        require(finalGranule > stream.preSkip) { "opus_too_short" }
        FileOutputStream(file).use { fos ->
            val out = fos.buffered()
            val ogg = OggPages(out, (System.nanoTime() and 0x7FFFFFFF).toInt())
            ogg.page(listOf(opusHead(stream.preSkip)), 0L, bos = true)
            ogg.page(listOf(opusTags()), 0L)
            val page = ArrayList<ByteArray>()
            var segments = 0
            var granule = 0L
            for (p in stream.packets) {
                val need = p.size / 255 + 1
                if (page.isNotEmpty() && (segments + need > 255 || page.size >= 50)) {
                    ogg.page(page, min(granule, finalGranule))
                    page.clear()
                    segments = 0
                }
                page.add(p)
                segments += need
                granule += opusPacketSamples(p)
            }
            ogg.page(page, finalGranule, eos = true)
            out.flush()
        }
    }

    private fun opusHead(preSkip: Int): ByteArray {
        val b = ByteArray(19)
        "OpusHead".toByteArray(Charsets.US_ASCII).copyInto(b)
        b[8] = 1 // version
        b[9] = 1 // mono
        putLe(b, 10, preSkip.toLong(), 2)
        putLe(b, 12, OPUS_RATE.toLong(), 4)
        // gain de sortie 0, famille de canaux 0
        return b
    }

    private fun opusTags(): ByteArray {
        val vendor = "Stikio".toByteArray(Charsets.US_ASCII)
        val b = ByteArray(8 + 4 + vendor.size + 4)
        "OpusTags".toByteArray(Charsets.US_ASCII).copyInto(b)
        putLe(b, 8, vendor.size.toLong(), 4)
        vendor.copyInto(b, 12)
        return b
    }

    /** Échantillons (48 kHz) d'un paquet Opus, d'après son octet TOC (RFC 6716 §3.1). */
    private fun opusPacketSamples(p: ByteArray): Int {
        if (p.isEmpty()) return 0
        val toc = p[0].toInt() and 0xFF
        val config = toc shr 3
        val frame = when {
            config < 12 -> intArrayOf(480, 960, 1920, 2880)[config and 3]
            config < 16 -> intArrayOf(480, 960)[config and 1]
            else -> intArrayOf(120, 240, 480, 960)[config and 3]
        }
        val frames = when (toc and 3) {
            0 -> 1
            1, 2 -> 2
            else -> if (p.size > 1) p[1].toInt() and 0x3F else 0
        }
        return frame * frames
    }

    private class OggPages(private val out: OutputStream, private val serial: Int) {
        private var sequence = 0L

        fun page(packets: List<ByteArray>, granule: Long, bos: Boolean = false, eos: Boolean = false) {
            val lacing = ArrayList<Int>()
            var body = 0
            for (p in packets) {
                var n = p.size
                while (n >= 255) {
                    lacing.add(255)
                    n -= 255
                }
                lacing.add(n)
                body += p.size
            }
            require(lacing.size <= 255) { "ogg_page_too_big" }
            val page = ByteArray(27 + lacing.size + body)
            "OggS".toByteArray(Charsets.US_ASCII).copyInto(page)
            page[5] = ((if (bos) 0x02 else 0) or (if (eos) 0x04 else 0)).toByte()
            putLe(page, 6, granule, 8)
            putLe(page, 14, serial.toLong(), 4)
            putLe(page, 18, sequence, 4)
            page[26] = lacing.size.toByte()
            for ((i, v) in lacing.withIndex()) page[27 + i] = v.toByte()
            var o = 27 + lacing.size
            for (p in packets) {
                p.copyInto(page, o)
                o += p.size
            }
            putLe(page, 22, crc(page).toLong(), 4)
            out.write(page)
            sequence++
        }
    }

    private val CRC_TABLE = IntArray(256) { i ->
        var r = i shl 24
        repeat(8) { r = if (r and Int.MIN_VALUE != 0) (r shl 1) xor 0x04C11DB7 else r shl 1 }
        r
    }

    /** CRC-32 d'une page Ogg (polynôme 0x04C11DB7, non réfléchi, départ 0). */
    private fun crc(data: ByteArray): Int {
        var c = 0
        for (b in data) c = (c shl 8) xor CRC_TABLE[((c ushr 24) xor (b.toInt() and 0xFF)) and 0xFF]
        return c
    }

    private fun putLe(b: ByteArray, off: Int, v: Long, n: Int) {
        for (i in 0 until n) b[off + i] = (v ushr (8 * i)).toByte()
    }

    // -------------------------------------------- Contrôles façon WhatsApp

    /** Ce que WhatsApp vérifie à l'import (exemple officiel, StickerPackValidator). */
    fun inspect(name: String, bytes: ByteArray, m4aDurationMs: () -> Long): Verdict {
        if (!isSupportedName(name)) return Verdict("name", -1)
        if (bytes.isEmpty()) return Verdict("empty", -1)
        if (bytes.size > MAX_BYTES) return Verdict("too_big", -1)
        val ms = if (name.endsWith(".opus")) {
            if (!isOggOpus(bytes)) return Verdict("not_ogg_opus", -1)
            oggOpusDurationMs(bytes)
        } else {
            if (!isMp4(bytes)) return Verdict("not_mp4", -1)
            if (mp4HasEditList(bytes)) return Verdict("edit_list", -1)
            if (indexOf(bytes, "mp4a") < 0) return Verdict("not_aac", -1)
            m4aDurationMs()
        }
        if (ms <= 0) return Verdict("no_duration", ms)
        if (ms > MAX_DURATION_MS) return Verdict("too_long", ms)
        return Verdict(null, ms)
    }

    fun inspectFile(file: File): Verdict {
        if (!isSupportedName(file.name)) return Verdict("name", -1)
        if (!file.isFile) return Verdict("missing", -1)
        val len = file.length()
        if (len <= 0L) return Verdict("empty", -1)
        if (len > MAX_BYTES) return Verdict("too_big", -1)
        return inspect(file.name, file.readBytes()) { mediaDurationMs { it.setDataSource(file.path) } }
    }

    private val servable = ConcurrentHashMap<String, Pair<Long, Boolean>>()

    /** Le provider peut-il déclarer ce son ? (résultat gardé tant que le fichier ne change pas) */
    fun isServable(file: File): Boolean {
        if (!isSupportedName(file.name) || !file.isFile) return false
        val stamp = file.length() * 31 + file.lastModified()
        servable[file.path]?.let { if (it.first == stamp) return it.second }
        val ok = inspectFile(file).error == null
        if (!ok) Log.w(TAG, "Son non déclaré à WhatsApp : ${file.name}")
        servable[file.path] = stamp to ok
        return ok
    }

    fun mediaDurationMs(setSource: (MediaMetadataRetriever) -> Unit): Long {
        val r = MediaMetadataRetriever()
        return try {
            setSource(r)
            r.extractMetadata(MediaMetadataRetriever.METADATA_KEY_DURATION)?.toLongOrNull() ?: -1L
        } catch (_: Exception) {
            -1L
        } finally {
            try { r.release() } catch (_: Exception) {}
        }
    }

    private fun startsWith(b: ByteArray, off: Int, ascii: String): Boolean {
        if (off < 0 || b.size < off + ascii.length) return false
        for (i in ascii.indices) if (b[off + i] != ascii[i].code.toByte()) return false
        return true
    }

    private fun indexOf(b: ByteArray, ascii: String): Int {
        for (i in 0..b.size - ascii.length) if (startsWith(b, i, ascii)) return i
        return -1
    }

    private fun isOggOpus(b: ByteArray) = b.size >= 47 && startsWith(b, 0, "OggS") && startsWith(b, 28, "OpusHead")

    private fun isMp4(b: ByteArray) = b.size >= 12 && startsWith(b, 4, "ftyp")

    /** Position de la dernière page moins le pré-saut, à 48 kHz. */
    private fun oggOpusDurationMs(b: ByteArray): Long {
        val preSkip = (b[38].toInt() and 0xFF) or ((b[39].toInt() and 0xFF) shl 8)
        for (i in b.size - 27 downTo 0) {
            if (startsWith(b, i, "OggS")) {
                var g = 0L
                for (k in 7 downTo 0) g = (g shl 8) or (b[i + 6 + k].toLong() and 0xFF)
                if (g <= preSkip) return -1
                return (g - preSkip) * 1000 / OPUS_RATE
            }
        }
        return -1
    }

    private fun readU32(b: ByteArray, o: Int): Long =
        ((b[o].toLong() and 0xFF) shl 24) or ((b[o + 1].toLong() and 0xFF) shl 16) or
            ((b[o + 2].toLong() and 0xFF) shl 8) or (b[o + 3].toLong() and 0xFF)

    /** Charge utile [début, fin[ de la première boîte [type] de b[start, end[. */
    private fun findBox(b: ByteArray, start: Int, end: Int, type: String): IntArray? {
        var o = start
        while (o + 8 <= end) {
            var size = readU32(b, o)
            var header = 8
            if (size == 1L) {
                if (o + 16 > end) return null
                size = (readU32(b, o + 8) shl 32) or readU32(b, o + 12)
                header = 16
            } else if (size == 0L) {
                size = (end - o).toLong()
            }
            if (size < header || o + size > end) return null
            if (startsWith(b, o + 4, type)) return intArrayOf(o + header, (o + size).toInt())
            o += size.toInt()
        }
        return null
    }

    private fun mp4HasEditList(b: ByteArray): Boolean {
        val moov = findBox(b, 0, b.size, "moov") ?: return false
        var o = moov[0]
        while (o < moov[1]) {
            val trak = findBox(b, o, moov[1], "trak") ?: return false
            if (findBox(b, trak[0], trak[1], "edts") != null) return true
            o = trak[1]
        }
        return false
    }
}

/**
 * À qui le provider déclare les sons.
 *
 * WhatsApp 2.26.48.10+ les lit, les versions plus anciennes les ignorent.
 * WhatsApp Business refusait tout pack qui en contient, corrigé en 2.26.49.71
 * (WhatsApp/stickers#1185). Avant cette version, les sons ne lui sont donc
 * déclarés que pendant un ajout lancé depuis Stikio, ou après un ajout réussi
 * avec sons sur la même version. À partir d'elle, toujours : sinon Business
 * relirait le pack sans ses sons après chacune de ses mises à jour. Un refus
 * constaté coupe les sons pour cette version de l'appli, et l'ajout est refait
 * sans eux (voir whatsapp_flow.dart).
 */
object WaSoundPolicy {
    const val WHATSAPP = "com.whatsapp"
    const val BUSINESS = "com.whatsapp.w4b"
    private const val PREFS = "wa_sound_policy"
    private const val PROBE_MS = 3 * 60_000L

    /** Première version de Business qui accepte les sons (même valeur dans whatsapp_service.dart). */
    private val BUSINESS_SOUNDS = intArrayOf(2, 26, 49, 71)

    private fun prefs(ctx: Context) = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun versionCode(ctx: Context, pkg: String): Long = try {
        PackageInfoCompat.getLongVersionCode(ctx.packageManager.getPackageInfo(pkg, 0))
    } catch (_: Exception) {
        -1L
    }

    fun versionName(ctx: Context, pkg: String): String? = try {
        ctx.packageManager.getPackageInfo(pkg, 0).versionName
    } catch (_: Exception) {
        null
    }

    private fun sameVersion(ctx: Context, key: String, pkg: String): Boolean {
        val vc = versionCode(ctx, pkg)
        return vc >= 0 && prefs(ctx).getLong(key, -2L) == vc
    }

    fun isBlocked(ctx: Context, pkg: String) = sameVersion(ctx, "blocked_$pkg", pkg)

    fun isConfirmed(ctx: Context, pkg: String) = sameVersion(ctx, "ok_$pkg", pkg)

    fun allows(ctx: Context, caller: String?): Boolean {
        if (caller != WHATSAPP && caller != BUSINESS) return true
        if (isBlocked(ctx, caller)) return false
        if (caller == WHATSAPP || businessReadsSounds(versionName(ctx, caller))) return true
        val since = System.currentTimeMillis() - prefs(ctx).getLong("probe_$caller", 0L)
        return isConfirmed(ctx, caller) || since in 0..PROBE_MS
    }

    private fun businessReadsSounds(version: String?): Boolean {
        val v = Regex("^(\\d+)\\.(\\d+)\\.(\\d+)(?:\\.(\\d+))?").find(version?.trim().orEmpty()) ?: return false
        for ((i, min) in BUSINESS_SOUNDS.withIndex()) {
            val n = v.groupValues[i + 1].toIntOrNull() ?: 0
            if (n != min) return n > min
        }
        return true
    }

    fun markServed(ctx: Context, caller: String) {
        // Stikio relit lui-même son provider pour ses contrôles : on ne suit que WhatsApp.
        if (caller != WHATSAPP && caller != BUSINESS) return
        prefs(ctx).edit().putLong("served_$caller", System.currentTimeMillis()).apply()
    }

    fun beginAdd(ctx: Context, pkg: String) {
        prefs(ctx).edit().putLong("probe_$pkg", System.currentTimeMillis()).remove("served_$pkg").apply()
    }

    /** Fin d'un ajout : vrai si des sons ont été déclarés à [pkg] pendant celui-ci. */
    fun endAdd(ctx: Context, pkg: String, added: Boolean): Boolean {
        val p = prefs(ctx)
        val served = p.getLong("served_$pkg", 0L) > 0L
        val e = p.edit().remove("probe_$pkg").remove("served_$pkg")
        if (added && served) e.putLong("ok_$pkg", versionCode(ctx, pkg))
        e.apply()
        return served
    }

    fun setBlocked(ctx: Context, pkg: String, blocked: Boolean) {
        val e = prefs(ctx).edit()
        if (blocked) e.putLong("blocked_$pkg", versionCode(ctx, pkg)).remove("ok_$pkg") else e.remove("blocked_$pkg")
        e.apply()
    }
}
