package com.capslockdev.stikio

import android.app.Activity
import android.content.ActivityNotFoundException
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.DocumentsContract
import android.provider.DocumentsContract.Document
import android.util.Log
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONException
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.io.File
import java.io.FileInputStream
import java.io.FileNotFoundException
import java.nio.ByteBuffer
import java.nio.ByteOrder
import java.nio.channels.FileChannel
import java.util.concurrent.Callable
import java.util.concurrent.Executors
import kotlin.math.max
import kotlin.math.roundToInt

/**
 * Stickers que l'utilisateur a déjà dans WhatsApp (reçus, envoyés, créés). La liste des favoris,
 * elle, reste dans la base privée de WhatsApp : aucune appli ne peut la lire.
 *
 * WhatsApp les garde dans un dossier du téléphone. L'utilisateur l'ouvre une fois à Stikio
 * dans le sélecteur d'Android (« Utiliser ce dossier ») ; Stikio garde ensuite le droit de le
 * LIRE, sans aucune permission de stockage, et n'y modifie jamais rien.
 */
class WaStickers(private val activity: Activity) : MethodChannel.MethodCallHandler {
    companion object {
        const val CHANNEL = "com.capslockdev.stikio/wa_stickers"
        const val PICK_REQUEST = 2914
        private const val TAG = "Stikio"
        private const val PREFS = "wa_stickers"
        private const val PENDING = "pending"
        private const val STORAGE = "com.android.externalstorage.documents"

        /** Un sticker pèse 500 Ko au plus ; au-delà de cette taille, ce n'en est pas un. */
        private const val MAX_BYTES = 4 * 1024 * 1024

        private const val KIND_CREATED = 1
        private const val KIND_OFFICIAL = 2
        private val BLANKS = Regex("\\s+")
        private val JSON_START = Regex("\\{\\s*\"")

        /** Paquet → nom de son dossier dans le téléphone. */
        private val ROOTS = mapOf(
            "com.whatsapp" to "WhatsApp",
            "com.whatsapp.w4b" to "WhatsApp Business",
        )
    }

    private val prefs by lazy { activity.getSharedPreferences(PREFS, Context.MODE_PRIVATE) }
    private val resolver get() = activity.contentResolver

    /** Plusieurs vignettes à la fois, sans prendre tout le téléphone. */
    private val workers = Executors.newFixedThreadPool(3)

    /** Lecture des étiquettes, à part : la grille se remplit pendant ce temps. */
    private val tagReaders = Executors.newFixedThreadPool(3)
    private var pendingPick: MethodChannel.Result? = null

    fun dispose() {
        workers.shutdownNow()
        tagReaders.shutdownNow()
    }

    override fun onMethodCall(call: MethodCall, result: MethodChannel.Result) {
        val pkg = call.argument<String>("package")
        if (pkg == null || pkg !in ROOTS) {
            result.error("INVALID_PACKAGE", "Unknown WhatsApp package", null)
            return
        }
        when (call.method) {
            "isLinked" -> result.success(link(pkg) != null)
            "link" -> pickFolder(pkg, result)
            "list" -> work(result) { list(pkg) }
            "kinds" -> {
                val newest = call.argument<Number>("newest")?.toInt() ?: Int.MAX_VALUE
                work(result) { kinds(pkg, newest) }
            }
            "thumb" -> {
                val id = call.argument<String>("id").orEmpty()
                val size = (call.argument<Number>("size") ?: 192).toInt().coerceIn(48, 512)
                work(result) { thumb(pkg, id, size) }
            }
            "read" -> {
                val id = call.argument<String>("id").orEmpty()
                work(result) { read(pkg, id) }
            }
            else -> result.notImplemented()
        }
    }

    private fun work(result: MethodChannel.Result, block: () -> Any?) {
        workers.execute {
            try {
                val value = block()
                activity.runOnUiThread { result.success(value) }
            } catch (e: SecurityException) {
                // Accès retiré dans les réglages, WhatsApp désinstallé…
                activity.runOnUiThread { result.error("DENIED", e.message, null) }
            } catch (e: Throwable) {
                // Throwable : une image énorme peut épuiser la mémoire (OutOfMemoryError).
                activity.runOnUiThread { result.error("READ_ERROR", e.message ?: e.javaClass.simpleName, null) }
            }
        }
    }

    // ------------------------------------------------------------- accès au dossier

    private class Link(val tree: Uri, val folderId: String)

    /** Dossier déjà ouvert à Stikio pour [pkg], ou null si l'accès n'existe plus. */
    private fun link(pkg: String): Link? {
        val tree = prefs.getString("$pkg.tree", null)?.let(Uri::parse) ?: return null
        val folder = prefs.getString("$pkg.folder", null) ?: return null
        if (resolver.persistedUriPermissions.none { it.isReadPermission && it.uri == tree }) return null
        return Link(tree, folder)
    }

