package com.capslockdev.stikio

import android.content.ContentProvider
import android.content.ContentValues
import android.content.Context
import android.content.UriMatcher
import android.content.res.AssetFileDescriptor
import android.database.Cursor
import android.database.MatrixCursor
import android.net.Uri
import android.os.Binder
import android.os.ParcelFileDescriptor
import android.text.TextUtils
import android.util.Log
import org.json.JSONObject
import java.io.File

/**
 * Expose à WhatsApp tous les packs créés dans Flutter.
 *
 * Disque (écrit par PackStore côté Dart) :
 *   filesDir/sticker_data/contents.json             → { "packs": [ … ] }
 *   filesDir/sticker_data/contents.bak.json         → copie, lue si l'autre est illisible
 *   filesDir/sticker_data/<identifier>/tray.png     → icône
 *   filesDir/sticker_data/<identifier>/s_*.webp     → stickers
 *   filesDir/sticker_data/<identifier>/snd_*.opus   → sons au format WhatsApp
 *
 * Contrats URI WhatsApp : ne pas renommer metadata / stickers / stickers_asset.
 * Les sons passent par la même route stickers_asset que les images.
 */
class StickerContentProvider : ContentProvider() {

    companion object {
        const val STICKER_PACK_IDENTIFIER_IN_QUERY = "sticker_pack_identifier"
        const val STICKER_PACK_NAME_IN_QUERY = "sticker_pack_name"
        const val STICKER_PACK_PUBLISHER_IN_QUERY = "sticker_pack_publisher"
        const val STICKER_PACK_ICON_IN_QUERY = "sticker_pack_icon"
        const val ANDROID_APP_DOWNLOAD_LINK_IN_QUERY = "android_play_store_link"
        const val IOS_APP_DOWNLOAD_LINK_IN_QUERY = "ios_app_download_link"
        const val PUBLISHER_EMAIL = "sticker_pack_publisher_email"
        const val PUBLISHER_WEBSITE = "sticker_pack_publisher_website"
        const val PRIVACY_POLICY_WEBSITE = "sticker_pack_privacy_policy_website"
        const val LICENSE_AGREEMENT_WEBSITE = "sticker_pack_license_agreement_website"
        const val IMAGE_DATA_VERSION = "image_data_version"
        const val AVOID_CACHE = "whatsapp_will_not_cache_stickers"
        const val ANIMATED_STICKER_PACK = "animated_sticker_pack"

        const val STICKER_FILE_NAME_IN_QUERY = "sticker_file_name"
        const val STICKER_FILE_EMOJI_IN_QUERY = "sticker_emoji"
        const val STICKER_FILE_ACCESSIBILITY_TEXT_IN_QUERY = "sticker_accessibility_text"

        /** Son du sticker (.opus / .m4a), vide sinon. WhatsApp < 2.26.48.10 ignore la colonne. */
        const val STICKER_SOUND_FILE_NAME_IN_QUERY = "sticker_sound_file_name"

        const val METADATA = "metadata"
        private const val STICKERS = "stickers"
        private const val STICKERS_ASSET = "stickers_asset"

        private const val METADATA_CODE = 1
        private const val METADATA_CODE_FOR_SINGLE_PACK = 2
        private const val STICKERS_CODE = 3
        private const val STICKERS_ASSET_CODE = 4

        private const val TAG = "StickerContentProvider"
        private const val CONTENTS_JSON = "contents.json"
        private const val BACKUP_JSON = "contents.bak.json"
        private const val LEGACY_PACK_JSON = "pack.json"
        const val STICKER_DIR_NAME = "sticker_data"

        /** Un pack vide n'est pas exposé. Au-delà, WhatsApp décide lui-même
         *  (sa doc annonce 3 minimum ; Stikio ne bloque plus). */
        private const val MIN_STICKERS = 1

        fun stickerDir(context: Context): File = File(context.filesDir, STICKER_DIR_NAME)

        fun authority(context: Context): String = "${context.packageName}.stickercontentprovider"
    }

    private val matcher = UriMatcher(UriMatcher.NO_MATCH)

    data class Pack(
        val identifier: String,
        val name: String,
        val publisher: String,
        val trayImageFile: String,
        val imageDataVersion: String,
        val animated: Boolean,
        val stickers: List<Sticker>,
        /** Dossier contenant les fichiers (legacy : racine sticker_data). */
        val dir: File,
    )

    data class Sticker(
        val file: String,
        val emojis: List<String>,
        val label: String,
        /** Son au format WhatsApp, à la racine du dossier du pack (ou null). */
        val sound: String?,
    )

