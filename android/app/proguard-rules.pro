# Keep WhatsApp sticker entry points (also kept via the manifest, but explicit is safer).
-keep class com.capslockdev.stikio.StickerContentProvider { *; }
-keep class com.capslockdev.stikio.MainActivity { *; }

# Avoid known Flutter release build failure: Missing class com.google.android.play.core…
-dontwarn com.google.android.play.core.**

# ML Kit (détourage) : règles consommateur fournies par la lib, on évite juste les warnings.
-dontwarn com.google.mlkit.**
