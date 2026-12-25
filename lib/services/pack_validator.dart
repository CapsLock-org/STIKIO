import '../l10n/locale_controller.dart';

import 'dart:typed_data';

import '../models/sticker_models.dart';
import 'ios_whatsapp.dart';
import 'pack_store.dart';
import 'webp_animator.dart';
import 'whatsapp_service.dart';

enum IssueLevel { error, warning }

class PackIssue {
  const PackIssue(this.level, this.message, {this.stickerId});
  final IssueLevel level;
  final String message;
  final String? stickerId;

  bool get isError => level == IssueLevel.error;
}

class PackReport {
  const PackReport(this.issues);
  final List<PackIssue> issues;

  bool get ok => !issues.any((i) => i.isError);
  List<PackIssue> get errors => issues.where((i) => i.isError).toList();
  List<PackIssue> get warnings => issues.where((i) => !i.isError).toList();
  Set<String> get brokenStickerIds =>
      errors.map((e) => e.stickerId).whereType<String>().toSet();
}

/// Contrôle le pack avant de l'ouvrir dans WhatsApp.
///
/// Bloquent : les défauts de format (fichier manquant, pas un WebP, pas
/// 512×512, mélange animé/statique, emojis) et le poids des stickers.
/// Testé sur WhatsApp Business 2.26.47 (déc. 2026) : statique 161 Ko refusé,
/// 83 Ko accepté ; animé 628 Ko refusé, 398 Ko accepté ; pack d'UN seul
/// sticker accepté. Restent de simples avertissements, faute de refus
/// constaté : moins de 3 stickers et icône de plus de 50 Ko.
class PackValidator {
  static const int staticMaxBytes = 100 * 1024;
  static const int animatedMaxBytes = 500 * 1024;
  static const int trayMaxBytes = 50 * 1024;
  static const int trayMinSide = 24;
  static const int trayMaxSide = 512;
  static const int minFrameMs = 8;
  static const int maxAnimationMs = 10000;

  /// Durée visée à la création : WhatsApp iOS additionne les images en virgule
  /// flottante, 10 s pile peut donc être refusé.
  static const int targetAnimationMs = 9900;
  static final RegExp _identifierChars = RegExp(r"^[\w\-.,' ]+$");

  /// L'image d'un sticker, seule, respecte les règles bloquantes : 512×512,
  /// poids, et durées si elle est animée.
  static bool imageFits(Uint8List webp) {
    final i = WebpInfo.parse(webp);
    if (!i.valid || i.width != 512 || i.height != 512) return false;
    if (!i.animated) return webp.length <= staticMaxBytes;
    // Une seule image : WhatsApp ne la compte pas comme animée.
    return i.frameDurationsMs.length > 1 &&
        webp.length <= animatedMaxBytes &&
        i.minFrameDurationMs >= minFrameMs &&
        i.totalDurationMs <= maxAnimationMs;
  }

