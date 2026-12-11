package com.capslockdev.stikio

import android.app.Activity
import android.content.ClipData
import android.content.Intent
import android.net.Uri
import android.os.Bundle
import android.util.Log
import androidx.core.content.IntentCompat

/**
 * Relais du menu « Partager » d'Android (image ou vidéo).
 *
 * Le partage arrive dans la tâche de l'appli qui partage : ouvrir là une seconde
 * MainActivity ferait tourner deux Stikio sur les mêmes packs (chacun les garde en
 * mémoire et écraserait les ajouts de l'autre). Ce relais invisible renvoie donc le
 * fichier vers la MainActivity existante (ou en lance une dans sa propre tâche), avec
 * le droit de lecture, puis se ferme aussitôt.
 */
class ShareActivity : Activity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val forward = Intent(this, MainActivity::class.java).apply {
            action = MainActivity.ACTION_OPEN_SHARED
            addFlags(
                Intent.FLAG_ACTIVITY_NEW_TASK or
                    Intent.FLAG_ACTIVITY_CLEAR_TOP or
                    Intent.FLAG_ACTIVITY_SINGLE_TOP
            )
        }
        val uri = sharedUri(intent)
        val text = if (uri == null) sharedText(intent) else null
        if (uri != null) {
            val mime = try {
                contentResolver.getType(uri)
            } catch (_: Exception) {
                null
            } ?: intent.type
            // Dans ClipData et pas en « data » : Flutter prendrait l'URI pour une route.
            forward.clipData = ClipData.newRawUri("", uri)
            forward.putExtra(MainActivity.EXTRA_SHARED_MIME, mime)
            forward.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        } else if (text != null) {
            // Lien (TikTok, Instagram…) : Stikio explique comment enregistrer la vidéo.
            forward.putExtra(MainActivity.EXTRA_SHARED_TEXT, text.take(MAX_TEXT))
        }
        if (uri != null || text != null) {
            try {
                startActivity(forward)
            } catch (e: Exception) {
                // Rien à ouvrir : on rend la main à l'appli qui partageait.
                Log.w("Stikio", "Partage non transmis", e)
            }
        }
        finish()
    }

    private fun sharedUri(intent: Intent?): Uri? {
        if (intent?.action != Intent.ACTION_SEND) return null
        return IntentCompat.getParcelableExtra(intent, Intent.EXTRA_STREAM, Uri::class.java)
            ?: intent.clipData?.takeIf { it.itemCount > 0 }?.getItemAt(0)?.uri
    }

    private fun sharedText(intent: Intent?): String? {
        if (intent?.action != Intent.ACTION_SEND) return null
        return intent.getCharSequenceExtra(Intent.EXTRA_TEXT)?.toString()?.takeIf { it.isNotBlank() }
    }

    private companion object {
        /** Un message partagé plus long n'est pas un lien seul : inutile de tout garder. */
        const val MAX_TEXT = 2000
    }
}
