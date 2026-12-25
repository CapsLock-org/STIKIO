package com.capslockdev.stikio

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
import android.graphics.Canvas
import android.graphics.drawable.ColorDrawable
import android.media.MediaExtractor
import android.media.MediaFormat
import android.media.MediaMetadataRetriever
import android.media.MediaMuxer
import android.media.MediaScannerConnection
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Environment
import android.provider.MediaStore
import android.util.Log
import android.webkit.MimeTypeMap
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
import java.util.UUID
import java.util.concurrent.Executors
import kotlin.concurrent.thread

class MainActivity : FlutterActivity() {
    companion object {
        /** Image ou vidéo transmise par [ShareActivity] (URI dans ClipData). */
        const val ACTION_OPEN_SHARED = "com.capslockdev.stikio.OPEN_SHARED"
        const val EXTRA_SHARED_MIME = "com.capslockdev.stikio.SHARED_MIME"

        /** Texte partagé (souvent un lien TikTok) transmis par [ShareActivity]. */
        const val EXTRA_SHARED_TEXT = "com.capslockdev.stikio.SHARED_TEXT"
        private val URL_PATTERN = Regex("""https?://[^\s"'<>]+""")
        private const val SHARE_CHANNEL = "com.capslockdev.stikio/share"

        /** Au-delà, une vidéo partagée n'est pas copiée (place sur le téléphone). */
        private const val MAX_SHARED_BYTES = 512L * 1024 * 1024

        /** Place à laisser libre après la copie d'un fichier partagé. */
        private const val MIN_FREE_BYTES = 200L * 1024 * 1024

        private const val CHANNEL = "com.sonsticker/whatsapp"
        private const val TAG = "Stikio"
        private const val ADD_PACK_REQUEST = 2912
        private const val ACTION_ADD_PACK = "com.whatsapp.intent.action.ENABLE_STICKER_PACK"
        private const val EXTRA_STICKER_PACK_ID = "sticker_pack_id"
        private const val EXTRA_STICKER_PACK_AUTHORITY = "sticker_pack_authority"
        private const val EXTRA_STICKER_PACK_NAME = "sticker_pack_name"
        private const val WHATSAPP = "com.whatsapp"
        private const val WHATSAPP_BUSINESS = "com.whatsapp.w4b"
        private val WHATSAPP_PACKAGES = listOf(WHATSAPP, WHATSAPP_BUSINESS)

        /** Fond de l'appli (StikioColors.papier). */
        private const val APP_BACKGROUND = 0xFFFBF8FF.toInt()

        /** Délai avant de quitter le fond violet : le splash Flutter couvre encore l'écran. */
        private const val SPLASH_BACKGROUND_MS = 2000L
    }

    private var pendingAddResult: MethodChannel.Result? = null

    /** Canal du partage ; Flutter y reprend le fichier avec « takeSharedMedia ». */
    private var shareChannel: MethodChannel? = null

    /** Dernier partage copié, pas encore repris par Flutter. */
    private var pendingShare: Map<String, Any?>? = null

    /** Copies de partage en cours (un retour dans l'appli ne doit pas les doubler). */
    private var sharesInFlight = 0

    /** Appli WhatsApp visée par l'ajout en cours (suivi des sons déclarés). */
    private var pendingAddPackage: String? = null

    /** File unique : les images d'une vidéo arrivent et s'encodent dans l'ordre. */
    private val soundWorker = Executors.newSingleThreadExecutor()
    private val videoSessions = HashMap<Int, StickerVideoBuilder>()
    private var nextVideoSession = 1

