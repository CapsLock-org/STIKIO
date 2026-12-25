import 'package:flutter/material.dart';

import '../l10n/locale_controller.dart';
import '../models/sticker_models.dart';
import '../services/pack_store.dart';
import '../theme/stikio_theme.dart';
import 'stikio_widgets.dart';

/// Choix d'un pack : un nouveau, ou l'un de ceux de l'appli ([except] à part ;
/// un pack plein est grisé). Null si la feuille est fermée.
/// [newPackName] : nom du nouveau pack (sinon « Mon pack N »).
Future<StickerPack?> showPackPicker(
  BuildContext context, {
  required PackStore store,
  required String title,
  StickerPack? except,
  String? newPackName,
}) {
  final others = store.packs
      .where((p) => p.identifier != except?.identifier)
      .toList();
  return showModalBottomSheet<StickerPack>(
    context: context,
    isScrollControlled: true,
    builder: (ctx) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(ctx).height * 0.6,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
              child: Text(title, style: StikioTypography.subtitle(ctx)),
            ),
            Flexible(
              child: ListView(
                shrinkWrap: true,
                children: [
                  ListTile(
                    leading: const Icon(
                      Icons.create_new_folder_outlined,
                      color: StikioColors.violet,
                    ),
                    title: Text(ctx.l.newPack),
                    onTap: () async {
                      final p = await store.createPack(name: newPackName);
                      if (ctx.mounted) Navigator.pop(ctx, p);
                    },
                  ),
                  for (final p in others)
                    ListTile(
                      enabled: !p.isFull,
                      leading: SizedBox(
                        width: 40,
                        height: 40,
                        child: PackTrayThumb(store: store, pack: p),
                      ),
                      title: Text(
                        p.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        p.isFull
                            ? tr.full
                            : '${p.stickers.length}/${StickerPack.maxStickers}',
                      ),
                      onTap: () => Navigator.pop(ctx, p),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Aperçu de l'icône d'un pack (icône générée ou 1er sticker).
class PackTrayThumb extends StatelessWidget {
  const PackTrayThumb({super.key, required this.store, required this.pack});
  final PackStore store;
  final StickerPack pack;

  @override
  Widget build(BuildContext context) {
    final s = pack.traySticker;
    return Container(
      decoration: BoxDecoration(
        color: StikioColors.lavande,
        borderRadius: BorderRadius.circular(StikioRadius.md),
      ),
      padding: const EdgeInsets.all(4),
      child: s == null
          ? const Center(child: StikioMark(size: 24))
          : Image.file(
              store.fileOf(pack, s),
              fit: BoxFit.contain,
              gaplessPlayback: true,
              errorBuilder: (_, _, _) => const SizedBox.shrink(),
            ),
    );
  }
}
