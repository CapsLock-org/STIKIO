import 'package:flutter/material.dart';

/// Plan du premier tour ShowcaseView (v5) — cibles UI et textes.
///
/// Principes :
/// - Un seul parcours « premier lancement » (accueil + créer), court (≤ 7 étapes).
/// - Pas de tour dans l'éditeur au 1er lancement : trop d'outils ; indices contextuels plus tard.
/// - Clés stables : une [GlobalKey] par cible, réutilisées pour relancer le tour.
///
/// Prochaine étape : wrapper [ShowCaseWidget] / [ShowcaseView] dans `main` /
/// `PacksScreen`, envelopper les widgets listés, appeler `startShowCase` après le splash.
abstract final class ShowcasePlan {
  // --- Accueil ---------------------------------------------------------------

  static final createButton = GlobalKey(debugLabel: 'sc_create');
  static final stickersTab = GlobalKey(debugLabel: 'sc_stickers_tab');
  static final soundsTab = GlobalKey(debugLabel: 'sc_sounds_tab');
  static final newPack = GlobalKey(debugLabel: 'sc_new_pack');
  static final packCard = GlobalKey(debugLabel: 'sc_pack_card');
  static final packAddWhatsApp = GlobalKey(debugLabel: 'sc_pack_whatsapp');

  // --- Feuille Créer (optionnel, 2ᵉ vague) -----------------------------------

  static final createGallery = GlobalKey(debugLabel: 'sc_create_gallery');
  static final createVideo = GlobalKey(debugLabel: 'sc_create_video');

  /// Ordre du tour d'accueil (état vide : sans carte pack / WhatsApp).
  static List<GlobalKey> homeEmptyTour() => [
        createButton,
        stickersTab,
        soundsTab,
        newPack,
      ];

  /// Ordre quand au moins un pack existe.
  static List<GlobalKey> homeWithPacksTour() => [
        createButton,
        packCard,
        packAddWhatsApp,
        soundsTab,
        newPack,
      ];
}

/// Textes FR des bulles (titre + description).
abstract final class ShowcaseCopy {
  static const create = (
    title: 'Créer un sticker',
    body: 'Photo, vidéo, caméra, texte ou plusieurs d’un coup. C’est le point de départ.',
  );

  static const stickers = (
    title: 'Tes packs',
    body: 'Tous tes packs WhatsApp sont ici. Ouvre-en un pour modifier ou ajouter.',
  );

  static const sounds = (
    title: 'Sons',
    body: 'Enregistre, importe ou choisis un bruitage, puis crée un sticker avec ce son.',
  );

  static const newPack = (
    title: 'Nouveau pack',
    body: 'Crée un pack nommé (auteur + titre) quand tu veux organiser autrement.',
  );

  static const packCard = (
    title: 'Ton pack',
    body: 'Aperçu des stickers. Touche la carte pour ouvrir le pack.',
  );

  static const whatsapp = (
    title: 'Ajouter à WhatsApp',
    body: 'Quand le pack est prêt, envoie-le d’un tap vers WhatsApp.',
  );

  static const gallery = (
    title: 'Galerie',
    body: 'Le chemin le plus rapide : une photo, puis le studio (détour, texte, son…).',
  );

  static const video = (
    title: 'Vidéo',
    body: 'Coupe un extrait, Stikio en fait un sticker animé (avec le son si tu veux).',
  );
}

/// Carte des fonctionnalités (référence pour configurer d’autres tours).
///
/// | Zone | Features clés | Showcase ? |
/// |------|---------------|------------|
/// | Accueil nav | Stickers / + Créer / Sons | Oui (1er tour) |
/// | Accueil packs | Logo, nouveau pack, carte, Ajouter/Ouvrir WA | Oui (partiel) |
/// | Créer | Galerie, Vidéo, Caméra, Texte, Plusieurs | Oui (vague 2 ou sheet) |
/// | Partage entrant | Image/vidéo/lien depuis d’autres apps | Non (flux naturel) |
/// | Pack | Grille, + créer, menu, sync WA, sons | Tour pack plus tard |
/// | Sticker actions | Envoyer, son, éditer, emojis, tray… | Non (menus) |
/// | Éditeur | Image, Texte, Son, Emoji, Dessin, Effets | Tour contextuel plus tard |
/// | Image tools | Détourer, gomme, fond, crop, pivoter… | Indices à la 1ʳᵉ ouverture outil |
/// | Son | Vidéo / micro / bibliothèque / FX / import | Idem |
/// | Sons tab | Bibliothèque, enregistrer, créer avec son | Couvert via onglet Sons |
abstract final class ShowcaseFeatureMap {
  const ShowcaseFeatureMap._();
}
