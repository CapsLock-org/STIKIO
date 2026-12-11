import 'package:flutter/material.dart';

/// Cibles des guides (une [GlobalKey] par élément montré).
///
/// Premier lancement, création du premier sticker :
/// accueil (+, Stickers, Sons) → Créer (Galerie, Vidéo, Texte, Caméra) →
/// studio (Image, Texte, Son, Ajouter) → pack (+, Ajouter à WhatsApp).
/// Onglet Sons, à la première visite : Mes sons / Bruitages, Enregistrer.
abstract final class ShowcasePlan {
  // Accueil.
  static final createButton = GlobalKey(debugLabel: 'sc_create');
  static final stickersTab = GlobalKey(debugLabel: 'sc_stickers_tab');
  static final soundsTab = GlobalKey(debugLabel: 'sc_sounds_tab');

  // Feuille « Créer ».
  static final createGallery = GlobalKey(debugLabel: 'sc_create_gallery');
  static final createVideo = GlobalKey(debugLabel: 'sc_create_video');
  static final createText = GlobalKey(debugLabel: 'sc_create_text');
  static final createCamera = GlobalKey(debugLabel: 'sc_create_camera');

  // Studio.
  static final editorImage = GlobalKey(debugLabel: 'sc_editor_image');
  static final editorText = GlobalKey(debugLabel: 'sc_editor_text');
  static final editorSound = GlobalKey(debugLabel: 'sc_editor_sound');
  static final editorSave = GlobalKey(debugLabel: 'sc_editor_save');

  // Pack.
  static final packAdd = GlobalKey(debugLabel: 'sc_pack_add');
  static final packWhatsApp = GlobalKey(debugLabel: 'sc_pack_whatsapp');

  // Onglet Sons.
  static final soundsSegments = GlobalKey(debugLabel: 'sc_sounds_segments');
  static final soundsRecorder = GlobalKey(debugLabel: 'sc_sounds_recorder');

  static List<GlobalKey> home() => [createButton, stickersTab, soundsTab];
  static List<GlobalKey> create() => [createGallery, createVideo, createText, createCamera];
  static List<GlobalKey> editor() => [editorImage, editorText, editorSound, editorSave];
  static List<GlobalKey> pack() => [packAdd, packWhatsApp];
  static List<GlobalKey> sounds() => [soundsSegments, soundsRecorder];
}

/// Textes des bulles : un titre court, une phrase. Pas d'emoji.
abstract final class ShowcaseCopy {
  // Accueil.
  static const create = (
    title: 'Ton premier sticker',
    body: 'Tout commence ici. Touche + pour le créer maintenant.',
  );
  static const stickers = (
    title: 'Tes packs',
    body: 'Tes stickers sont rangés ici, prêts pour WhatsApp.',
  );
  static const sounds = (
    title: 'Sons',
    body: 'Ta voix ou un bruitage : tes stickers parlent dans WhatsApp.',
  );

  // Feuille « Créer ».
  static const gallery = (
    title: 'Galerie',
    body: 'Une photo de ton téléphone. Le fond s’enlève tout seul.',
  );
  static const video = (
    title: 'Vidéo',
    body: 'Choisis un passage : il devient un sticker animé, avec le son.',
  );
  static const text = (
    title: 'Texte',
    body: 'Quelques mots suffisent pour un sticker.',
  );
  static const camera = (
    title: 'Caméra',
    body: 'Prends une photo et transforme-la tout de suite.',
  );

  // Studio.
  static const editorImage = (
    title: 'Image',
    body: 'Détoure, gomme, recadre ou change le fond.',
  );
  static const editorText = (
    title: 'Texte',
    body: 'Ajoute une phrase, puis choisis la police et la couleur.',
  );
  static const editorSound = (
    title: 'Son',
    body: 'Ajoute ta voix ou un bruitage : le sticker se joue dans WhatsApp.',
  );
  static const editorSave = (
    title: 'Ajouter',
    body: 'Quand ça te plaît, ajoute le sticker à ton pack.',
  );

  // Pack.
  static const packAdd = (
    title: 'Encore des stickers',
    body: 'WhatsApp demande au moins 3 stickers par pack.',
  );
  static const packWhatsApp = (
    title: 'Ajouter à WhatsApp',
    body: 'Envoie ton pack dans WhatsApp. Les sons suivent.',
  );

  // Onglet Sons.
  static const soundsSegments = (
    title: 'Mes sons et bruitages',
    body: 'Tes enregistrements, et des bruitages prêts à l’emploi.',
  );
  static const soundsRecorder = (
    title: 'Enregistrer',
    body: 'Enregistre ta voix ou importe un son, puis crée un sticker avec.',
  );
}
