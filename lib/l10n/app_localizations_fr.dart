// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for French (`fr`).
class AppLocalizationsFr extends AppLocalizations {
  AppLocalizationsFr([String locale = 'fr']) : super(locale);

  @override
  String get language => 'Langue';

  @override
  String get languageSystem => 'Langue du téléphone';

  @override
  String get languageFrench => 'Français';

  @override
  String get languageEnglish => 'English';

  @override
  String get privacy => 'Confidentialité';

  @override
  String get linkCopied => 'Lien copié';

  @override
  String get startupError => 'Erreur au démarrage :';

  @override
  String get newPack => 'Nouveau pack';

  @override
  String get packName => 'Nom du pack';

  @override
  String get author => 'Auteur';

  @override
  String get cancel => 'Annuler';

  @override
  String get create => 'Créer';

  @override
  String stickersAdded(int count, String pack) {
    return '$count sticker(s) ajouté(s) à « $pack »';
  }

  @override
  String get createMySticker => 'Créer mon sticker';

  @override
  String get noSticker => 'Aucun sticker';

  @override
  String get createSticker => 'Créer un sticker';

  @override
  String get open => 'Ouvrir';

  @override
  String get add => 'Ajouter';

  @override
  String stickerCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stickers',
      one: '1 sticker',
      zero: '0 sticker',
    );
    return '$_temp0';
  }

  @override
  String stickerCountAnimated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stickers · animés',
      one: '1 sticker · animé',
    );
    return '$_temp0';
  }

  @override
  String get navStickers => 'Stickers';

  @override
  String get navSounds => 'Sons';

  @override
  String get srcGallery => 'Galerie';

  @override
  String get srcVideo => 'Vidéo';

  @override
  String get srcCamera => 'Caméra';

  @override
  String get srcText => 'Texte';

  @override
  String get srcMany => 'Plusieurs';

  @override
  String get next => 'Suivant';

  @override
  String get yourTurn => 'À toi';

  @override
  String get videoAndroidOnly =>
      'La vidéo n’est pas disponible sur ce téléphone.';

  @override
  String cannotOpenFileWith(String error) {
    return 'Impossible d’ouvrir ce fichier : $error';
  }

  @override
  String get cannotOpenFile => 'Impossible d’ouvrir ce fichier.';

  @override
  String get scCreateTitle => 'Ton premier sticker';

  @override
  String get scCreateBody =>
      'Tout commence ici. Touche + pour le créer maintenant.';

  @override
  String get scStickersTitle => 'Tes packs';

  @override
  String get scStickersBody =>
      'Tes stickers sont rangés ici, prêts pour WhatsApp.';

  @override
  String get scSoundsTitle => 'Sons';

  @override
  String get scSoundsBody =>
      'Ta voix ou un bruitage : tes stickers parlent dans WhatsApp.';

  @override
  String get scGalleryTitle => 'Galerie';

  @override
  String get scGalleryBody =>
      'Une photo de ton téléphone. Le fond s’enlève tout seul.';

  @override
  String get scVideoTitle => 'Vidéo';

  @override
  String get scVideoBody =>
      'Choisis un passage : il devient un sticker animé, avec le son.';

  @override
  String get scTextTitle => 'Texte';

  @override
  String get scTextBody => 'Quelques mots suffisent pour un sticker.';

  @override
  String get scCameraTitle => 'Caméra';

  @override
  String get scCameraBody => 'Prends une photo et transforme-la tout de suite.';

  @override
  String get scEditorImageTitle => 'Image';

  @override
  String get scEditorImageBody => 'Détoure, gomme, recadre ou change le fond.';

  @override
  String get scEditorImageBodyNoCutout => 'Gomme, recadre ou change le fond.';

  @override
  String get scEditorTextTitle => 'Texte';

  @override
  String get scEditorTextBody =>
      'Ajoute une phrase, puis choisis la police et la couleur.';

  @override
  String get scEditorSoundTitle => 'Son';

  @override
  String get scEditorSoundBody =>
      'Ajoute ta voix, un son ou un bruitage à ton sticker.';

  @override
  String get scEditorSaveTitle => 'Ajouter';

  @override
  String get scEditorSaveBody =>
      'Quand ça te plaît, ajoute le sticker à ton pack.';

  @override
  String get scPackAddTitle => 'Encore des stickers';

  @override
  String get scPackAddBody => 'WhatsApp demande au moins 3 stickers par pack.';

  @override
  String get scPackWhatsAppTitle => 'Ajouter à WhatsApp';

  @override
  String get scPackWhatsAppBody =>
      'Envoie ton pack dans WhatsApp. Les sons suivent si WhatsApp est à jour.';

  @override
  String get scSoundsSegmentsTitle => 'Mes sons et bruitages';

  @override
  String get scSoundsSegmentsBody =>
      'Tes enregistrements, et des bruitages prêts à l’emploi.';

  @override
  String get scSoundsRecorderTitle => 'Enregistrer';

  @override
  String get scSoundsRecorderBody =>
      'Enregistre ta voix, importe un son ou celui d’une vidéo, puis crée un sticker avec.';

  @override
  String get linkVideoGeneric => 'Vidéo d’un lien';

  @override
  String linkVideoFrom(String source) {
    return 'Vidéo $source';
  }

  @override
  String get linkSaveFirst => 'Enregistre d’abord la vidéo sur ton téléphone.';

  @override
  String get linkAppGeneric => 'l’appli';

  @override
  String get linkSaveTikTok => 'Partager, puis Enregistrer la vidéo';

  @override
  String get linkSaveOther => 'enregistre la vidéo';

  @override
  String linkStep1(String app, String save) {
    return 'Dans $app : $save';
  }

  @override
  String get linkStep2 => 'Reviens ici : la galerie s’ouvre';

  @override
  String get back => 'Retour';

  @override
  String backTo(String source) {
    return 'Retour à $source';
  }

  @override
  String get alreadySaved => 'Déjà enregistrée';

  @override
  String get emojiCatEmotions => 'Émotions';

  @override
  String get emojiCatLove => 'Amour';

  @override
  String get emojiCatGestures => 'Gestes';

  @override
  String get emojiCatParty => 'Fête';

  @override
  String get emojiCatAnimals => 'Animaux';

  @override
  String get emojiCatFood => 'Food';

  @override
  String get emojiCatMisc => 'Divers';

  @override
  String get stickerEmojis => 'Emojis du sticker';

  @override
  String get emojiHint =>
      'WhatsApp propose ton sticker quand tu tapes ces emojis.';

  @override
  String get confirm => 'Valider';

  @override
  String get videoUnreadable => 'Impossible de lire cette vidéo.';

  @override
  String cutFailed(String error) {
    return 'Découpe impossible : $error';
  }

  @override
  String get close => 'Fermer';

  @override
  String get cut => 'Couper';

  @override
  String get done => 'Terminé';

  @override
  String get pause => 'Pause';

  @override
  String get play => 'Lire';

  @override
  String get trimStart => 'Début';

  @override
  String get trimEnd => 'Fin';

  @override
  String get trimHint => 'Appui long sur un bord : réglage fin';

  @override
  String get noColor => 'Aucune couleur';

  @override
  String get color => 'Couleur';

  @override
  String get sounds => 'Sons';

  @override
  String get skipAll => 'Passer tout';

  @override
  String get use => 'Utiliser';

  @override
  String get allowMic => 'Autorise le micro pour enregistrer.';

  @override
  String recordFailed(String error) {
    return 'Enregistrement impossible : $error';
  }

  @override
  String get soundUnreadable => 'Ce son est illisible sur cet appareil.';

  @override
  String get whatsNew => 'Quoi de neuf';

  @override
  String get newsVideoSoundTitle => 'Le son de tes vidéos';

  @override
  String get newsVideoSoundBody =>
      'Dans Sons, touche Importer puis Vidéo. Stikio garde juste le son, prêt pour un sticker.';

  @override
  String get tryIt => 'Essayer';

  @override
  String get videoWithoutSound => 'Cette vidéo n’a pas de son.';

  @override
  String get soundImporting => 'Import du son…';

  @override
  String get soundImported => 'Son importé';

  @override
  String get soundLoading => 'Chargement du son…';

  @override
  String get soundKeptNote => 'Gardé dans Mes sons';

  @override
  String soundKeepFailed(String error) {
    return 'Impossible de garder ce son : $error';
  }

  @override
  String get rename => 'Renommer';

  @override
  String get ok => 'OK';

  @override
  String deleteNamed(String name) {
    return 'Supprimer « $name » ?';
  }

  @override
  String get deleteSoundNote =>
      'Les stickers qui l’utilisent gardent leur son.';

  @override
  String get delete => 'Supprimer';

  @override
  String get tabMySounds => 'Mes sons';

  @override
  String get tabEffects => 'Bruitages';

  @override
  String get gotIt => 'Compris';

  @override
  String get record => 'Enregistrer';

  @override
  String get import => 'Importer';

  @override
  String get noSound => 'Aucun son';

  @override
  String get more => 'Plus';

  @override
  String get stop => 'Arrêter';

  @override
  String get listen => 'Écouter';

  @override
  String get ssYourStickerHasSound => 'Ton sticker a du son';

  @override
  String get ssWhatsappMutes =>
      'Ton WhatsApp coupe le son des packs. La version sonore le garde.';

  @override
  String get ssCreateSoundVersion => 'Créer la version sonore';

  @override
  String get later => 'Plus tard';

  @override
  String get ssAndroidOnly =>
      'Les stickers sonores ne sont pas disponibles sur ce téléphone.';

  @override
  String get ssAddSoundFirst => 'Ajoute d’abord un son : Modifier › Son.';

  @override
  String get ssNoWhatsapp => 'WhatsApp n’est pas installé sur cet appareil.';

  @override
  String get ssSendWith => 'Envoyer avec…';

  @override
  String get ssCreateIn => 'Créer le sticker dans…';

  @override
  String get ssPreparing => 'Préparation du sticker sonore…';

  @override
  String ssVideoFailed(String error) {
    return 'Impossible de préparer la vidéo : $error';
  }

  @override
  String ssCantOpen(String app) {
    return 'Impossible d’ouvrir $app.';
  }

  @override
  String get ssAllowFiles =>
      'Autorise l’accès aux fichiers, puis touche à nouveau « Créer dans WhatsApp ».';

  @override
  String get ssSaveFailed =>
      'Impossible d’enregistrer la vidéo dans la galerie.';

  @override
  String ssVideoReady(String secs) {
    return 'Vidéo sonore prête ($secs s)';
  }

  @override
  String ssInGallery(String app) {
    return 'Dans ta galerie (Films › Stikio). Dans $app :';
  }

  @override
  String get ssStep1Title => 'Créer un sticker';

  @override
  String get ssStep1Body => 'Discussion › Emoji › Stickers › Créer.';

  @override
  String get ssStep2Title => 'Choisis la vidéo Stikio';

  @override
  String get ssStep2Long =>
      'La 1re des « Récents ». Garde le bon passage (5 s), puis « Terminé ».';

  @override
  String get ssStep2Short => 'La 1re des « Récents », puis « Terminé ».';

  @override
  String get ssStep3Title => 'Active le son';

  @override
  String get ssStep3Body =>
      'Touche l’onde sonore (elle devient verte), puis ajoute.';

  @override
  String get ssNoWave =>
      'Pas d’onde sonore ? WhatsApp l’active compte par compte. Envoie-le alors en vidéo.';

  @override
  String ssOpenApp(String app) {
    return 'Ouvrir $app';
  }

  @override
  String get ssSendAsVideoInstead => 'Envoyer plutôt en vidéo';

  @override
  String get ssSoundVersion => 'Version sonore';

  @override
  String get ssBackground => 'FOND';

  @override
  String get ssCreateInWhatsApp => 'Créer dans WhatsApp';

  @override
  String get ssSendAsVideo => 'Envoyer en vidéo';

  @override
  String get cropNeed3 => 'Pose au moins 3 coins sur l’image.';

  @override
  String get cropCircleHint =>
      'Déplace le cercle et tire un coin pour l’agrandir.';

  @override
  String cropPolyStart(int count) {
    return 'Touche l’image pour poser les coins ($count/3 min).';
  }

  @override
  String cropPolyAdjust(int count) {
    return '$count coins · glisse un point pour l’ajuster.';
  }

  @override
  String get undo => 'Annuler';

  @override
  String get clear => 'Effacer';

  @override
  String get cropFree => 'Libre';

  @override
  String get cropSquare => '1:1 Carré';

  @override
  String get cropLassoHint =>
      'Entoure au doigt la zone à découper aux ciseaux.';

  @override
  String get restart => 'Recommencer';

  @override
  String get cropTitle => 'Rogner & Découper';

  @override
  String get cropCrop => 'Rogner';

  @override
  String get cropCircle => 'Cercle';

  @override
  String get cropPolygon => 'Polygone';

  @override
  String get cropScissors => 'Ciseaux';

  @override
  String get cropCutting => 'Découpage…';

  @override
  String get cropApply => 'Appliquer la découpe';

  @override
  String get waAndroidOnlyAdd =>
      'L’ajout direct à WhatsApp n’est pas disponible sur ce téléphone.';

  @override
  String get waAlreadyIn =>
      'Pack déjà dans WhatsApp. Tes modifications y sont synchronisées automatiquement.';

  @override
  String get waRefusedWord => 'refusé';

  @override
  String get waCancelledWord => 'annulé';

  @override
  String waTargetOutcome(String message, String app, String outcome) {
    return '$message $app : $outcome.';
  }

  @override
  String waRefusedPack(String error) {
    return 'WhatsApp a refusé le pack : $error';
  }

  @override
  String waCancelledOrRefused(int min, int count) {
    return 'Ajout annulé ou refusé. Si tu n’as rien annulé, WhatsApp veut sans doute $min stickers ($count ici).';
  }

  @override
  String get waAddCancelled => 'Ajout annulé.';

  @override
  String get and => ' et ';

  @override
  String waWhere(String pack, String apps) {
    return '« $pack » est dans $apps';
  }

  @override
  String waWhereTip(String where) {
    return '$where ! Discussion → Emoji → Stickers.';
  }

  @override
  String waNoSound(String where) {
    return '$where, sans le son.';
  }

  @override
  String waWithSound(String where) {
    return '$where, avec le son.';
  }

  @override
  String get waSoundRefusedVersion => 'cette version le refuse encore';

  @override
  String waUpdateApp(String app) {
    return 'mets $app à jour';
  }

  @override
  String waNoSoundWhy(String where, String why) {
    return '$where, sans le son : $why.';
  }

  @override
  String get waUpdateThem => 'mets-les à jour';

  @override
  String get waNotAcceptedYet => 'pas encore accepté';

  @override
  String waSoundMixed(String where, String loud, String quiet, String why) {
    return '$where. Son : $loud oui, $quiet non ($why).';
  }

  @override
  String waSavedAlready(String where) {
    return 'Enregistré. Déjà dans $where.';
  }

  @override
  String get saved => 'Enregistré';

  @override
  String get openEllipsis => 'Ouvrir…';

  @override
  String get waSendAndroidOnly =>
      'L’envoi vers WhatsApp n’est pas disponible sur ce téléphone.';

  @override
  String waReadyIn(String app) {
    return 'Prêt dans $app';
  }

  @override
  String waReadyPath(String pack) {
    return 'Discussion → Emoji → Stickers → « $pack ».';
  }

  @override
  String get icon => 'icône';

  @override
  String get waAddPackTo => 'Ajouter le pack à…';

  @override
  String get waBoth => 'Les deux : tu confirmes dans chaque WhatsApp.';

  @override
  String get both => 'Les deux';

  @override
  String get waPackCompliant => 'Pack conforme à WhatsApp';

  @override
  String waPointsToFix(int count) {
    return '$count point(s) à corriger';
  }

  @override
  String get waAllRulesOk =>
      'Toutes les règles WhatsApp sont respectées (taille, format, icône, emojis, sons).';

  @override
  String get waWouldRefuse =>
      'WhatsApp refuserait le pack en l’état. Corrige ces points puis réessaie.';

  @override
  String packFullMax(int max) {
    return 'Pack plein : $max stickers maximum.';
  }

  @override
  String get packFull => 'Pack plein.';

  @override
  String batchAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stickers ajoutés',
      one: '1 sticker ajouté',
    );
    return '$_temp0';
  }

  @override
  String batchNoCutout(int count) {
    return '$count sans détourage';
  }

  @override
  String batchExtra(int count) {
    return '$count en trop';
  }

  @override
  String batchFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count échecs',
      one: '1 échec',
    );
    return '$_temp0';
  }

  @override
  String get whichSticker => 'Quel sticker ?';

  @override
  String get renamePack => 'Renommer le pack';

  @override
  String get name => 'Nom';

  @override
  String get save => 'Enregistrer';

  @override
  String deletePackNamed(String name) {
    return 'Supprimer « $name » ?';
  }

  @override
  String deletePackDetail(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stickers',
      one: '1 sticker',
      zero: '0 sticker',
    );
    return '$_temp0';
  }

  @override
  String deletePackDetailWa(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stickers',
      one: '1 sticker',
      zero: '0 sticker',
    );
    return '$_temp0, ici et dans WhatsApp.';
  }

  @override
  String get stickerAnimated => 'Sticker animé';

  @override
  String get sticker => 'Sticker';

  @override
  String get trayUpdated => 'Icône du pack mise à jour';

  @override
  String get duplicated => 'Dupliqué';

  @override
  String get deleteThisSticker => 'Supprimer ce sticker ?';

  @override
  String get stickerDeleted => 'Sticker supprimé';

  @override
  String get moveTo => 'Déplacer vers…';

  @override
  String get copyTo => 'Copier vers…';

  @override
  String movedTo(String name) {
    return 'Déplacé vers « $name »';
  }

  @override
  String copiedTo(String name) {
    return 'Copié vers « $name »';
  }

  @override
  String packIsFull(String name) {
    return '« $name » est plein.';
  }

  @override
  String get full => 'Plein';

  @override
  String get reorderHint => 'Maintiens un sticker, puis glisse-le.';

  @override
  String soundRefusedBy(String app) {
    return 'Son refusé par $app';
  }

  @override
  String get soundVersion => 'Version sonore';

  @override
  String soundMutedOld(String app) {
    return 'Son coupé : $app trop ancien';
  }

  @override
  String get update => 'Mettre à jour';

  @override
  String headerAnimated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stickers · animés',
      one: '1 sticker · animé',
    );
    return '$_temp0';
  }

  @override
  String get headerFullSuffix => ' · plein';

  @override
  String get backTip => 'Retour';

  @override
  String get finishReorder => 'Terminer le tri';

  @override
  String get reorder => 'Réorganiser';

  @override
  String addToApp(String app) {
    return 'Ajouter à $app';
  }

  @override
  String get shareImages => 'Partager les images';

  @override
  String get checkForWhatsApp => 'Vérifier pour WhatsApp';

  @override
  String get deletePack => 'Supprimer le pack';

  @override
  String get emptyPack => 'Pack vide';

  @override
  String get openPackHint =>
      'Ouvre le pack dans WhatsApp, ou ajoute-le à l’autre WhatsApp.';

  @override
  String openApp(String app) {
    return 'Ouvrir $app';
  }

  @override
  String get addToWhatsApp => 'Ajouter à WhatsApp';

  @override
  String emojisLabel(String emojis) {
    return 'Emojis $emojis';
  }

  @override
  String get edit => 'Modifier';

  @override
  String get send => 'Envoyer';

  @override
  String get soundShort => 'Sonore';

  @override
  String get soundWord => 'Son';

  @override
  String get share => 'Partager';

  @override
  String get editSound => 'Modifier le son';

  @override
  String get packIcon => 'Icône du pack';

  @override
  String get duplicate => 'Dupliquer';

  @override
  String get stopSound => 'Arrêter le son';

  @override
  String get severalPhotos => 'Plusieurs photos';

  @override
  String maxRemaining(int count) {
    return '$count max';
  }

  @override
  String get autoCutout => 'Détourage automatique';

  @override
  String get whiteOutline => 'Contour blanc';

  @override
  String get shadow => 'Ombre';

  @override
  String get choosePhotos => 'Choisir les photos';

  @override
  String get creatingStickers => 'Création des stickers…';

  @override
  String get toolImage => 'Image';

  @override
  String get toolText => 'Texte';

  @override
  String get toolSound => 'Son';

  @override
  String get toolEmoji => 'Emoji';

  @override
  String get toolDraw => 'Dessin';

  @override
  String get toolEffects => 'Effets';

  @override
  String get videoSound => 'Son de la vidéo';

  @override
  String get videoNotFound => 'Vidéo introuvable : choisis-la à nouveau.';

  @override
  String cannotOpenVideo(String error) {
    return 'Impossible d’ouvrir la vidéo : $error';
  }

  @override
  String get cutoutProgress => 'Détourage…';

  @override
  String cutoutProgressN(int i, int n) {
    return 'Détourage $i/$n';
  }

  @override
  String get cutoutUnavailable =>
      'Détourage indisponible sur cet appareil pour l’instant. Essaie « Fond uni » ou la gomme.';

  @override
  String cutoutFailed(String error) {
    return 'Détourage impossible : $error';
  }

  @override
  String get textDefault => 'TEXTE';

  @override
  String get allowMicShort => 'Autorise le micro pour enregistrer un son.';

  @override
  String addedToMySounds(String name) {
    return '« $name » ajouté à Mes sons';
  }

  @override
  String get stickerSound => 'Son du sticker';

  @override
  String soundProcessFailed(String error) {
    return 'Traitement du son impossible : $error';
  }

  @override
  String get animatedPack => 'Pack animé';

  @override
  String animatedPackBody(int count, String pack) {
    return 'WhatsApp ne mélange pas fixes et animés : les $count sticker(s) fixe(s) de « $pack » passeront au format animé, sans bouger.';
  }

  @override
  String createError(String error) {
    return 'Erreur lors de la création : $error';
  }

  @override
  String get discardSticker => 'Abandonner ce sticker ?';

  @override
  String get discardChanges => 'Abandonner les modifications ?';

  @override
  String get discard => 'Abandonner';

  @override
  String get redo => 'Rétablir';

  @override
  String get add2 => 'Ajouter';

  @override
  String get toolCut => 'Couper';

  @override
  String get toolCutout => 'Détourer';

  @override
  String get toolEraser => 'Gomme';

  @override
  String get toolRestore => 'Restaurer';

  @override
  String get toolSolid => 'Fond uni';

  @override
  String get toolCrop => 'Recadrer';

  @override
  String get toolRotate => 'Pivoter';

  @override
  String get toolMirror => 'Miroir';

  @override
  String get toolCenter => 'Centrer';

  @override
  String get toolReplace => 'Remplacer';

  @override
  String get brushSize => 'Taille du pinceau';

  @override
  String get bgTolerance => 'Tolérance du fond';

  @override
  String get yourText => 'Ton texte';

  @override
  String get newText => 'Nouveau texte';

  @override
  String get deleteThisText => 'Supprimer ce texte';

  @override
  String get tabFont => 'Police';

  @override
  String get tabStyle => 'Style';

  @override
  String get tabColor => 'Couleur';

  @override
  String get tabSize => 'Taille';

  @override
  String get textSize => 'Taille du texte';

  @override
  String get textAngle => 'Angle du texte';

  @override
  String get accentBackground => 'Fond';

  @override
  String get accentShadow => 'Ombre';

  @override
  String get accentOutline => 'Contour';

  @override
  String get keepInMySounds => 'Garder dans Mes sons';

  @override
  String get removeSound => 'Retirer le son';

  @override
  String get boost => 'Boost';

  @override
  String get fade => 'Fondu';

  @override
  String addEmoji(String emoji) {
    return 'Ajouter $emoji';
  }

  @override
  String get allEmojis => 'Tous les emojis';

  @override
  String get emojiSize => 'Taille de l’emoji';

  @override
  String get deleteThisEmoji => 'Supprimer cet emoji';

  @override
  String get emojiAngle => 'Angle de l’emoji';

  @override
  String get strokeThickness => 'Épaisseur du trait';

  @override
  String get clearDrawings => 'Effacer les dessins';

  @override
  String get fxAnim => 'Anim';

  @override
  String get fxOutline => 'Contour';

  @override
  String get fxBackground => 'Fond';

  @override
  String get fxShape => 'Forme';

  @override
  String get fxFilter => 'Filtre';

  @override
  String get fxLight => 'Lumière';

  @override
  String get brightness => 'Luminosité';

  @override
  String get contrast => 'Contraste';

  @override
  String get speed => 'Vitesse';

  @override
  String get outlineThickness => 'Épaisseur du contour';

  @override
  String stickerSoundLabel(String label) {
    return 'Son du sticker, $label';
  }

  @override
  String get stopShort => 'Arrêter';

  @override
  String get continueLabel => 'Continuer';

  @override
  String get shapeNone => 'Libre';

  @override
  String get shapeCircle => 'Cercle';

  @override
  String get shapeRoundedRect => 'Arrondi';

  @override
  String get shapeStikioFold => 'Stikio';

  @override
  String get shapeHeart => 'Cœur';

  @override
  String get shapeStar => 'Étoile';

  @override
  String get shapeBubble => 'Bulle';

  @override
  String get shapeHexagon => 'Hexagone';

  @override
  String get filterNone => 'Original';

  @override
  String get filterVivid => 'Éclatant';

  @override
  String get filterBw => 'N&B';

  @override
  String get filterSepia => 'Sépia';

  @override
  String get filterWarm => 'Chaud';

  @override
  String get filterCool => 'Froid';

  @override
  String get filterVintage => 'Rétro';

  @override
  String get textStyleOutline => 'Contour';

  @override
  String get textStylePill => 'Pastille';

  @override
  String get textStyleShadow => 'Ombre';

  @override
  String get textStylePlain => 'Simple';

  @override
  String get fontBricolage => 'Bricolage';

  @override
  String get fontDmSans => 'DM Sans';

  @override
  String get fontBebas => 'Impact';

  @override
  String get fontAnton => 'Affiche';

  @override
  String get fontBangers => 'BD';

  @override
  String get fontLuckiest => 'Cartoon';

  @override
  String get fontMarker => 'Marqueur';

  @override
  String get fontPacifico => 'Script';

  @override
  String get fontLobster => 'Rétro';

  @override
  String get fontPressStart => 'Pixel';

  @override
  String get fontMono => 'Mono';

  @override
  String get motionNone => 'Aucune';

  @override
  String get motionBounce => 'Rebond';

  @override
  String get motionPulse => 'Pulsation';

  @override
  String get motionJelly => 'Gelée';

  @override
  String get motionShake => 'Secousse';

  @override
  String get motionSwing => 'Balancier';

  @override
  String get motionSpin => 'Rotation';

  @override
  String get motionFloat => 'Flotte';

  @override
  String get motionZoom => 'Zoom';

  @override
  String get motionRainbow => 'Arc-en-ciel';

  @override
  String get motionTypewriter => 'Machine à écrire';

  @override
  String get motionBlink => 'Clignote';

  @override
  String get fxBoing => 'Boing';

  @override
  String get fxPop => 'Pop';

  @override
  String get fxDing => 'Ding';

  @override
  String get fxCoin => 'Pièce';

  @override
  String get fxTada => 'Tadaa';

  @override
  String get fxBuzzer => 'Raté';

  @override
  String get fxSadTrombone => 'Wah wah';

  @override
  String get fxLaser => 'Laser';

  @override
  String get fxWhoosh => 'Whoosh';

  @override
  String get fxDrumroll => 'Roulement';

  @override
  String get fxSlide => 'Sifflet';

  @override
  String get fxAlarm => 'Alarme';

  @override
  String get fxCrickets => 'Grillons';

  @override
  String get fxHeartbeat => 'Cœur';

  @override
  String get fxApplause => 'Bravo';

  @override
  String get pvEmpty => 'Le pack est vide.';

  @override
  String pvDocMin(int min, int n) {
    return 'La doc WhatsApp demande $min stickers ($n ici) : si WhatsApp refuse, ajoute-en un ou deux.';
  }

  @override
  String pvMin(int min, int missing) {
    return 'WhatsApp demande au moins $min stickers : ajoute-en encore $missing.';
  }

  @override
  String pvMax(int max, int n) {
    return 'Maximum $max stickers par pack (actuellement $n).';
  }

  @override
  String get pvNeedName => 'Le pack doit avoir un nom.';

  @override
  String get pvNameLong => 'Le nom du pack dépasse 128 caractères.';

  @override
  String get pvNeedAuthor => 'Indique un nom d’auteur.';

  @override
  String get pvAuthorLong => 'Le nom d’auteur dépasse 128 caractères.';

  @override
  String get pvBadId => 'Identifiant de pack invalide.';

  @override
  String get pvTrayMissing => 'L’icône du pack est manquante.';

  @override
  String pvTrayHeavy(String size) {
    return 'L’icône du pack pèse $size (la doc WhatsApp indique 50 Ko).';
  }

  @override
  String get pvTraySquare =>
      'L’icône du pack doit être carrée (entre 24 et 512 px).';

  @override
  String pvSticker(int n) {
    return 'Sticker $n';
  }

  @override
  String pvFileMissing(String label) {
    return '$label : fichier introuvable.';
  }

  @override
  String pvNotWebp(String label) {
    return '$label : ce n’est pas un WebP valide.';
  }

  @override
  String pvWrongSize(String label, int w, int h) {
    return '$label : ${w}x$h px au lieu de 512x512.';
  }

  @override
  String pvAnimHeavy(String label, String size) {
    return '$label : $size, WhatsApp refuse un animé de plus de 500 Ko.';
  }

  @override
  String pvFrameShort(String label) {
    return '$label : une image dure moins de 8 ms.';
  }

  @override
  String pvAnimLong(String label, String secs) {
    return '$label : animation de $secs s (max 10 s).';
  }

  @override
  String pvStaticHeavy(String label, String size) {
    return '$label : $size, WhatsApp refuse un sticker fixe de plus de 100 Ko.';
  }

  @override
  String pvEmojiCount(String label) {
    return '$label : il faut 1 à 3 emojis.';
  }

  @override
  String pvEmojiPick(String label) {
    return '$label : choisis des emojis pour le retrouver dans la recherche WhatsApp.';
  }

  @override
  String pvSoundNotConverted(String label) {
    return '$label : son non converti, il sera muet dans WhatsApp.';
  }

  @override
  String pvSoundBad(String label, String error) {
    return '$label : son non conforme ($error), muet dans WhatsApp.';
  }

  @override
  String get pvUnreadable => 'illisible';

  @override
  String get pvMixed =>
      'Le pack mélange stickers animés et statiques : enregistre-le à nouveau pour le corriger.';

  @override
  String get pvTip =>
      'Astuce : un pack plus fourni (6 à 30 stickers) est plus agréable à utiliser.';

  @override
  String kbUnit(int n) {
    return '$n Ko';
  }

  @override
  String get veNormal => 'Normal';

  @override
  String get veChipmunk => 'Écureuil';

  @override
  String get veGiant => 'Géant';

  @override
  String get veRobot => 'Robot';

  @override
  String get veEcho => 'Écho';

  @override
  String get veMegaphone => 'Mégaphone';

  @override
  String get veReverse => 'À l’envers';

  @override
  String get kindVoice => 'Voix';

  @override
  String get kindSound => 'Son';

  @override
  String get kindVideo => 'Vidéo';

  @override
  String get kindFx => 'Bruitage';

  @override
  String get shareErrType => 'Partage une image ou une vidéo.';

  @override
  String get shareErrSize => 'Vidéo trop lourde (plus de 500 Mo).';

  @override
  String get shareErrSpace => 'Pas assez de place sur le téléphone.';

  @override
  String get waErrNotInstalled => 'WhatsApp n’est pas installé.';

  @override
  String get waErrInProgress => 'Un ajout est déjà en cours.';

  @override
  String get waErrAlreadyAdded => 'Ce pack est déjà dans WhatsApp.';

  @override
  String get waErrPreview =>
      'il signale un problème dans le pack (souvent un sticker trop lourd). Modifie ou supprime le dernier sticker ajouté puis réessaie.';

  @override
  String packAlreadyFull(int max) {
    return 'Le pack contient déjà $max stickers.';
  }

  @override
  String get trayCreateFailed => 'Impossible de créer l’icône du pack.';

  @override
  String get videoAndroidOnlyShort => 'Vidéo indisponible sur ce téléphone';

  @override
  String get stickerUnreadable => 'Sticker illisible';

  @override
  String get videoEncoderUnavailable => 'Encodeur vidéo indisponible';

  @override
  String get noFrameToAnimate => 'Aucune image à animer.';

  @override
  String get waIosSent =>
      'Pack envoyé à WhatsApp. Confirme l’ajout dans WhatsApp.';

  @override
  String waIosFailed(String error) {
    return 'Impossible d’envoyer le pack à WhatsApp : $error';
  }

  @override
  String get waStickersPack => 'WhatsApp';

  @override
  String get waStickersTitle => 'Stickers WhatsApp';

  @override
  String get waStickersMine => 'Mes stickers WhatsApp';

  @override
  String get waSync => 'Synchroniser';

  @override
  String get waSyncIntro => 'Retrouve ici tes anciens stickers.';

  @override
  String get waSyncWhy => 'Ton téléphone demande ton accord, une seule fois';

  @override
  String get waSyncHow =>
      'Le bon dossier s’ouvre tout seul. Touche ces deux boutons, et tu reviens ici.';

  @override
  String get waSyncPrivacy => 'Stikio lit tes stickers, jamais tes messages.';

  @override
  String get waSyncUseFolder => 'Utiliser ce dossier';

  @override
  String get waSyncAllow => 'Autoriser';

  @override
  String get waTabRecent => 'Récents';

  @override
  String get waTabPacks => 'Packs';

  @override
  String get waCreated => 'Créés';

  @override
  String waPage(int count) {
    return 'Page $count';
  }

  @override
  String get waPagePrevious => 'Page précédente';

  @override
  String get waPageNext => 'Page suivante';

  @override
  String waSoundsLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sons restés dans WhatsApp',
      one: '1 son resté dans WhatsApp',
    );
    return '$_temp0';
  }

  @override
  String get waShareOne => 'Un seul sticker';

  @override
  String get waShareTitle => 'Partager un sticker';

  @override
  String get waShareStep1 => 'Appui long sur le sticker, dans un chat';

  @override
  String get waShareStep2 => 'Les 3 points, puis Partager';

  @override
  String get waShareStep3 => 'Stikio, parfois derrière « Plus »';

  @override
  String get waSelectAll => 'Tout';

  @override
  String get waSyncWrongFolder =>
      'Aucun sticker dans ce dossier. Garde celui qui s’ouvre tout seul.';

  @override
  String get waSyncCancelled =>
      'Reste sur le dossier qui s’ouvre et touche « Utiliser ce dossier ».';

  @override
  String get waSyncNone => 'Aucun sticker ici pour l’instant.';

  @override
  String get waSyncUnavailable =>
      'Ton téléphone ne permet pas d’ouvrir ce dossier.';

  @override
  String waSyncFailed(String error) {
    return 'Impossible de lire tes stickers : $error';
  }

  @override
  String get waAddTo => 'Ajouter à';

  @override
  String waAddCount(int count) {
    return 'Ajouter $count';
  }

  @override
  String get waImporting => 'Ajout des stickers';

  @override
  String get waAlreadyHere => 'Déjà dans Stikio';

  @override
  String get waClearSelection => 'Tout désélectionner';
}