  static Future<PackReport> validate(PackStore store, StickerPack pack) async {
    final issues = <PackIssue>[];

    // Pack
    final n = pack.stickers.length;
    if (n < StickerPack.minStickers) {
      issues.add(PackIssue(IssueLevel.error, tr.pvEmpty));
    } else if (n < StickerPack.whatsappDocMinStickers) {
      // iPhone : 3 stickers minimum, comme l'exige la doc WhatsApp iOS.
      issues.add(
        PackIssue(
          IosWhatsApp.supported ? IssueLevel.error : IssueLevel.warning,
          IosWhatsApp.supported
              ? tr.pvMin(
                  StickerPack.whatsappDocMinStickers,
                  StickerPack.whatsappDocMinStickers - n,
                )
              : tr.pvDocMin(StickerPack.whatsappDocMinStickers, n),
        ),
      );
    }
    if (n > StickerPack.maxStickers) {
      issues.add(
        PackIssue(IssueLevel.error, tr.pvMax(StickerPack.maxStickers, n)),
      );
    }
    if (pack.name.trim().isEmpty) {
      issues.add(PackIssue(IssueLevel.error, tr.pvNeedName));
    } else if (pack.name.length > StickerPack.maxNameLength) {
      issues.add(PackIssue(IssueLevel.error, tr.pvNameLong));
    }
    if (pack.publisher.trim().isEmpty) {
      issues.add(PackIssue(IssueLevel.error, tr.pvNeedAuthor));
    } else if (pack.publisher.length > StickerPack.maxNameLength) {
      issues.add(PackIssue(IssueLevel.error, tr.pvAuthorLong));
    }
    if (!_identifierChars.hasMatch(pack.identifier) ||
        pack.identifier.length > 128) {
      issues.add(PackIssue(IssueLevel.error, tr.pvBadId));
    }

    // Icône
    final tray = store.trayFileOf(pack);
    if (n > 0) {
      if (!await tray.exists()) {
        issues.add(PackIssue(IssueLevel.error, tr.pvTrayMissing));
      } else {
        final len = await tray.length();
        if (len > trayMaxBytes) {
          issues.add(PackIssue(IssueLevel.warning, tr.pvTrayHeavy(_kb(len))));
        }
        final dims = _pngSize(
          await tray
              .openRead(0, 32)
              .fold<List<int>>(<int>[], (a, b) => a..addAll(b)),
        );
        if (dims != null &&
            (dims.$1 != dims.$2 ||
                dims.$1 < trayMinSide ||
                dims.$1 > trayMaxSide)) {
          issues.add(PackIssue(IssueLevel.error, tr.pvTraySquare));
        }
      }
    }

    // Stickers
    var animatedCount = 0;
    for (var i = 0; i < n; i++) {
      final s = pack.stickers[i];
      final label = tr.pvSticker(i + 1);
      final f = store.fileOf(pack, s);
      if (!await f.exists()) {
        issues.add(
          PackIssue(IssueLevel.error, tr.pvFileMissing(label), stickerId: s.id),
        );
        continue;
      }
      final Uint8List bytes = await f.readAsBytes();
      final info = WebpInfo.parse(bytes);
      if (!info.valid) {
        issues.add(
          PackIssue(IssueLevel.error, tr.pvNotWebp(label), stickerId: s.id),
        );
        continue;
      }
      if (info.width != 512 || info.height != 512) {
        issues.add(
          PackIssue(
            IssueLevel.error,
            tr.pvWrongSize(label, info.width, info.height),
            stickerId: s.id,
          ),
        );
      }
      if (info.animated) {
        animatedCount++;
        if (bytes.length > animatedMaxBytes) {
          issues.add(
            PackIssue(
              IssueLevel.error,
              tr.pvAnimHeavy(label, _kb(bytes.length)),
              stickerId: s.id,
            ),
          );
        }
        if (info.frameDurationsMs.isNotEmpty &&
            info.minFrameDurationMs < minFrameMs) {
          issues.add(
            PackIssue(
              IssueLevel.error,
              tr.pvFrameShort(label),
              stickerId: s.id,
            ),
          );
        }
        if (info.totalDurationMs > maxAnimationMs) {
          issues.add(
            PackIssue(
              IssueLevel.error,
              tr.pvAnimLong(
                label,
                (info.totalDurationMs / 1000).toStringAsFixed(1),
              ),
              stickerId: s.id,
            ),
          );
        }
      } else if (bytes.length > staticMaxBytes) {
        issues.add(
          PackIssue(
            IssueLevel.error,
            tr.pvStaticHeavy(label, _kb(bytes.length)),
            stickerId: s.id,
          ),
        );
      }
      if (s.emojis.isEmpty || s.emojis.length > StickerItem.maxEmojis) {
        issues.add(
          PackIssue(IssueLevel.error, tr.pvEmojiCount(label), stickerId: s.id),
        );
      } else if (s.emojis.length == 1 &&
          s.emojis.first == StickerItem.defaultEmojis.first) {
        issues.add(
          PackIssue(IssueLevel.warning, tr.pvEmojiPick(label), stickerId: s.id),
        );
      }
    }

    // Sons (WhatsApp 2.26.48.10+). Un son refusé ferait refuser TOUT le pack :
    // le provider ne déclare que des sons conformes, les autres restent muets.
    final withAudio = [
      for (var i = 0; i < n; i++)
        if (store.audioOf(pack, pack.stickers[i]) != null) i,
    ];
    if (withAudio.isNotEmpty &&
        (WhatsAppService.supported || IosWhatsApp.supported)) {
      final checks = await WhatsAppService.checkPackSounds(pack.identifier);
      final byFile = {
        for (final c in checks)
          if (c.file != null) c.file!: c,
      };
      for (final i in withAudio) {
        final s = pack.stickers[i];
        final label = tr.pvSticker(i + 1);
        if (store.waSoundOf(pack, s) == null) {
          issues.add(
            PackIssue(
              IssueLevel.warning,
              tr.pvSoundNotConverted(label),
              stickerId: s.id,
            ),
          );
          continue;
        }
        if (checks.isEmpty) continue; // contrôle natif indisponible
        final c = byFile[s.file];
        if (c == null || !c.ok) {
          issues.add(
            PackIssue(
              IssueLevel.warning,
              tr.pvSoundBad(label, c?.error ?? tr.pvUnreadable),
              stickerId: s.id,
            ),
          );
        }
      }
    }

    if (animatedCount > 0 && animatedCount < n) {
      issues.add(PackIssue(IssueLevel.error, tr.pvMixed));
    }
    if (n >= StickerPack.whatsappDocMinStickers && n < 6) {
      issues.add(PackIssue(IssueLevel.warning, tr.pvTip));
    }

    return PackReport(issues);
  }

  static String _kb(int bytes) => tr.kbUnit((bytes / 1024).round());

  /// Largeur/hauteur depuis l'en-tête IHDR d'un PNG.
  static (int, int)? _pngSize(List<int> b) {
    if (b.length < 24) return null;
    if (b[0] != 0x89 || b[1] != 0x50 || b[2] != 0x4E || b[3] != 0x47) {
      return null;
    }
    int be(int o) =>
        (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];
    return (be(16), be(20));
  }
}
