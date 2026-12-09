package com.example.stikio

import android.Manifest
import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.ClipData
import android.content.ContentResolver
import android.content.ContentValues
import android.content.Intent
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.media.MediaMuxer
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.core.app.ActivityCompat
import androidx.core.content.ContextCompat
import androidx.core.content.FileProvider
import com.google.mlkit.vision.common.InputImage
import com.google.mlkit.vision.segmentation.subject.SubjectSegmentation
import com.google.mlkit.vision.segmentation.subject.SubjectSegmenterOptions
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.io.ByteArrayOutputStream
import java.io.File
import java.nio.ByteBuffer
import java.util.concurrent.Executors
import kotlin.concurrent.thread
import kotlin.math.max

class MainActivity : FlutterActivity() {
    companion object {
        private const val CHANNEL = "com.sonsticker/whatsapp"
        private const val ADD_PACK_REQUEST = 2912
        private const val ACTION_ADD_PACK = "com.whatsapp.intent.action.ENABLE_STICKER_PACK"
        private const val EXTRA_STICKER_PACK_ID = "sticker_pack_id"
        private const val EXTRA_STICKER_PACK_AUTHORITY = "sticker_pack_authority"
        private const val EXTRA_STICKER_PACK_NAME = "sticker_pack_name"
        private const val WHATSAPP = "com.whatsapp"
        private const val WHATSAPP_BUSINESS = "com.whatsapp.w4b"
        private val WHATSAPP_PACKAGES = listOf(WHATSAPP, WHATSAPP_BUSINESS)
    }

    private var pendingAddResult: MethodChannel.Result? = null

    /** File unique : les images d'une vidéo arrivent et s'encodent dans l'ordre. */
    private val soundWorker = Executors.newSingleThreadExecutor()
    private val videoSessions = HashMap<Int, StickerVideoBuilder>()
    private var nextVideoSession = 1

    /** Exécute [block] sur le thread son et renvoie son résultat à Flutter. */
    private fun onSoundThread(result: MethodChannel.Result, code: String, block: () -> Any?) {
        soundWorker.execute {
            try {
                val value = block()
                runOnUiThread { result.success(value) }
            } catch (e: Exception) {
                runOnUiThread { result.error(code, e.message ?: e.javaClass.simpleName, null) }
            }
        }
    }