    private fun requireLink(pkg: String): Link = link(pkg) ?: throw SecurityException("not_linked")

    /** Chemin du dossier de stickers de [pkg] (sous Android/media depuis Android 11). */
    private fun expectedPath(pkg: String): String {
        val root = ROOTS.getValue(pkg)
        val tail = "$root/Media/$root Stickers"
        val modern = "Android/media/$pkg/$tail"
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) return modern
        @Suppress("DEPRECATION")
        val storage = Environment.getExternalStorageDirectory()
        return if (File(storage, "Android/media/$pkg/$root").exists()) modern else tail
    }

    private fun pickFolder(pkg: String, result: MethodChannel.Result) {
        if (pendingPick != null) {
            result.success("cancelled")
            return
        }
        val intent = Intent(Intent.ACTION_OPEN_DOCUMENT_TREE)
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_GRANT_PERSISTABLE_URI_PERMISSION)
            .putExtra(Intent.EXTRA_LOCAL_ONLY, true)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            // Le sélecteur s'ouvre directement sur le bon dossier.
            intent.putExtra(
                DocumentsContract.EXTRA_INITIAL_URI,
                DocumentsContract.buildDocumentUri(STORAGE, "primary:${expectedPath(pkg)}"),
            )
        }
        try {
            pendingPick = result
            // Gardé sur disque : Android peut fermer Stikio pendant le choix.
            prefs.edit().putString(PENDING, pkg).apply()
            activity.startActivityForResult(intent, PICK_REQUEST)
        } catch (_: ActivityNotFoundException) {
            pendingPick = null
            prefs.edit().remove(PENDING).apply()
            result.success("unavailable")
        }
    }

    /** Renvoie vrai si ce retour d'écran concernait le choix du dossier. */
    fun onActivityResult(requestCode: Int, resultCode: Int, data: Intent?): Boolean {
        if (requestCode != PICK_REQUEST) return false
        val result = pendingPick
        pendingPick = null
        val pkg = prefs.getString(PENDING, null)
        prefs.edit().remove(PENDING).apply()
        val tree = data?.data
        if (resultCode != Activity.RESULT_OK || tree == null || pkg == null) {
            result?.success("cancelled")
            return true
        }
        workers.execute {
            val answer = try {
                save(pkg, tree)
            } catch (e: Exception) {
                Log.w(TAG, "Dossier de stickers illisible", e)
                "empty"
            }
            activity.runOnUiThread { result?.success(answer) }
        }
        return true
    }

    /** Garde l'accès au dossier choisi s'il contient bien des stickers. */
    private fun save(pkg: String, tree: Uri): String {
        val folder = findStickers(tree, pkg) ?: return "empty"
        val before = prefs.getString("$pkg.tree", null)?.let(Uri::parse)
        resolver.takePersistableUriPermission(tree, Intent.FLAG_GRANT_READ_URI_PERMISSION)
        prefs.edit().putString("$pkg.tree", tree.toString()).putString("$pkg.folder", folder).apply()
        // Un ancien accès qui ne sert plus à aucun WhatsApp est rendu.
        val used = ROOTS.keys.mapNotNull { prefs.getString("$it.tree", null) }
        if (before != null && before.toString() !in used) {
            try {
                resolver.releasePersistableUriPermission(before, Intent.FLAG_GRANT_READ_URI_PERMISSION)
            } catch (_: SecurityException) {
                // déjà retiré
            }
        }
        return "ok"
    }

    /**
     * Le dossier choisi, ou celui des stickers plus bas s'il a choisi « Media » ou « WhatsApp ».
     * On ne descend que dans les dossiers du chemin attendu.
     */
    private fun findStickers(tree: Uri, pkg: String): String? {
        val path = "Android/media/$pkg/${ROOTS[pkg]}/Media/${ROOTS[pkg]} Stickers".split('/').toSet()
        var level = listOf(DocumentsContract.getTreeDocumentId(tree))
        repeat(path.size + 1) {
            val next = ArrayList<String>()
            for (id in level) {
                var found = false
                children(tree, id) { c ->
                    if (c.isDir) {
                        if (c.name in path) next.add(c.id)
                    } else if (isSticker(c)) {
                        found = true
                    }
                }
                if (found) return id
            }
            if (next.isEmpty()) return null
            level = next
        }
        return null
    }

    // ------------------------------------------------------------- lecture

    private class Child(val id: String, val name: String, val isDir: Boolean, val date: Long, val size: Long)

    /** WebP seulement : les « .was » (format propre à WhatsApp) ne s'ouvrent pas ailleurs. */
    private fun isSticker(c: Child) =
        !c.isDir && c.name.endsWith(".webp", ignoreCase = true) && c.size in 1..MAX_BYTES.toLong()

    private inline fun children(tree: Uri, folderId: String, each: (Child) -> Unit) {
        val uri = DocumentsContract.buildChildDocumentsUriUsingTree(tree, folderId)
        val columns = arrayOf(
            Document.COLUMN_DOCUMENT_ID,
            Document.COLUMN_DISPLAY_NAME,
            Document.COLUMN_MIME_TYPE,
            Document.COLUMN_LAST_MODIFIED,
            Document.COLUMN_SIZE,
        )
        resolver.query(uri, columns, null, null, null)?.use { c ->
            while (c.moveToNext()) {
                val id = c.getString(0) ?: continue
                val name = c.getString(1) ?: continue
                each(Child(id, name, c.getString(2) == Document.MIME_TYPE_DIR, c.getLong(3), c.getLong(4)))
            }
        }
    }

    /**
     * Tous les stickers du dossier, les fichiers les plus récents d'abord. Renvoyer un sticker
     * déjà présent ne change pas sa date.
     */
    private fun list(pkg: String): List<Map<String, Any?>> =
        stickers(requireLink(pkg)).map {
            mapOf("id" to it.id, "name" to it.name, "date" to it.date, "size" to it.size)
        }

    private fun stickers(link: Link): List<Child> {
        val out = ArrayList<Child>()
        try {
            children(link.tree, link.folderId) { if (isSticker(it)) out.add(it) }
        } catch (e: Exception) {
            // Dossier disparu (WhatsApp désinstallé ou déplacé) : il faut le rouvrir.
            if (e is FileNotFoundException || e is IllegalArgumentException) throw SecurityException(e.message)
            throw e
        }
        out.sortByDescending { it.date }
        return out
    }

    /** Ce que WhatsApp a écrit dans un sticker : [kind] (KIND_…) et nom de son pack d'origine. */
    private class Tags(val kind: Int, val pack: String)

    /**
     * Stickers créés avec WhatsApp, ceux que WhatsApp propose lui-même, et le pack de chacun.
     * Chaque fichier n'est lu qu'une fois : le résultat est gardé dans le cache de Stikio.
     * Seuls les [newest] plus récents sont lus, plus ceux déjà connus.
     */
    private fun kinds(pkg: String, newest: Int): Map<String, Any> {
        val link = requireLink(pkg)
        val cache = File(activity.cacheDir, "wa_tags_$pkg.txt")
        val known = HashMap<String, Tags>()
        try {
            // Une ligne par fichier : genre, taille et nom, pack.
            if (cache.exists()) cache.forEachLine { line ->
                val f = line.split('\t', limit = 3)
                val kind = f[0].toIntOrNull()
                if (kind != null && f.size == 3) known[f[1]] = Tags(kind, f[2])
            }
        } catch (e: Exception) {
            Log.w(TAG, "Cache des stickers illisible", e)
        }
        fun key(c: Child) = "${c.size} ${c.name}"

        val all = stickers(link)
        val fresh = all.take(newest).filter { key(it) !in known }
        if (fresh.isNotEmpty()) {
            val parts = fresh.chunked((fresh.size + 2) / 3).map { part ->
                tagReaders.submit(Callable {
                    // Un fichier illisible (null) sera relu la prochaine fois.
                    part.map { key(it) to tagsOf(link.tree, it.id) }
                })
            }
            for (part in parts) for ((k, tags) in part.get()) if (tags != null) known[k] = tags
            try {
                cache.writeText(
                    all.mapNotNull { c -> known[key(c)]?.let { "${it.kind}\t${key(c)}\t${it.pack}" } }
                        .joinToString("\n"),
                )
            } catch (e: Exception) {
                Log.w(TAG, "Cache des stickers non enregistré", e)
            }
        }
        fun having(flag: Int) = all.filter { (known[key(it)]?.kind ?: 0) and flag != 0 }.map { it.name }
        val packs = HashMap<String, String>()
        for (c in all) known[key(c)]?.pack?.takeIf { it.isNotEmpty() }?.let { packs[c.name] = it }
        return mapOf(
            "created" to having(KIND_CREATED),
            "official" to having(KIND_OFFICIAL),
            "packs" to packs,
        )
    }

    private fun tagsOf(tree: Uri, id: String): Tags? = try {
        resolver.openFileDescriptor(DocumentsContract.buildDocumentUriUsingTree(tree, id), "r")?.use { fd ->
            FileInputStream(fd.fileDescriptor).use { parseTags(exif(it.channel)) }
        }
    } catch (_: Exception) {
        null
    }

    /** [text] : quelques octets d'EXIF, puis du JSON. Sans JSON lisible, aucune étiquette. */
    private fun parseTags(text: String): Tags {
        // Avec le guillemet : la longueur qui précède le JSON peut contenir l'octet « { ».
        val from = JSON_START.find(text)?.range?.first ?: -1
        val to = text.lastIndexOf('}')
        val json = try {
            if (from < 0 || to < from) null else JSONObject(text.substring(from, to + 1))
        } catch (_: JSONException) {
            null
        } ?: return Tags(0, "")
        fun has(name: String) = json.opt("is-$name").let { it == 1 || it == true || it == "1" }
        var kind = 0
        if (has("from-sticker-maker") || has("from-user-created-pack") || has("ai-sticker")) kind = kind or KIND_CREATED
        if (has("first-party-sticker")) kind = kind or KIND_OFFICIAL
        val pack = json.optString("sticker-pack-name").replace(BLANKS, " ").trim().take(80)
        return Tags(kind, pack)
    }

    /** Bloc EXIF d'un WebP, sans lire les images : on saute d'un bloc à l'autre. */
    private fun exif(file: FileChannel): String {
        val end = file.size()
        val head = ByteBuffer.allocate(8).order(ByteOrder.LITTLE_ENDIAN)
        var at = 12L // après « RIFF », la taille et « WEBP »
        while (at + 8 <= end) {
            head.clear()
            if (file.read(head, at) < 8) break
            val name = String(head.array(), 0, 4, Charsets.ISO_8859_1)
            val size = head.getInt(4).toLong() and 0xFFFFFFFFL
            if (name == "EXIF") {
                val data = ByteBuffer.allocate(minOf(size, end - at - 8, 64L * 1024).toInt())
                file.read(data, at + 8)
                return String(data.array(), 0, data.position(), Charsets.UTF_8)
            }
            at += 8 + size + (size and 1)
        }
        return ""
    }

    private fun read(pkg: String, id: String): ByteArray {
        val uri = DocumentsContract.buildDocumentUriUsingTree(requireLink(pkg).tree, id)
        return resolver.openInputStream(uri)?.use { input ->
            val out = ByteArrayOutputStream(128 * 1024)
            val buf = ByteArray(64 * 1024)
            while (true) {
                val n = input.read(buf)
                if (n < 0) break
                out.write(buf, 0, n)
                require(out.size() <= MAX_BYTES) { "too_large" }
            }
            out.toByteArray()
        } ?: throw FileNotFoundException(id)
    }

    /** Petite image fixe pour la grille : les gros fichiers ne passent pas dans l'appli. */
    private fun thumb(pkg: String, id: String, size: Int): Map<String, Any?> {
        val bytes = read(pkg, id)
        val animated = isAnimated(bytes)
        val bounds = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(bytes, 0, bytes.size, bounds)
        val side = max(bounds.outWidth, bounds.outHeight)
        var sample = 1
        while (side / (sample * 2) >= size) sample *= 2
        val bitmap = if (side <= 0) null else BitmapFactory.decodeByteArray(
            bytes, 0, bytes.size, BitmapFactory.Options().apply { inSampleSize = sample },
        )
        if (bitmap == null) {
            // Android 9 et plus lit tous les WebP : le fichier est abîmé, on ne le propose pas.
            // Avant, il ne lit pas les animés ; Flutter, lui, sait les lire.
            require(animated && Build.VERSION.SDK_INT < Build.VERSION_CODES.P) { "unreadable" }
            return mapOf("bytes" to bytes, "animated" to true)
        }
        val ratio = size.toFloat() / max(bitmap.width, bitmap.height)
        val small = if (ratio >= 1f) bitmap else Bitmap.createScaledBitmap(
            bitmap,
            max(1, (bitmap.width * ratio).roundToInt()),
            max(1, (bitmap.height * ratio).roundToInt()),
            true,
        )
        val out = ByteArrayOutputStream(16 * 1024)
        @Suppress("DEPRECATION")
        val format = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.R) {
            Bitmap.CompressFormat.WEBP_LOSSY
        } else {
            Bitmap.CompressFormat.WEBP
        }
        small.compress(format, 80, out)
        if (small !== bitmap) small.recycle()
        bitmap.recycle()
        return mapOf("bytes" to out.toByteArray(), "animated" to animated)
    }

    /** Drapeau « animation » de l'en-tête VP8X. */
    private fun isAnimated(b: ByteArray): Boolean =
        b.size > 20 && String(b, 12, 4, Charsets.ISO_8859_1) == "VP8X" && b[20].toInt() and 0x02 != 0
}
