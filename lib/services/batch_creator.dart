import 'dart:typed_data';

import '../models/sticker_draft.dart';
import '../models/sticker_models.dart';
import '../theme/stikio_theme.dart';
import 'pack_store.dart';
import 'sticker_renderer.dart';

class BatchOptions {
  const BatchOptions({
    this.aiCutout = true,
    this.outline = true,
    this.shadow = true,
  });
  final bool aiCutout;
  final bool outline;
  final bool shadow;
}

class BatchResult {
  const BatchResult({
    required this.created,
    required this.aiCut,
    required this.failed,
    required this.skippedFull,
  });
  final int created;
  final int aiCut;
  final int failed;
  final int skippedFull;
}

/// « Pack express » : transforme une série de photos en stickers prêts pour
/// WhatsApp (détourage IA + contour blanc + ombre), sans passer par le studio.
class BatchCreator {
  static Future<BatchResult> createFromImages({
    required PackStore store,
    required StickerPack pack,
    required List<Future<Uint8List> Function()> sources,
    BatchOptions options = const BatchOptions(),
    void Function(int done, int total)? onProgress,
  }) async {
    var created = 0;
    var aiCut = 0;
    var failed = 0;
    var skipped = 0;
    try {
      for (var i = 0; i < sources.length; i++) {
        if (pack.isFull) {
          skipped = sources.length - i;
          break;
        }
        try {
          var img = await StickerRenderer.decode(await sources[i]());
          var cut = false;
          if (options.aiCutout) {
            final c = await StickerRenderer.removeBackgroundAI(img);
            if (c != null) {
              img = c;
              cut = true;
              aiCut++;
            }
          }
          final painter = StickerPainter(
            image: img,
            scale: cut ? 0.9 : 1.0,
            // Sans détourage : tuile arrondie pour garder un rendu « sticker ».
            shape: cut ? StickerShape.none : StickerShape.roundedRect,
            outlineWidth: options.outline ? 10 : 0,
            outlineColor: StikioColors.white,
            hasShadow: options.shadow,
          );
          final webp = await StickerRenderer.renderWebp(painter);
          await store.addSticker(pack, webp: webp, persist: false);
          created++;
        } catch (_) {
          failed++;
        }
        onProgress?.call(i + 1, sources.length);
      }
    } finally {
      if (created > 0) await store.commitBatch(pack);
    }
    return BatchResult(
      created: created,
      aiCut: aiCut,
      failed: failed,
      skippedFull: skipped,
    );
  }
}