    override fun onDestroy() {
        soundWorker.shutdownNow()
        super.onDestroy()
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CHANNEL)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "getStickerDir" -> {
                        val dir = StickerContentProvider.stickerDir(this)
                        if (!dir.exists()) dir.mkdirs()
                        result.success(dir.absolutePath)
                    }
                    "getWhatsAppApps" -> {
                        result.success(WHATSAPP_PACKAGES.filter { isPackageInstalled(it) })
                    }
                    "getPackStatus" -> {
                        val id = call.argument<String>("id")
                        if (id.isNullOrBlank()) {
                            result.success(emptyMap<String, Boolean>())
                            return@setMethodCallHandler
                        }
                        thread {
                            val status = WHATSAPP_PACKAGES
                                .filter { isPackageInstalled(it) }
                                .associateWith { isWhitelistedIn(it, id) }
                            runOnUiThread { result.success(status) }
                        }
                    }
                    "addStickerPack" -> {
                        val id = call.argument<String>("id")
                        val name = call.argument<String>("name")
                        val pkg = call.argument<String>("package")
                        if (id.isNullOrBlank() || name.isNullOrBlank()) {
                            result.success(mapOf("added" to false, "error" to "missing_id_or_name"))
                            return@setMethodCallHandler
                        }
                        launchAddPack(id, name, pkg, result)
                    }
                    "notifyPacksChanged" -> {
                        val uri = Uri.parse(
                            "content://${StickerContentProvider.authority(this)}/${StickerContentProvider.METADATA}"
                        )
                        contentResolver.notifyChange(uri, null)
                        result.success(null)
                    }
                    "shareToWhatsApp" -> {
                        val paths = call.argument<List<String>>("paths").orEmpty()
                        val mime = call.argument<String>("mime") ?: "image/webp"
                        val pkg = call.argument<String>("package")
                        result.success(shareFiles(paths, mime, pkg))
                    }
                    "segmentSubject" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        if (bytes == null) {
                            result.error("INVALID_IMAGE", "Missing bytes", null)
                            return@setMethodCallHandler
                        }
                        segmentSubject(bytes, result)
                    }
                    "getVideoInfo" -> {
                        val path = call.argument<String>("path")
                        if (path.isNullOrBlank()) {
                            result.error("INVALID_PATH", "Missing video path", null)
                            return@setMethodCallHandler
                        }
                        thread {
                            val retriever = MediaMetadataRetriever()
                            try {
                                retriever.setDataSource(path)
                                val durationMs = retriever.extractMetadata(
                                    MediaMetadataRetriever.METADATA_KEY_DURATION
                                )?.toLongOrNull() ?: 0L
                                val width = retriever.extractMetadata(
                                    MediaMetadataRetriever.METADATA_KEY_VIDEO_WIDTH
                                )?.toIntOrNull() ?: 0
                                val height = retriever.extractMetadata(
                                    MediaMetadataRetriever.METADATA_KEY_VIDEO_HEIGHT
                                )?.toIntOrNull() ?: 0
                                runOnUiThread {
                                    result.success(
                                        mapOf(
                                            "durationMs" to durationMs,
                                            "width" to width,
                                            "height" to height,
                                        )
                                    )
                                }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("VIDEO_INFO_ERROR", e.message, null) }
                            } finally {
                                try { retriever.release() } catch (_: Exception) {}
                            }
                        }
                    }
                    "extractVideoFrames" -> {
                        val path = call.argument<String>("path")
                        val startMs = (call.argument<Number>("startMs") ?: 0).toLong()
                        val endMs = (call.argument<Number>("endMs") ?: 3000).toLong()
                        val count = (call.argument<Number>("count") ?: 12).toInt().coerceIn(1, 40)
                        val maxSize = (call.argument<Number>("maxSize") ?: 512).toInt().coerceIn(64, 1024)
                        if (path.isNullOrBlank()) {
                            result.error("INVALID_PATH", "Missing video path", null)
                            return@setMethodCallHandler
                        }
                        thread {
                            val retriever = MediaMetadataRetriever()
                            try {
                                retriever.setDataSource(path)
                                val frames = ArrayList<ByteArray>(count)
                                val span = (endMs - startMs).coerceAtLeast(1L)
                                for (i in 0 until count) {
                                    val timeMs = if (count == 1) startMs else startMs + (span * i) / (count - 1)
                                    val bmp = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O_MR1) {
                                        retriever.getScaledFrameAtTime(
                                            timeMs * 1000L,
                                            MediaMetadataRetriever.OPTION_CLOSEST,
                                            maxSize,
                                            maxSize
                                        )
                                    } else {
                                        retriever.getFrameAtTime(
                                            timeMs * 1000L,
                                            MediaMetadataRetriever.OPTION_CLOSEST
                                        )
                                    }
                                    if (bmp != null) {
                                        val scaled = scaleBitmapIfNeeded(bmp, maxSize)
                                        val out = ByteArrayOutputStream()
                                        scaled.compress(Bitmap.CompressFormat.JPEG, 88, out)
                                        frames.add(out.toByteArray())
                                        if (scaled !== bmp) scaled.recycle()
                                        bmp.recycle()
                                    }
                                }
                                runOnUiThread { result.success(frames) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("FRAME_EXTRACT_ERROR", e.message, null) }
                            } finally {
                                try { retriever.release() } catch (_: Exception) {}
                            }
                        }
                    }
                    "extractVideoAudio" -> {
                        val path = call.argument<String>("path")
                        val startMs = (call.argument<Number>("startMs") ?: 0).toLong()
                        val endMs = (call.argument<Number>("endMs") ?: 5000).toLong()
                        if (path.isNullOrBlank()) {
                            result.success(null)
                            return@setMethodCallHandler
                        }
                        thread {
                            val outPath = extractAudioClip(path, startMs, endMs)
                            runOnUiThread { result.success(outPath) }
                        }
                    }

                    // ---------------- Stickers sonores ----------------
                    "analyzeAudio" -> {
                        val path = call.argument<String>("path")
                        val buckets = (call.argument<Number>("buckets") ?: 80).toInt().coerceIn(8, 400)
                        if (path.isNullOrBlank()) {
                            result.error("INVALID_PATH", "Missing audio path", null)
                            return@setMethodCallHandler
                        }
                        onSoundThread(result, "AUDIO_ANALYZE_ERROR") { SoundEngine.analyze(path, buckets) }
                    }
                    "processAudio" -> {
                        val input = call.argument<String>("input")
                        val output = call.argument<String>("output")
                        if (input.isNullOrBlank() || output.isNullOrBlank()) {
                            result.error("INVALID_PATH", "Missing input/output", null)
                            return@setMethodCallHandler
                        }
                        val startMs = (call.argument<Number>("startMs") ?: 0).toLong()
                        val durationMs = (call.argument<Number>("durationMs") ?: 5000).toLong()
                        val effect = call.argument<String>("effect") ?: ""
                        val gain = (call.argument<Number>("gain") ?: 1.0).toFloat()
                        val normalize = call.argument<Boolean>("normalize") ?: false
                        val fadeOutMs = (call.argument<Number>("fadeOutMs") ?: 0).toInt()
                        onSoundThread(result, "AUDIO_PROCESS_ERROR") {
                            val ms = SoundEngine.process(
                                input, output, startMs, durationMs, effect, gain, normalize, fadeOutMs,
                            )
                            mapOf("path" to output, "durationMs" to ms)
                        }
                    }
                    "videoBegin" -> {
                        val w = (call.argument<Number>("width") ?: 512).toInt()
                        val h = (call.argument<Number>("height") ?: 512).toInt()
                        if (w <= 0 || h <= 0 || w % 2 != 0 || h % 2 != 0) {
                            result.error("INVALID_SIZE", "Width/height must be even", null)
                            return@setMethodCallHandler
                        }
                        val id = nextVideoSession++
                        synchronized(videoSessions) { videoSessions[id] = StickerVideoBuilder(w, h) }
                        result.success(id)
                    }
                    "videoAddFrame" -> {
                        val id = (call.argument<Number>("session") ?: -1).toInt()
                        val rgba = call.argument<ByteArray>("rgba")
                        val durationMs = (call.argument<Number>("durationMs") ?: 100).toInt()
                        val builder = synchronized(videoSessions) { videoSessions[id] }
                        if (builder == null || rgba == null) {
                            result.error("INVALID_SESSION", "Unknown video session", null)
                            return@setMethodCallHandler
                        }
                        onSoundThread(result, "VIDEO_FRAME_ERROR") {
                            builder.addFrame(rgba, durationMs)
                            builder.frameCount
                        }
                    }
                    "videoFinish" -> {
                        val id = (call.argument<Number>("session") ?: -1).toInt()
                        val output = call.argument<String>("output")
                        val audioPath = call.argument<String>("audioPath")
                        val minMs = (call.argument<Number>("minDurationMs") ?: 1000).toLong()
                        val maxMs = (call.argument<Number>("maxDurationMs") ?: 10_000).toLong()
                        val builder = synchronized(videoSessions) { videoSessions.remove(id) }
                        if (builder == null || output.isNullOrBlank()) {
                            result.error("INVALID_SESSION", "Unknown video session", null)
                            return@setMethodCallHandler
                        }
                        onSoundThread(result, "VIDEO_BUILD_ERROR") {
                            val audio = audioPath?.takeIf { it.isNotBlank() }?.let { SoundEngine.loadAsAac(it) }
                            val baseUs = audio?.durationUs ?: builder.loopUs
                            val targetUs = baseUs.coerceIn(minMs * 1000L, maxMs * 1000L)
                            val ms = builder.build(output, audio, targetUs)
                            mapOf("path" to output, "durationMs" to ms, "hasAudio" to (audio != null))
                        }
                    }
                    "videoCancel" -> {
                        val id = (call.argument<Number>("session") ?: -1).toInt()
                        synchronized(videoSessions) { videoSessions.remove(id) }
                        result.success(null)
                    }
                    "saveVideoToGallery" -> {
                        val path = call.argument<String>("path")
                        val name = call.argument<String>("name") ?: "Stikio_${System.currentTimeMillis()}.mp4"
                        if (path.isNullOrBlank()) {
                            result.error("INVALID_PATH", "Missing video path", null)
                            return@setMethodCallHandler
                        }
                        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.Q &&
                            ContextCompat.checkSelfPermission(this, Manifest.permission.WRITE_EXTERNAL_STORAGE)
                            != PackageManager.PERMISSION_GRANTED
                        ) {
                            ActivityCompat.requestPermissions(
                                this, arrayOf(Manifest.permission.WRITE_EXTERNAL_STORAGE), 2913,
                            )
                            result.success("permission")
                            return@setMethodCallHandler
                        }
                        onSoundThread(result, "GALLERY_ERROR") { saveVideoToGallery(File(path), name) }
                    }
                    "openApp" -> {
                        val pkg = call.argument<String>("package")
                        val intent = pkg?.let { packageManager.getLaunchIntentForPackage(it) }
                        if (intent == null) {
                            result.success(false)
                        } else {
                            intent.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                            result.success(
                                try {
                                    startActivity(intent)
                                    true
                                } catch (_: ActivityNotFoundException) {
                                    false
                                }
                            )
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    /**
     * Copie la vidéo dans Films/Stikio : elle apparaît alors en tête du
     * sélecteur « Créer un sticker » de WhatsApp. Renvoie "saved".
     */
    private fun saveVideoToGallery(src: File, name: String): String {
        require(src.exists()) { "missing_file" }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
            val values = ContentValues().apply {
                put(MediaStore.Video.Media.DISPLAY_NAME, name)
                put(MediaStore.Video.Media.MIME_TYPE, "video/mp4")
                put(MediaStore.Video.Media.RELATIVE_PATH, "${Environment.DIRECTORY_MOVIES}/Stikio")
                put(MediaStore.Video.Media.IS_PENDING, 1)
            }
            val collection = MediaStore.Video.Media.getContentUri(MediaStore.VOLUME_EXTERNAL_PRIMARY)
            val uri = contentResolver.insert(collection, values) ?: error("insert_failed")
            try {
                contentResolver.openOutputStream(uri)?.use { out ->
                    src.inputStream().use { it.copyTo(out) }
                } ?: error("open_failed")
                values.clear()
                values.put(MediaStore.Video.Media.IS_PENDING, 0)
                contentResolver.update(uri, values, null, null)
            } catch (e: Exception) {
                contentResolver.delete(uri, null, null)
                throw e
            }
        } else {
            @Suppress("DEPRECATION")
            val dir = File(Environment.getExternalStoragePublicDirectory(Environment.DIRECTORY_MOVIES), "Stikio")
            if (!dir.exists()) dir.mkdirs()
            val dst = File(dir, name)
            src.copyTo(dst, overwrite = true)
            MediaScannerConnection.scanFile(this, arrayOf(dst.absolutePath), arrayOf("video/mp4"), null)
        }
        return "saved"
    }

    private fun scaleBitmapIfNeeded(bmp: Bitmap, maxSize: Int): Bitmap {
        val largest = max(bmp.width, bmp.height)
        if (largest <= maxSize) return bmp
        val ratio = maxSize.toFloat() / largest.toFloat()
        val w = (bmp.width * ratio).toInt().coerceAtLeast(1)
        val h = (bmp.height * ratio).toInt().coerceAtLeast(1)
        return Bitmap.createScaledBitmap(bmp, w, h, true)
    }

    /**
     * Même logique que AddStickerPackActivity de l'exemple officiel WhatsApp :
     * appli ciblée si [pkg] est fourni, sinon WhatsApp et/ou Business selon
     * celles qui n'ont pas encore le pack (sélecteur si les deux).
     */
    private fun launchAddPack(id: String, name: String, pkg: String?, result: MethodChannel.Result) {
        if (pendingAddResult != null) {
            result.success(mapOf("added" to false, "error" to "already_in_progress"))
            return
        }
        val installed = WHATSAPP_PACKAGES.filter { isPackageInstalled(it) }
        if (installed.isEmpty()) {
            result.success(mapOf("added" to false, "error" to "whatsapp_not_installed"))
            return
        }
        val intent = Intent().apply {
            action = ACTION_ADD_PACK
            putExtra(EXTRA_STICKER_PACK_ID, id)
            putExtra(EXTRA_STICKER_PACK_AUTHORITY, StickerContentProvider.authority(this@MainActivity))
            putExtra(EXTRA_STICKER_PACK_NAME, name)
        }
        val launch: Intent = when {
            pkg != null -> intent.setPackage(pkg)
            else -> {
                val missing = installed.filter { !isWhitelistedIn(it, id) }
                when (missing.size) {
                    0 -> {
                        result.success(mapOf("added" to false, "error" to "already_added"))
                        return
                    }
                    1 -> intent.setPackage(missing.first())
                    else -> Intent.createChooser(intent, "Ajouter à WhatsApp")
                }
            }
        }
        try {
            pendingAddResult = result
            startActivityForResult(launch, ADD_PACK_REQUEST)
        } catch (_: ActivityNotFoundException) {
            pendingAddResult = null
            result.success(mapOf("added" to false, "error" to "whatsapp_not_installed"))
        }
    }

    /** Ouvre WhatsApp (choix de la discussion) avec un ou plusieurs fichiers. */
    private fun shareFiles(paths: List<String>, mime: String, pkg: String?): Boolean {
        if (paths.isEmpty()) return false
        val authority = "$packageName.fileprovider"
        val uris = try {
            ArrayList(paths.map { FileProvider.getUriForFile(this, authority, File(it)) })
        } catch (_: IllegalArgumentException) {
            return false
        }
        val intent = if (uris.size == 1) {
            Intent(Intent.ACTION_SEND).putExtra(Intent.EXTRA_STREAM, uris[0])
        } else {
            Intent(Intent.ACTION_SEND_MULTIPLE).putParcelableArrayListExtra(Intent.EXTRA_STREAM, uris)
        }
        intent.type = mime
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
        intent.clipData = ClipData.newRawUri("", uris[0]).apply {
            for (u in uris.drop(1)) addItem(ClipData.Item(u))
        }
        val target = pkg ?: WHATSAPP_PACKAGES.firstOrNull { isPackageInstalled(it) } ?: return false
        intent.setPackage(target)
        return try {
            startActivity(intent)
            true
        } catch (_: ActivityNotFoundException) {
            false
        }
    }

    /**
     * Détourage du sujet principal (personne, animal, objet) avec ML Kit,
     * entièrement sur l'appareil. Renvoie un PNG transparent.
     */
    private fun segmentSubject(bytes: ByteArray, result: MethodChannel.Result) {
        val bmp = BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
        if (bmp == null) {
            result.error("INVALID_IMAGE", "Image illisible", null)
            return
        }
        val segmenter = SubjectSegmentation.getClient(
            SubjectSegmenterOptions.Builder().enableForegroundBitmap().build()
        )
        segmenter.process(InputImage.fromBitmap(bmp, 0))
            .addOnSuccessListener { r ->
                val fg = r.foregroundBitmap
                if (fg == null) {
                    segmenter.close()
                    result.error("SEGMENT_EMPTY", "Aucun sujet détecté", null)
                    return@addOnSuccessListener
                }
                thread {
                    val out = ByteArrayOutputStream()
                    fg.compress(Bitmap.CompressFormat.PNG, 100, out)
                    runOnUiThread {
                        segmenter.close()
                        result.success(out.toByteArray())
                    }
                }
            }
            .addOnFailureListener { e ->
                segmenter.close()
                result.error("SEGMENT_UNAVAILABLE", e.message, null)
            }
    }

    @Deprecated("Deprecated in Java")
    override fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?) {
        super.onActivityResult(requestCode, resultCode, data)
        if (requestCode != ADD_PACK_REQUEST) return
        val pending = pendingAddResult ?: return
        pendingAddResult = null
        if (resultCode == Activity.RESULT_OK) {
            pending.success(mapOf("added" to true))
        } else {
            val error = data?.getStringExtra("validation_error")
                ?: data?.getStringExtra("error")
                ?: "cancelled_or_failed"
            pending.success(mapOf("added" to false, "error" to error))
        }
    }

    private fun isPackageInstalled(packageName: String): Boolean {
        return try {
            packageManager.getPackageInfo(packageName, 0)
            true
        } catch (_: PackageManager.NameNotFoundException) {
            false
        }
    }

    /**
     * Le pack est-il déjà ajouté dans [whatsappPackage] ?
     * WhatsApp attend authority / identifier en paramètres de requête
     * (cf. WhitelistCheck.java de l'exemple officiel), pas en selectionArgs.
     */
    private fun isWhitelistedIn(whatsappPackage: String, identifier: String): Boolean {
        val providerAuthority = "$whatsappPackage.provider.sticker_whitelist_check"
        return try {
            packageManager.resolveContentProvider(providerAuthority, PackageManager.GET_META_DATA)
                ?: return false
            val uri = Uri.Builder()
                .scheme(ContentResolver.SCHEME_CONTENT)
                .authority(providerAuthority)
                .appendPath("is_whitelisted")
                .appendQueryParameter("authority", StickerContentProvider.authority(this))
                .appendQueryParameter("identifier", identifier)
                .build()
            contentResolver.query(uri, null, null, null, null)?.use { cursor ->
                cursor.moveToFirst() &&
                    cursor.getInt(cursor.getColumnIndexOrThrow("result")) == 1
            } ?: false
        } catch (_: Exception) {
            false
        }
    }

    private fun extractAudioClip(path: String, startMs: Long, endMs: Long): String? {
        val extractor = MediaExtractor()
        var muxer: MediaMuxer? = null
        return try {
            extractor.setDataSource(path)
            var audioTrack = -1
            var format: MediaFormat? = null
            for (i in 0 until extractor.trackCount) {
                val f = extractor.getTrackFormat(i)
                val mime = f.getString(MediaFormat.KEY_MIME) ?: ""
                if (mime.startsWith("audio/")) {
                    audioTrack = i
                    format = f
                    break
                }
            }
            if (audioTrack == -1 || format == null) return null

            val outFile = File(cacheDir, "vid_audio_${System.currentTimeMillis()}.m4a")
            extractor.selectTrack(audioTrack)
            extractor.seekTo(startMs * 1000L, MediaExtractor.SEEK_TO_CLOSEST_SYNC)

            muxer = MediaMuxer(outFile.absolutePath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4)
            val dstTrack = muxer.addTrack(format)
            muxer.start()

            val buffer = ByteBuffer.allocate(256 * 1024)
            val info = android.media.MediaCodec.BufferInfo()
            val endUs = endMs * 1000L
            val startUs = startMs * 1000L

            while (true) {
                val sampleSize = extractor.readSampleData(buffer, 0)
                if (sampleSize < 0) break
                val pts = extractor.sampleTime
                if (pts > endUs) break
                if (pts >= startUs) {
                    info.offset = 0
                    info.size = sampleSize
                    info.presentationTimeUs = (pts - startUs).coerceAtLeast(0L)
                    info.flags = extractor.sampleFlags
                    muxer.writeSampleData(dstTrack, buffer, info)
                }
                extractor.advance()
            }
            outFile.absolutePath
        } catch (_: Exception) {
            null
        } finally {
            try { muxer?.stop() } catch (_: Exception) {}
            try { muxer?.release() } catch (_: Exception) {}
            try { extractor.release() } catch (_: Exception) {}
        }
    }
}