    override fun onCreate(): Boolean {
        val ctx = context ?: return false
        val authority = authority(ctx)
        matcher.addURI(authority, METADATA, METADATA_CODE)
        matcher.addURI(authority, "$METADATA/*", METADATA_CODE_FOR_SINGLE_PACK)
        matcher.addURI(authority, "$STICKERS/*", STICKERS_CODE)
        matcher.addURI(authority, "$STICKERS_ASSET/*/*", STICKERS_ASSET_CODE)
        return true
    }

    override fun query(
        uri: Uri,
        projection: Array<out String>?,
        selection: String?,
        selectionArgs: Array<out String>?,
        sortOrder: String?,
    ): Cursor {
        return when (matcher.match(uri)) {
            METADATA_CODE -> packCursor(uri, loadPacks())
            METADATA_CODE_FOR_SINGLE_PACK -> {
                val id = uri.lastPathSegment
                packCursor(uri, loadPacks().filter { it.identifier == id })
            }
            STICKERS_CODE -> stickersCursor(uri)
            else -> throw IllegalArgumentException("Unknown URI: $uri")
        }
    }

    override fun getType(uri: Uri): String {
        val authority = authority(requireNotNull(context))
        return when (matcher.match(uri)) {
            METADATA_CODE -> "vnd.android.cursor.dir/vnd.$authority.$METADATA"
            METADATA_CODE_FOR_SINGLE_PACK -> "vnd.android.cursor.item/vnd.$authority.$METADATA"
            STICKERS_CODE -> "vnd.android.cursor.dir/vnd.$authority.$STICKERS"
            STICKERS_ASSET_CODE -> {
                val name = uri.lastPathSegment.orEmpty()
                when {
                    name.endsWith(".png", ignoreCase = true) -> "image/png"
                    WaSound.isSupportedName(name) -> WaSound.mimeType(name)
                    else -> "image/webp"
                }
            }
            else -> throw IllegalArgumentException("Unknown URI: $uri")
        }
    }

    override fun openAssetFile(uri: Uri, mode: String): AssetFileDescriptor? {
        if (matcher.match(uri) != STICKERS_ASSET_CODE) return null
        val segments = uri.pathSegments
        require(segments.size == 3) { "path segments should be 3, uri is: $uri" }
        val identifier = segments[1]
        val fileName = segments[2]
        require(!TextUtils.isEmpty(identifier) && !TextUtils.isEmpty(fileName)) {
            "empty identifier/file, uri: $uri"
        }
        // Pas de traversée de répertoire : seul un fichier listé dans le pack est servi.
        if (fileName.contains('/') || fileName.contains("..")) return null

        val pack = loadPacks().firstOrNull { it.identifier == identifier } ?: return null
        val allowed = fileName == pack.trayImageFile ||
            pack.stickers.any { it.file == fileName || it.sound == fileName }
        if (!allowed) return null

        val file = File(pack.dir, fileName)
        if (!file.exists()) {
            Log.e(TAG, "Missing sticker file: ${file.absolutePath}")
            return null
        }
        val pfd = ParcelFileDescriptor.open(file, ParcelFileDescriptor.MODE_READ_ONLY)
        return AssetFileDescriptor(pfd, 0, file.length())
    }

    private fun loadPacks(): List<Pack> {
        val root = stickerDir(requireNotNull(context))
        // Une liste vide ferait croire à WhatsApp que ses packs n'existent plus.
        for (name in arrayOf(CONTENTS_JSON, BACKUP_JSON)) {
            val file = File(root, name)
            if (!file.exists()) continue
            try {
                return parseContents(file, root)
            } catch (e: Exception) {
                Log.e(TAG, "Failed to read $name", e)
            }
        }
        val legacy = File(root, LEGACY_PACK_JSON)
        if (!legacy.exists()) return emptyList()
        return try {
            listOfNotNull(parsePack(JSONObject(legacy.readText()), root))
        } catch (e: Exception) {
            Log.e(TAG, "Failed to read $LEGACY_PACK_JSON", e)
            emptyList()
        }
    }

    private fun parseContents(file: File, root: File): List<Pack> {
        val arr = JSONObject(file.readText()).optJSONArray("packs") ?: return emptyList()
        return (0 until arr.length()).mapNotNull { i ->
            val o = arr.getJSONObject(i)
            parsePack(o, File(root, o.getString("identifier")))
        }
    }

