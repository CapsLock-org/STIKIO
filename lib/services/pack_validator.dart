import 'dart:typed_data';

import '../models/sticker_models.dart';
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
  static final RegExp _identifierChars = RegExp(r"^[\w\-.,' ]+$");

  static Future<PackReport> validate(PackStore store, StickerPack pack) async {
    final issues = <PackIssue>[];

    // Pack
    final n = pack.stickers.length;
    if (n < StickerPack.minStickers) {
      issues.add(const PackIssue(IssueLevel.error, 'Le pack est vide.'));
    } else if (n < StickerPack.whatsappDocMinStickers) {
      issues.add(PackIssue(
        IssueLevel.warning,
        'La doc WhatsApp demande ${StickerPack.whatsappDocMinStickers} stickers ($n ici) : '
        'si WhatsApp refuse, ajoute-en un ou deux.',
      ));
    }
    if (n > StickerPack.maxStickers) {
      issues.add(PackIssue(
        IssueLevel.error,
        'Maximum ${StickerPack.maxStickers} stickers par pack (actuellement $n).',
      ));
    }
    if (pack.name.trim().isEmpty) {
      issues.add(const PackIssue(IssueLevel.error, 'Le pack doit avoir un nom.'));
    } else if (pack.name.length > StickerPack.maxNameLength) {
      issues.add(const PackIssue(IssueLevel.error, 'Le nom du pack dépasse 128 caractères.'));
    }
    if (pack.publisher.trim().isEmpty) {
      issues.add(const PackIssue(IssueLevel.error, "Indique un nom d'auteur."));
    } else if (pack.publisher.length > StickerPack.maxNameLength) {
      issues.add(const PackIssue(IssueLevel.error, "Le nom d'auteur dépasse 128 caractères."));
    }
    if (!_identifierChars.hasMatch(pack.identifier) || pack.identifier.length > 128) {
      issues.add(const PackIssue(IssueLevel.error, 'Identifiant de pack invalide.'));
    }

    // Icône
    final tray = store.trayFileOf(pack);
    if (n > 0) {
      if (!await tray.exists()) {
        issues.add(const PackIssue(IssueLevel.error, "L'icône du pack est manquante."));
      } else {
        final len = await tray.length();
        if (len > trayMaxBytes) {
          issues.add(PackIssue(
            IssueLevel.warning,
            "L'icône du pack pèse ${_kb(len)} (la doc WhatsApp indique 50 Ko).",
          ));
        }
        final dims = _pngSize(await tray.openRead(0, 32).fold<List<int>>(
              <int>[],
              (a, b) => a..addAll(b),
            ));
        if (dims != null &&
            (dims.$1 != dims.$2 || dims.$1 < trayMinSide || dims.$1 > trayMaxSide)) {
          issues.add(const PackIssue(
            IssueLevel.error,
            "L'icône du pack doit être carrée (entre 24 et 512 px).",
          ));
        }
      }
    }

    // Stickers
    var animatedCount = 0;
    for (var i = 0; i < n; i++) {
      final s = pack.stickers[i];
      final label = 'Sticker ${i + 1}';
      final f = store.fileOf(pack, s);
      if (!await f.exists()) {
        issues.add(PackIssue(IssueLevel.error, '$label : fichier introuvable.', stickerId: s.id));
        continue;
      }
      final Uint8List bytes = await f.readAsBytes();
      final info = WebpInfo.parse(bytes);
      if (!info.valid) {
        issues.add(PackIssue(IssueLevel.error, "$label : ce n'est pas un WebP valide.", stickerId: s.id));
        continue;
      }
      if (info.width != 512 || info.height != 512) {
        issues.add(PackIssue(
          IssueLevel.error,
          '$label : ${info.width}x${info.height} px au lieu de 512x512.',
          stickerId: s.id,
        ));
      }
      if (info.animated) {
        animatedCount++;
        if (bytes.length > animatedMaxBytes) {
          issues.add(PackIssue(
            IssueLevel.error,
            '$label : ${_kb(bytes.length)}, WhatsApp refuse un animé de plus de 500 Ko.',
            stickerId: s.id,
          ));
        }
        if (info.frameDurationsMs.isNotEmpty && info.minFrameDurationMs < minFrameMs) {
          issues.add(PackIssue(
            IssueLevel.error,
            '$label : une image dure moins de 8 ms.',
            stickerId: s.id,
          ));
        }
        if (info.totalDurationMs > maxAnimationMs) {
          issues.add(PackIssue(
            IssueLevel.error,
            '$label : animation de ${(info.totalDurationMs / 1000).toStringAsFixed(1)} s (max 10 s).',
            stickerId: s.id,
          ));
        }
      } else if (bytes.length > staticMaxBytes) {
        issues.add(PackIssue(
          IssueLevel.error,
          '$label : ${_kb(bytes.length)}, WhatsApp refuse un sticker fixe de plus de 100 Ko.',
          stickerId: s.id,
        ));
      }
      if (s.emojis.isEmpty || s.emojis.length > StickerItem.maxEmojis) {
        issues.add(PackIssue(
          IssueLevel.error,
          '$label : il faut 1 à 3 emojis.',
          stickerId: s.id,
        ));
      } else if (s.emojis.length == 1 && s.emojis.first == StickerItem.defaultEmojis.first) {
        issues.add(PackIssue(
          IssueLevel.warning,
          '$label : choisis des emojis pour le retrouver dans la recherche WhatsApp.',
          stickerId: s.id,
        ));
      }
    }

    // Sons (WhatsApp 2.26.48.10+). Un son refusé ferait refuser TOUT le pack :
    // le provider ne déclare que des sons conformes, les autres restent muets.
    final withAudio = [
      for (var i = 0; i < n; i++)
        if (store.audioOf(pack, pack.stickers[i]) != null) i,
    ];
    if (withAudio.isNotEmpty) {
      final checks = await WhatsAppService.checkPackSounds(pack.identifier);
      final byFile = {
        for (final c in checks)
          if (c.file != null) c.file!: c,
      };
      for (final i in withAudio) {
        final s = pack.stickers[i];
        final label = 'Sticker ${i + 1}';
        if (store.waSoundOf(pack, s) == null) {
          issues.add(PackIssue(
            IssueLevel.warning,
            '$label : son non converti, il sera muet dans WhatsApp.',
            stickerId: s.id,
          ));
          continue;
        }
        if (checks.isEmpty) continue; // contrôle natif indisponible
        final c = byFile[s.file];
        if (c == null || !c.ok) {
          issues.add(PackIssue(
            IssueLevel.warning,
            '$label : son non conforme (${c?.error ?? 'illisible'}), muet dans WhatsApp.',
            stickerId: s.id,
          ));
        }
      }
    }

    if (animatedCount > 0 && animatedCount < n) {
      issues.add(const PackIssue(
        IssueLevel.error,
        'Le pack mélange stickers animés et statiques : enregistre-le à nouveau pour le corriger.',
      ));
    }
    if (n >= StickerPack.whatsappDocMinStickers && n < 6) {
      issues.add(const PackIssue(
        IssueLevel.warning,
        'Astuce : un pack plus fourni (6 à 30 stickers) est plus agréable à utiliser.',
      ));
    }

    return PackReport(issues);
  }

  static String _kb(int bytes) => '${(bytes / 1024).toStringAsFixed(0)} Ko';

  /// Largeur/hauteur depuis l'en-tête IHDR d'un PNG.
  static (int, int)? _pngSize(List<int> b) {
    if (b.length < 24) return null;
    if (b[0] != 0x89 || b[1] != 0x50 || b[2] != 0x4E || b[3] != 0x47) return null;
    int be(int o) => (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];
    return (be(16), be(20));
  }
}
