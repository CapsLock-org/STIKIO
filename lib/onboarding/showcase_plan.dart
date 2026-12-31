import 'package:flutter/material.dart';

import '../l10n/locale_controller.dart';
import '../services/whatsapp_service.dart';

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
  static List<GlobalKey> create() => [
    createGallery,
    createVideo,
    createText,
    createCamera,
  ];
  static List<GlobalKey> editor() => [
    editorImage,
    editorText,
    editorSound,
    editorSave,
  ];
  static List<GlobalKey> pack() => [packAdd, packWhatsApp];
  static List<GlobalKey> sounds() => [soundsSegments, soundsRecorder];
}

/// Textes des bulles : un titre court, une phrase. Pas d'emoji.
abstract final class ShowcaseCopy {
  // Accueil.
  static ({String title, String body}) get create =>
      (title: tr.scCreateTitle, body: tr.scCreateBody);
  static ({String title, String body}) get stickers =>
      (title: tr.scStickersTitle, body: tr.scStickersBody);
  static ({String title, String body}) get sounds =>
      (title: tr.scSoundsTitle, body: tr.scSoundsBody);

  // Feuille « Créer ».
  static ({String title, String body}) get gallery =>
      (title: tr.scGalleryTitle, body: tr.scGalleryBody);
  static ({String title, String body}) get video =>
      (title: tr.scVideoTitle, body: tr.scVideoBody);
  static ({String title, String body}) get text =>
      (title: tr.scTextTitle, body: tr.scTextBody);
  static ({String title, String body}) get camera =>
      (title: tr.scCameraTitle, body: tr.scCameraBody);

  // Studio.
  static ({String title, String body}) get editorImage => (
    title: tr.scEditorImageTitle,
    body: WhatsAppService.canCutOut
        ? tr.scEditorImageBody
        : tr.scEditorImageBodyNoCutout,
  );
  static ({String title, String body}) get editorText =>
      (title: tr.scEditorTextTitle, body: tr.scEditorTextBody);
  static ({String title, String body}) get editorSound =>
      (title: tr.scEditorSoundTitle, body: tr.scEditorSoundBody);
  static ({String title, String body}) get editorSave =>
      (title: tr.scEditorSaveTitle, body: tr.scEditorSaveBody);

  // Pack.
  static ({String title, String body}) get packAdd =>
      (title: tr.scPackAddTitle, body: tr.scPackAddBody);
  static ({String title, String body}) get packWhatsApp =>
      (title: tr.scPackWhatsAppTitle, body: tr.scPackWhatsAppBody);

  // Onglet Sons.
  static ({String title, String body}) get soundsSegments =>
      (title: tr.scSoundsSegmentsTitle, body: tr.scSoundsSegmentsBody);
  static ({String title, String body}) get soundsRecorder =>
      (title: tr.scSoundsRecorderTitle, body: tr.scSoundsRecorderBody);
}