    private fun parsePack(o: JSONObject, dir: File): Pack? {
        val stickersJson = o.optJSONArray("stickers") ?: return null
        val stickers = mutableListOf<Sticker>()
        for (i in 0 until stickersJson.length()) {
            val s = stickersJson.getJSONObject(i)
            val emojisJson = s.optJSONArray("emojis")
            val emojis = mutableListOf<String>()
            if (emojisJson != null) {
                for (j in 0 until minOf(emojisJson.length(), 3)) emojis.add(emojisJson.getString(j))
            }
            if (emojis.isEmpty()) emojis.add("✨")
            stickers.add(
                Sticker(
                    file = s.getString("file"),
                    emojis = emojis,
                    label = s.optString("label", ""),
                    sound = s.optString("sound", "").takeIf { WaSound.isSupportedName(it) },
                ),
            )
        }
        if (stickers.size < MIN_STICKERS) return null
        return Pack(
            identifier = o.getString("identifier"),
            name = o.getString("name"),
            publisher = o.getString("publisher"),
            trayImageFile = o.optString("trayImageFile", "tray.png"),
            imageDataVersion = o.optString("imageDataVersion", "1"),
            animated = o.optBoolean("animated", false),
            stickers = stickers.take(30),
            dir = dir,
        )
    }

    private fun packCursor(uri: Uri, packs: List<Pack>): Cursor {
        val cursor = MatrixCursor(
            arrayOf(
                STICKER_PACK_IDENTIFIER_IN_QUERY,
                STICKER_PACK_NAME_IN_QUERY,
                STICKER_PACK_PUBLISHER_IN_QUERY,
                STICKER_PACK_ICON_IN_QUERY,
                ANDROID_APP_DOWNLOAD_LINK_IN_QUERY,
                IOS_APP_DOWNLOAD_LINK_IN_QUERY,
                PUBLISHER_EMAIL,
                PUBLISHER_WEBSITE,
                PRIVACY_POLICY_WEBSITE,
                LICENSE_AGREEMENT_WEBSITE,
                IMAGE_DATA_VERSION,
                AVOID_CACHE,
                ANIMATED_STICKER_PACK,
            ),
        )
        for (pack in packs) {
            cursor.newRow()
                .add(pack.identifier)
                .add(pack.name)
                .add(pack.publisher)
                .add(pack.trayImageFile)
                .add("")
                .add("")
                .add("")
                .add("")
                .add("")
                .add("")
                .add(pack.imageDataVersion)
                .add(0)
                .add(if (pack.animated) 1 else 0)
        }
        cursor.setNotificationUri(requireNotNull(context).contentResolver, uri)
        return cursor
    }

    private fun stickersCursor(uri: Uri): Cursor {
        val ctx = requireNotNull(context)
        val identifier = uri.lastPathSegment
        val cursor = MatrixCursor(
            arrayOf(
                STICKER_FILE_NAME_IN_QUERY,
                STICKER_FILE_EMOJI_IN_QUERY,
                STICKER_FILE_ACCESSIBILITY_TEXT_IN_QUERY,
                STICKER_SOUND_FILE_NAME_IN_QUERY,
            ),
        )
        // Un seul son refusé et WhatsApp rejette tout le pack : on ne déclare
        // que des sons conformes, et seulement aux applis qui les acceptent.
        val caller = callerPackage()
        val withSounds = WaSoundPolicy.allows(ctx, caller)
        var served = false
        loadPacks().firstOrNull { it.identifier == identifier }?.let { pack ->
            for (sticker in pack.stickers) {
                // Un seul fichier manquant et WhatsApp refuse toute la mise à jour.
                if (!File(pack.dir, sticker.file).exists()) {
                    Log.e(TAG, "Missing sticker file: ${sticker.file}")
                    continue
                }
                val sound = sticker.sound?.takeIf { withSounds && WaSound.isServable(File(pack.dir, it)) }
                if (sound != null) served = true
                cursor.addRow(
                    arrayOf(
                        sticker.file,
                        TextUtils.join(",", sticker.emojis),
                        sticker.label,
                        sound,
                    ),
                )
            }
        }
        if (served && caller != null) WaSoundPolicy.markServed(ctx, caller)
        cursor.setNotificationUri(ctx.contentResolver, uri)
        return cursor
    }

    /** Appli qui interroge le provider (WhatsApp, Business ou Stikio lui-même). */
    private fun callerPackage(): String? {
        val direct = try {
            callingPackage
        } catch (_: Exception) {
            null
        }
        if (direct != null) return direct
        return try {
            context?.packageManager?.getPackagesForUid(Binder.getCallingUid())?.firstOrNull()
        } catch (_: Exception) {
            null
        }
    }

    override fun insert(uri: Uri, values: ContentValues?): Uri? =
        throw UnsupportedOperationException("Not supported")

    override fun delete(uri: Uri, selection: String?, selectionArgs: Array<out String>?): Int =
        throw UnsupportedOperationException("Not supported")

    override fun update(
        uri: Uri,
        values: ContentValues?,
        selection: String?,
        selectionArgs: Array<out String>?,
    ): Int = throw UnsupportedOperationException("Not supported")
}