    /** Stickers déjà présents dans WhatsApp (dossier ouvert par l'utilisateur). */
    private val waStickers by lazy { WaStickers(this) }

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
        waStickers.dispose()
        super.onDestroy()
    }

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        // Pas au retour depuis les récents ni après une recréation : déjà traité.
        val fromHistory = intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0
        if (savedInstanceState == null && !fromHistory) receiveShared(intent)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        receiveShared(intent)
    }

    /** Copie en cache l'image ou la vidéo partagée, puis prévient Flutter. */
    private fun receiveShared(intent: Intent?) {
        if (intent?.action != ACTION_OPEN_SHARED) return
        val text = intent.getStringExtra(EXTRA_SHARED_TEXT)
        if (text != null) {
            // Un lien ne se télécharge pas : Flutter explique comment enregistrer la vidéo.
            val url = URL_PATTERN.find(text)?.value?.trimEnd('.', ',', ')', ';', '!', '?')
            deliverShare(if (url == null) mapOf("error" to "type") else mapOf("kind" to "link", "url" to url))
            return
        }
        val uri = intent.clipData?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.uri ?: return
        val mime = intent.getStringExtra(EXTRA_SHARED_MIME)
        sharesInFlight++
        thread {
            val shared = try {
                copyShared(uri, mime)
            } catch (e: Exception) {
                Log.w(TAG, "Partage illisible", e)
                mapOf("error" to "read")
            }
            runOnUiThread {
                sharesInFlight--
                deliverShare(shared)
            }
        }
    }

    /** Garde [shared] pour Flutter (« takeSharedMedia ») et le prévient. */
    private fun deliverShare(shared: Map<String, Any?>) {
        // Un partage précédent jamais repris : sa copie ne sert plus.
        (pendingShare?.get("path") as? String)?.let { deleteSharedCopy(it) }
        pendingShare = shared
        shareChannel?.invokeMethod("onSharedMedia", null)
    }

    private fun copyShared(uri: Uri, intentMime: String?): Map<String, Any?> {
        // Seulement le contenu d'une autre appli : jamais un fichier (file://) ni nos propres fichiers.
        val authority = uri.authority ?: ""
        if (uri.scheme != ContentResolver.SCHEME_CONTENT || authority.startsWith(packageName)) {
            return mapOf("error" to "type")
        }
        val mime = (intentMime?.takeUnless { it.endsWith("/*") } ?: contentResolver.getType(uri) ?: intentMime)
            ?.lowercase()
        val kind = when {
            mime == null -> return mapOf("error" to "type")
            mime.startsWith("video/") -> "video"
            mime.startsWith("image/") -> "image"
            else -> return mapOf("error" to "type")
        }
        val ext = MimeTypeMap.getSingleton().getExtensionFromMimeType(mime)
            ?.takeIf { it.matches(Regex("[a-z0-9]{1,5}")) }
            ?: if (kind == "video") "mp4" else "jpg"
        // Dossier nommé par un UUID : le ménage du démarrage (sweepPickerCache) le reconnaît.
        val dir = File(cacheDir, UUID.randomUUID().toString())
        if (!dir.mkdirs()) return mapOf("error" to "read")
        val out = File(dir, "partage.$ext")
        try {
            val input = contentResolver.openInputStream(uri) ?: return mapOf("error" to "read").also { dir.delete() }
            input.use { src ->
                out.outputStream().use { dst ->
                    val buf = ByteArray(256 * 1024)
                    var total = 0L
                    while (true) {
                        val n = src.read(buf)
                        if (n < 0) break
                        total += n
                        if (total > MAX_SHARED_BYTES) {
                            throw SharedCopyException("size")
                        }
                        if (cacheDir.usableSpace < MIN_FREE_BYTES) {
                            throw SharedCopyException("space")
                        }
                        dst.write(buf, 0, n)
                    }
                }
            }
        } catch (e: SharedCopyException) {
            deleteSharedCopy(out.absolutePath)
            return mapOf("error" to e.message)
        } catch (e: Exception) {
            deleteSharedCopy(out.absolutePath)
            throw e
        }
        if (out.length() == 0L) {
            deleteSharedCopy(out.absolutePath)
            return mapOf("error" to "read")
        }
        return mapOf("path" to out.absolutePath, "kind" to kind)
    }

    private class SharedCopyException(code: String) : Exception(code)

    /** Supprime une copie de partage et son dossier (seulement dans le cache). */
    private fun deleteSharedCopy(path: String) {
        val file = File(path)
        val dir = file.parentFile ?: return
        if (dir.parentFile?.canonicalPath != cacheDir.canonicalPath) return
        file.delete()
        dir.delete()
    }

    /**
     * Le fond de fenêtre (NormalTheme) reprend l'écran natif violet pour qu'aucun flash blanc
     * ne passe avant la première image Flutter. Le splash animé couvre ensuite l'écran plus de
     * 2 s : on remet alors le fond clair de l'appli, visible au retour dans l'appli ou au clavier.
     */
    override fun onFlutterUiDisplayed() {
        super.onFlutterUiDisplayed()
        window.decorView.postDelayed({
            if (!isFinishing && !isDestroyed) {
                window.setBackgroundDrawable(ColorDrawable(APP_BACKGROUND))
            }
        }, SPLASH_BACKGROUND_MS)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        shareChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, SHARE_CHANNEL).apply {
            setMethodCallHandler { call, result ->
                when (call.method) {
                    "takeSharedMedia" -> {
                        val shared = pendingShare
                        pendingShare = null
                        result.success(shared)
                    }
                    // Un partage arrive ou attend : l'accueil ne doit pas ouvrir autre chose.
                    "hasIncomingShare" -> result.success(sharesInFlight > 0 || pendingShare != null)
                    // « Retour à TikTok » : Stikio passe derrière, l'appli d'avant revient.
                    "moveToBack" -> result.success(moveTaskToBack(true))
                    else -> result.notImplemented()
                }
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, WaStickers.CHANNEL)
            .setMethodCallHandler(waStickers)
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
                    "getAppIcon" -> {
                        // Logo d'un WhatsApp pour les choix « WhatsApp / Business ».
                        val pkg = call.argument<String>("package")
                        val size = (call.argument<Int>("size") ?: 144).coerceIn(48, 512)
                        if (pkg == null || pkg !in WHATSAPP_PACKAGES) {
                            result.success(null)
                        } else {
                            thread {
                                val png = appIconPng(pkg, size)
                                runOnUiThread { result.success(png) }
                            }
                        }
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
                                val rotation = retriever.extractMetadata(
                                    MediaMetadataRetriever.METADATA_KEY_VIDEO_ROTATION
                                )?.toIntOrNull() ?: 0
                                runOnUiThread {
                                    result.success(
                                        mapOf(
                                            "durationMs" to durationMs,
                                            "width" to width,
                                            "height" to height,
                                            "rotation" to rotation,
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
                        if (path.isNullOrBlank()) {
                            result.error("INVALID_PATH", "Missing video path", null)
                            return@setMethodCallHandler
                        }
                        val times = call.argument<List<Number>>("times")
                            ?.map { it.toLong().coerceAtLeast(0L) }
                            ?.take(120)
                            ?.toLongArray()
                        if (times == null || times.isEmpty()) {
                            result.error("INVALID_TIMES", "Missing frame times", null)
                            return@setMethodCallHandler
                        }
                        val maxSize = (call.argument<Number>("maxSize") ?: 512).toInt().coerceIn(64, 1024)
                        val quality = (call.argument<Number>("quality") ?: 90).toInt().coerceIn(50, 100)
                        val keyframes = call.argument<Boolean>("keyframes") ?: false
                        thread {
                            val t0 = System.nanoTime()
                            try {
                                val frames = if (keyframes) {
                                    VideoFrames.keyframes(path, times, maxSize, quality)
                                } else {
                                    try {
                                        VideoFrames.sequence(path, times, maxSize, quality)
                                    } catch (e: Exception) {
                                        Log.w(TAG, "Décodage en un passage impossible ($e) : méthode lente.")
                                        VideoFrames.closest(path, times, maxSize, quality)
                                    }
                                }
                                Log.i(
                                    TAG,
                                    "extractVideoFrames ${times.size} images " +
                                        "(${if (keyframes) "clés" else "exactes"}) en " +
                                        "${(System.nanoTime() - t0) / 1_000_000} ms",
                                )
                                runOnUiThread { result.success(frames) }
                            } catch (e: Exception) {
                                runOnUiThread { result.error("FRAME_EXTRACT_ERROR", e.message, null) }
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
                        val buckets = (call.argument<Number>("buckets") ?: 80).toInt().coerceIn(1, 4000)
                        val startMs = (call.argument<Number>("startMs") ?: 0).toLong()
                        val partMs = (call.argument<Number>("durationMs") ?: 0).toLong()
                        val probe = call.argument<Boolean>("probe") ?: false
                        if (path.isNullOrBlank()) {
                            result.error("INVALID_PATH", "Missing audio path", null)
                            return@setMethodCallHandler
                        }
                        onSoundThread(result, "AUDIO_ANALYZE_ERROR") {
                            if (probe) SoundEngine.probe(path)
                            else SoundEngine.analyze(path, buckets, startMs, partMs)
                        }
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
                    "prepareStickerSound" -> {
                        val input = call.argument<String>("input")
                        val outputBase = call.argument<String>("outputBase")
                        if (input.isNullOrBlank() || outputBase.isNullOrBlank()) {
                            result.error("INVALID_PATH", "Missing input/outputBase", null)
                            return@setMethodCallHandler
                        }
                        onSoundThread(result, "SOUND_PREPARE_ERROR") { WaSound.prepare(input, outputBase) }
                    }
                    "checkPackSounds" -> {
                        val id = call.argument<String>("id")
                        if (id.isNullOrBlank()) {
                            result.success(emptyList<Any>())
                            return@setMethodCallHandler
                        }
                        thread {
                            val list = try {
                                checkPackSounds(id)
                            } catch (e: Exception) {
                                Log.w(TAG, "Contrôle des sons impossible : $e")
                                emptyList()
                            }
                            runOnUiThread { result.success(list) }
                        }
                    }
                    "whatsAppSoundInfo" -> {
                        result.success(
                            WHATSAPP_PACKAGES.filter { isPackageInstalled(it) }.associateWith { p ->
                                mapOf(
                                    "version" to WaSoundPolicy.versionName(this, p),
                                    "blocked" to WaSoundPolicy.isBlocked(this, p),
                                    "confirmed" to WaSoundPolicy.isConfirmed(this, p),
                                )
                            },
                        )
                    }
                    "setStickerSoundsBlocked" -> {
                        val pkg = call.argument<String>("package")
                        val blocked = call.argument<Boolean>("blocked") ?: false
                        if (pkg != null && pkg in WHATSAPP_PACKAGES) WaSoundPolicy.setBlocked(this, pkg, blocked)
                        result.success(null)
                    }
                    "openStore" -> {
                        val pkg = call.argument<String>("package") ?: WHATSAPP
                        result.success(openStore(pkg))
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
        var target = pkg
        val launch: Intent = when {
            pkg != null -> intent.setPackage(pkg)
            else -> {
                val missing = installed.filter { isWhitelistedIn(it, id) != true }
                when (missing.size) {
                    0 -> {
                        result.success(mapOf("added" to false, "error" to "already_added"))
                        return
                    }
                    1 -> {
                        target = missing.first()
                        intent.setPackage(missing.first())
                    }
                    else -> Intent.createChooser(intent, "Ajouter à WhatsApp")
                }
            }
        }
        try {
            pendingAddResult = result
            pendingAddPackage = target
            target?.let { WaSoundPolicy.beginAdd(this, it) }
            startActivityForResult(launch, ADD_PACK_REQUEST)
        } catch (_: ActivityNotFoundException) {
            pendingAddResult = null
            pendingAddPackage = null
            target?.let { WaSoundPolicy.endAdd(this, it, added = false) }
            result.success(mapOf("added" to false, "error" to "whatsapp_not_installed"))
        }
    }

    /**
     * Relit les sons d'un pack comme WhatsApp : colonne sticker_sound_file_name,
     * fichier ouvert par le provider, puis mêmes contrôles qu'à l'import.
     */
    private fun checkPackSounds(identifier: String): List<Map<String, Any?>> {
        val authority = StickerContentProvider.authority(this)
        fun uri(vararg segments: String): Uri {
            val b = Uri.Builder().scheme(ContentResolver.SCHEME_CONTENT).authority(authority)
            for (s in segments) b.appendPath(s)
            return b.build()
        }
        val out = ArrayList<Map<String, Any?>>()
        contentResolver.query(uri("stickers", identifier), null, null, null, null)?.use { c ->
            val iFile = c.getColumnIndex(StickerContentProvider.STICKER_FILE_NAME_IN_QUERY)
            val iSound = c.getColumnIndex(StickerContentProvider.STICKER_SOUND_FILE_NAME_IN_QUERY)
            while (c.moveToNext()) {
                val file = if (iFile >= 0) c.getString(iFile) else null
                val sound = if (iSound >= 0) c.getString(iSound) else null
                if (sound.isNullOrEmpty()) {
                    out.add(mapOf("file" to file, "sound" to null))
                    continue
                }
                val asset = uri("stickers_asset", identifier, sound)
                var bytes = 0
                val verdict = try {
                    val data = contentResolver.openAssetFileDescriptor(asset, "r")
                        ?.use { it.createInputStream().use { s -> s.readBytes() } }
                        ?: ByteArray(0)
                    bytes = data.size
                    WaSound.inspect(sound, data) { WaSound.mediaDurationMs { r -> r.setDataSource(this, asset) } }
                } catch (e: Exception) {
                    WaSound.Verdict("open_failed", -1)
                }
                out.add(
                    mapOf(
                        "file" to file,
                        "sound" to sound,
                        "mime" to contentResolver.getType(asset),
                        "bytes" to bytes,
                        "durationMs" to verdict.durationMs,
                        "error" to verdict.error,
                    ),
                )
            }
        }
        return out
    }

    private fun openStore(pkg: String): Boolean {
        val uris = listOf("market://details?id=$pkg", "https://play.google.com/store/apps/details?id=$pkg")
        for (u in uris) {
            try {
                startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(u)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                return true
            } catch (_: ActivityNotFoundException) {
                // essai suivant
            }
        }
        return false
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
        if (waStickers.onActivityResult(requestCode, resultCode, data)) return
        if (requestCode != ADD_PACK_REQUEST) return
        val pending = pendingAddResult ?: return
        pendingAddResult = null
        val added = resultCode == Activity.RESULT_OK
        // Des sons ont-ils été déclarés à WhatsApp pendant cet ajout ?
        val soundsServed = pendingAddPackage?.let { WaSoundPolicy.endAdd(this, it, added) } ?: false
        pendingAddPackage = null
        if (added) {
            pending.success(mapOf("added" to true, "soundsServed" to soundsServed))
        } else {
            val error = data?.getStringExtra("validation_error")
                ?: data?.getStringExtra("error")
                ?: "cancelled_or_failed"
            pending.success(mapOf("added" to false, "error" to error, "soundsServed" to soundsServed))
        }
    }

    /** Logo d'une appli tel que le lanceur l'affiche (forme d'icône du téléphone), en PNG. */
    private fun appIconPng(packageName: String, sizePx: Int): ByteArray? = try {
        val icon = packageManager.getApplicationIcon(packageName)
        val bitmap = Bitmap.createBitmap(sizePx, sizePx, Bitmap.Config.ARGB_8888)
        icon.setBounds(0, 0, sizePx, sizePx)
        icon.draw(Canvas(bitmap))
        ByteArrayOutputStream().use { out ->
            bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
            bitmap.recycle()
            out.toByteArray()
        }
    } catch (_: Exception) {
        null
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
     * null : WhatsApp n'a pas répondu (en cours de mise à jour par exemple).
     */
    private fun isWhitelistedIn(whatsappPackage: String, identifier: String): Boolean? {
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
            }
        } catch (_: Exception) {
            null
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
