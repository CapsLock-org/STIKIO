import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:intl/intl.dart' as intl;

import 'app_localizations_en.dart';
import 'app_localizations_fr.dart';

// ignore_for_file: type=lint

/// Callers can lookup localized strings with an instance of AppLocalizations
/// returned by `AppLocalizations.of(context)`.
///
/// Applications need to include `AppLocalizations.delegate()` in their app's
/// `localizationDelegates` list, and the locales they support in the app's
/// `supportedLocales` list. For example:
///
/// ```dart
/// import 'l10n/app_localizations.dart';
///
/// return MaterialApp(
///   localizationsDelegates: AppLocalizations.localizationsDelegates,
///   supportedLocales: AppLocalizations.supportedLocales,
///   home: MyApplicationHome(),
/// );
/// ```
///
/// ## Update pubspec.yaml
///
/// Please make sure to update your pubspec.yaml to include the following
/// packages:
///
/// ```yaml
/// dependencies:
///   # Internationalization support.
///   flutter_localizations:
///     sdk: flutter
///   intl: any # Use the pinned version from flutter_localizations
///
///   # Rest of dependencies
/// ```
///
/// ## iOS Applications
///
/// iOS applications define key application metadata, including supported
/// locales, in an Info.plist file that is built into the application bundle.
/// To configure the locales supported by your app, you’ll need to edit this
/// file.
///
/// First, open your project’s ios/Runner.xcworkspace Xcode workspace file.
/// Then, in the Project Navigator, open the Info.plist file under the Runner
/// project’s Runner folder.
///
/// Next, select the Information Property List item, select Add Item from the
/// Editor menu, then select Localizations from the pop-up menu.
///
/// Select and expand the newly-created Localizations item then, for each
/// locale your application supports, add a new item and select the locale
/// you wish to add from the pop-up menu in the Value field. This list should
/// be consistent with the languages listed in the AppLocalizations.supportedLocales
/// property.
abstract class AppLocalizations {
  AppLocalizations(String locale)
    : localeName = intl.Intl.canonicalizedLocale(locale.toString());

  final String localeName;

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations)!;
  }

  static const LocalizationsDelegate<AppLocalizations> delegate =
      _AppLocalizationsDelegate();

  /// A list of this localizations delegate along with the default localizations
  /// delegates.
  ///
  /// Returns a list of localizations delegates containing this delegate along with
  /// GlobalMaterialLocalizations.delegate, GlobalCupertinoLocalizations.delegate,
  /// and GlobalWidgetsLocalizations.delegate.
  ///
  /// Additional delegates can be added by appending to this list in
  /// MaterialApp. This list does not have to be used at all if a custom list
  /// of delegates is preferred or required.
  static const List<LocalizationsDelegate<dynamic>> localizationsDelegates =
      <LocalizationsDelegate<dynamic>>[
        delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
      ];

  /// A list of this localizations delegate's supported locales.
  static const List<Locale> supportedLocales = <Locale>[
    Locale('en'),
    Locale('fr'),
  ];

  /// No description provided for @language.
  ///
  /// In fr, this message translates to:
  /// **'Langue'**
  String get language;

  /// No description provided for @languageSystem.
  ///
  /// In fr, this message translates to:
  /// **'Langue du téléphone'**
  String get languageSystem;

  /// No description provided for @languageFrench.
  ///
  /// In fr, this message translates to:
  /// **'Français'**
  String get languageFrench;

  /// No description provided for @languageEnglish.
  ///
  /// In fr, this message translates to:
  /// **'English'**
  String get languageEnglish;

  /// No description provided for @privacy.
  ///
  /// In fr, this message translates to:
  /// **'Confidentialité'**
  String get privacy;

  /// No description provided for @linkCopied.
  ///
  /// In fr, this message translates to:
  /// **'Lien copié'**
  String get linkCopied;

  /// No description provided for @startupError.
  ///
  /// In fr, this message translates to:
  /// **'Erreur au démarrage :'**
  String get startupError;

  /// No description provided for @newPack.
  ///
  /// In fr, this message translates to:
  /// **'Nouveau pack'**
  String get newPack;

  /// No description provided for @packName.
  ///
  /// In fr, this message translates to:
  /// **'Nom du pack'**
  String get packName;

  /// No description provided for @author.
  ///
  /// In fr, this message translates to:
  /// **'Auteur'**
  String get author;

  /// No description provided for @cancel.
  ///
  /// In fr, this message translates to:
  /// **'Annuler'**
  String get cancel;

  /// No description provided for @create.
  ///
  /// In fr, this message translates to:
  /// **'Créer'**
  String get create;

  /// No description provided for @stickersAdded.
  ///
  /// In fr, this message translates to:
  /// **'{count} sticker(s) ajouté(s) à « {pack} »'**
  String stickersAdded(int count, String pack);

  /// No description provided for @createMySticker.
  ///
  /// In fr, this message translates to:
  /// **'Créer mon sticker'**
  String get createMySticker;

  /// No description provided for @noSticker.
  ///
  /// In fr, this message translates to:
  /// **'Aucun sticker'**
  String get noSticker;

  /// No description provided for @createSticker.
  ///
  /// In fr, this message translates to:
  /// **'Créer un sticker'**
  String get createSticker;

  /// No description provided for @open.
  ///
  /// In fr, this message translates to:
  /// **'Ouvrir'**
  String get open;

  /// No description provided for @add.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter'**
  String get add;

  /// No description provided for @stickerCount.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =0{0 sticker} =1{1 sticker} other{{count} stickers}}'**
  String stickerCount(int count);

  /// No description provided for @stickerCountAnimated.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{1 sticker · animé} other{{count} stickers · animés}}'**
  String stickerCountAnimated(int count);

  /// No description provided for @navStickers.
  ///
  /// In fr, this message translates to:
  /// **'Stickers'**
  String get navStickers;

  /// No description provided for @navSounds.
  ///
  /// In fr, this message translates to:
  /// **'Sons'**
  String get navSounds;

  /// No description provided for @srcGallery.
  ///
  /// In fr, this message translates to:
  /// **'Galerie'**
  String get srcGallery;

  /// No description provided for @srcVideo.
  ///
  /// In fr, this message translates to:
  /// **'Vidéo'**
  String get srcVideo;

  /// No description provided for @srcCamera.
  ///
  /// In fr, this message translates to:
  /// **'Caméra'**
  String get srcCamera;

  /// No description provided for @srcText.
  ///
  /// In fr, this message translates to:
  /// **'Texte'**
  String get srcText;

  /// No description provided for @srcMany.
  ///
  /// In fr, this message translates to:
  /// **'Plusieurs'**
  String get srcMany;

  /// No description provided for @next.
  ///
  /// In fr, this message translates to:
  /// **'Suivant'**
  String get next;

  /// No description provided for @yourTurn.
  ///
  /// In fr, this message translates to:
  /// **'À toi'**
  String get yourTurn;

  /// No description provided for @videoAndroidOnly.
  ///
  /// In fr, this message translates to:
  /// **'La vidéo n’est pas disponible sur ce téléphone.'**
  String get videoAndroidOnly;

  /// No description provided for @cannotOpenFileWith.
  ///
  /// In fr, this message translates to:
  /// **'Impossible d’ouvrir ce fichier : {error}'**
  String cannotOpenFileWith(String error);

  /// No description provided for @cannotOpenFile.
  ///
  /// In fr, this message translates to:
  /// **'Impossible d’ouvrir ce fichier.'**
  String get cannotOpenFile;

  /// No description provided for @scCreateTitle.
  ///
  /// In fr, this message translates to:
  /// **'Ton premier sticker'**
  String get scCreateTitle;

  /// No description provided for @scCreateBody.
  ///
  /// In fr, this message translates to:
  /// **'Tout commence ici. Touche + pour le créer maintenant.'**
  String get scCreateBody;

  /// No description provided for @scStickersTitle.
  ///
  /// In fr, this message translates to:
  /// **'Tes packs'**
  String get scStickersTitle;

  /// No description provided for @scStickersBody.
  ///
  /// In fr, this message translates to:
  /// **'Tes stickers sont rangés ici, prêts pour WhatsApp.'**
  String get scStickersBody;

  /// No description provided for @scSoundsTitle.
  ///
  /// In fr, this message translates to:
  /// **'Sons'**
  String get scSoundsTitle;

  /// No description provided for @scSoundsBody.
  ///
  /// In fr, this message translates to:
  /// **'Ta voix ou un bruitage : tes stickers parlent dans WhatsApp.'**
  String get scSoundsBody;

  /// No description provided for @scGalleryTitle.
  ///
  /// In fr, this message translates to:
  /// **'Galerie'**
  String get scGalleryTitle;

  /// No description provided for @scGalleryBody.
  ///
  /// In fr, this message translates to:
  /// **'Une photo de ton téléphone. Le fond s’enlève tout seul.'**
  String get scGalleryBody;

  /// No description provided for @scVideoTitle.
  ///
  /// In fr, this message translates to:
  /// **'Vidéo'**
  String get scVideoTitle;

  /// No description provided for @scVideoBody.
  ///
  /// In fr, this message translates to:
  /// **'Choisis un passage : il devient un sticker animé, avec le son.'**
  String get scVideoBody;

  /// No description provided for @scTextTitle.
  ///
  /// In fr, this message translates to:
  /// **'Texte'**
  String get scTextTitle;

  /// No description provided for @scTextBody.
  ///
  /// In fr, this message translates to:
  /// **'Quelques mots suffisent pour un sticker.'**
  String get scTextBody;

  /// No description provided for @scCameraTitle.
  ///
  /// In fr, this message translates to:
  /// **'Caméra'**
  String get scCameraTitle;

  /// No description provided for @scCameraBody.
  ///
  /// In fr, this message translates to:
  /// **'Prends une photo et transforme-la tout de suite.'**
  String get scCameraBody;

  /// No description provided for @scEditorImageTitle.
  ///
  /// In fr, this message translates to:
  /// **'Image'**
  String get scEditorImageTitle;

  /// No description provided for @scEditorImageBody.
  ///
  /// In fr, this message translates to:
  /// **'Détoure, gomme, recadre ou change le fond.'**
  String get scEditorImageBody;

  /// No description provided for @scEditorImageBodyNoCutout.
  ///
  /// In fr, this message translates to:
  /// **'Gomme, recadre ou change le fond.'**
  String get scEditorImageBodyNoCutout;

  /// No description provided for @scEditorTextTitle.
  ///
  /// In fr, this message translates to:
  /// **'Texte'**
  String get scEditorTextTitle;

  /// No description provided for @scEditorTextBody.
  ///
  /// In fr, this message translates to:
  /// **'Ajoute une phrase, puis choisis la police et la couleur.'**
  String get scEditorTextBody;

  /// No description provided for @scEditorSoundTitle.
  ///
  /// In fr, this message translates to:
  /// **'Son'**
  String get scEditorSoundTitle;

  /// No description provided for @scEditorSoundBody.
  ///
  /// In fr, this message translates to:
  /// **'Ajoute ta voix, un son ou un bruitage à ton sticker.'**
  String get scEditorSoundBody;

  /// No description provided for @scEditorSaveTitle.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter'**
  String get scEditorSaveTitle;

  /// No description provided for @scEditorSaveBody.
  ///
  /// In fr, this message translates to:
  /// **'Quand ça te plaît, ajoute le sticker à ton pack.'**
  String get scEditorSaveBody;

  /// No description provided for @scPackAddTitle.
  ///
  /// In fr, this message translates to:
  /// **'Encore des stickers'**
  String get scPackAddTitle;

  /// No description provided for @scPackAddBody.
  ///
  /// In fr, this message translates to:
  /// **'WhatsApp demande au moins 3 stickers par pack.'**
  String get scPackAddBody;

  /// No description provided for @scPackWhatsAppTitle.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter à WhatsApp'**
  String get scPackWhatsAppTitle;

  /// No description provided for @scPackWhatsAppBody.
  ///
  /// In fr, this message translates to:
  /// **'Envoie ton pack dans WhatsApp. Les sons suivent si WhatsApp est à jour.'**
  String get scPackWhatsAppBody;

  /// No description provided for @scSoundsSegmentsTitle.
  ///
  /// In fr, this message translates to:
  /// **'Mes sons et bruitages'**
  String get scSoundsSegmentsTitle;

  /// No description provided for @scSoundsSegmentsBody.
  ///
  /// In fr, this message translates to:
  /// **'Tes enregistrements, et des bruitages prêts à l’emploi.'**
  String get scSoundsSegmentsBody;

  /// No description provided for @scSoundsRecorderTitle.
  ///
  /// In fr, this message translates to:
  /// **'Enregistrer'**
  String get scSoundsRecorderTitle;

  /// No description provided for @scSoundsRecorderBody.
  ///
  /// In fr, this message translates to:
  /// **'Enregistre ta voix, importe un son ou celui d’une vidéo, puis crée un sticker avec.'**
  String get scSoundsRecorderBody;

  /// No description provided for @linkVideoGeneric.
  ///
  /// In fr, this message translates to:
  /// **'Vidéo d’un lien'**
  String get linkVideoGeneric;

  /// No description provided for @linkVideoFrom.
  ///
  /// In fr, this message translates to:
  /// **'Vidéo {source}'**
  String linkVideoFrom(String source);

  /// No description provided for @linkSaveFirst.
  ///
  /// In fr, this message translates to:
  /// **'Enregistre d’abord la vidéo sur ton téléphone.'**
  String get linkSaveFirst;

  /// No description provided for @linkAppGeneric.
  ///
  /// In fr, this message translates to:
  /// **'l’appli'**
  String get linkAppGeneric;

  /// No description provided for @linkSaveTikTok.
  ///
  /// In fr, this message translates to:
  /// **'Partager, puis Enregistrer la vidéo'**
  String get linkSaveTikTok;

  /// No description provided for @linkSaveOther.
  ///
  /// In fr, this message translates to:
  /// **'enregistre la vidéo'**
  String get linkSaveOther;

  /// No description provided for @linkStep1.
  ///
  /// In fr, this message translates to:
  /// **'Dans {app} : {save}'**
  String linkStep1(String app, String save);

  /// No description provided for @linkStep2.
  ///
  /// In fr, this message translates to:
  /// **'Reviens ici : la galerie s’ouvre'**
  String get linkStep2;

  /// No description provided for @back.
  ///
  /// In fr, this message translates to:
  /// **'Retour'**
  String get back;

  /// No description provided for @backTo.
  ///
  /// In fr, this message translates to:
  /// **'Retour à {source}'**
  String backTo(String source);

  /// No description provided for @alreadySaved.
  ///
  /// In fr, this message translates to:
  /// **'Déjà enregistrée'**
  String get alreadySaved;

  /// No description provided for @emojiCatEmotions.
  ///
  /// In fr, this message translates to:
  /// **'Émotions'**
  String get emojiCatEmotions;

  /// No description provided for @emojiCatLove.
  ///
  /// In fr, this message translates to:
  /// **'Amour'**
  String get emojiCatLove;

  /// No description provided for @emojiCatGestures.
  ///
  /// In fr, this message translates to:
  /// **'Gestes'**
  String get emojiCatGestures;

  /// No description provided for @emojiCatParty.
  ///
  /// In fr, this message translates to:
  /// **'Fête'**
  String get emojiCatParty;

  /// No description provided for @emojiCatAnimals.
  ///
  /// In fr, this message translates to:
  /// **'Animaux'**
  String get emojiCatAnimals;

  /// No description provided for @emojiCatFood.
  ///
  /// In fr, this message translates to:
  /// **'Food'**
  String get emojiCatFood;

  /// No description provided for @emojiCatMisc.
  ///
  /// In fr, this message translates to:
  /// **'Divers'**
  String get emojiCatMisc;

  /// No description provided for @stickerEmojis.
  ///
  /// In fr, this message translates to:
  /// **'Emojis du sticker'**
  String get stickerEmojis;

  /// No description provided for @emojiHint.
  ///
  /// In fr, this message translates to:
  /// **'WhatsApp propose ton sticker quand tu tapes ces emojis.'**
  String get emojiHint;

  /// No description provided for @confirm.
  ///
  /// In fr, this message translates to:
  /// **'Valider'**
  String get confirm;

  /// No description provided for @videoUnreadable.
  ///
  /// In fr, this message translates to:
  /// **'Impossible de lire cette vidéo.'**
  String get videoUnreadable;

  /// No description provided for @cutFailed.
  ///
  /// In fr, this message translates to:
  /// **'Découpe impossible : {error}'**
  String cutFailed(String error);

  /// No description provided for @close.
  ///
  /// In fr, this message translates to:
  /// **'Fermer'**
  String get close;

  /// No description provided for @cut.
  ///
  /// In fr, this message translates to:
  /// **'Couper'**
  String get cut;

  /// No description provided for @done.
  ///
  /// In fr, this message translates to:
  /// **'Terminé'**
  String get done;

  /// No description provided for @pause.
  ///
  /// In fr, this message translates to:
  /// **'Pause'**
  String get pause;

  /// No description provided for @play.
  ///
  /// In fr, this message translates to:
  /// **'Lire'**
  String get play;

  /// No description provided for @trimStart.
  ///
  /// In fr, this message translates to:
  /// **'Début'**
  String get trimStart;

  /// No description provided for @trimEnd.
  ///
  /// In fr, this message translates to:
  /// **'Fin'**
  String get trimEnd;

  /// No description provided for @trimHint.
  ///
  /// In fr, this message translates to:
  /// **'Appui long sur un bord : réglage fin'**
  String get trimHint;

  /// No description provided for @noColor.
  ///
  /// In fr, this message translates to:
  /// **'Aucune couleur'**
  String get noColor;

  /// No description provided for @color.
  ///
  /// In fr, this message translates to:
  /// **'Couleur'**
  String get color;

  /// No description provided for @sounds.
  ///
  /// In fr, this message translates to:
  /// **'Sons'**
  String get sounds;

  /// No description provided for @skipAll.
  ///
  /// In fr, this message translates to:
  /// **'Passer tout'**
  String get skipAll;

  /// No description provided for @use.
  ///
  /// In fr, this message translates to:
  /// **'Utiliser'**
  String get use;

  /// No description provided for @allowMic.
  ///
  /// In fr, this message translates to:
  /// **'Autorise le micro pour enregistrer.'**
  String get allowMic;

  /// No description provided for @recordFailed.
  ///
  /// In fr, this message translates to:
  /// **'Enregistrement impossible : {error}'**
  String recordFailed(String error);

  /// No description provided for @soundUnreadable.
  ///
  /// In fr, this message translates to:
  /// **'Ce son est illisible sur cet appareil.'**
  String get soundUnreadable;

  /// No description provided for @whatsNew.
  ///
  /// In fr, this message translates to:
  /// **'Quoi de neuf'**
  String get whatsNew;

  /// No description provided for @newsVideoSoundTitle.
  ///
  /// In fr, this message translates to:
  /// **'Le son de tes vidéos'**
  String get newsVideoSoundTitle;

  /// No description provided for @newsVideoSoundBody.
  ///
  /// In fr, this message translates to:
  /// **'Dans Sons, touche Importer puis Vidéo. Stikio garde juste le son, prêt pour un sticker.'**
  String get newsVideoSoundBody;

  /// No description provided for @tryIt.
  ///
  /// In fr, this message translates to:
  /// **'Essayer'**
  String get tryIt;

  /// No description provided for @videoWithoutSound.
  ///
  /// In fr, this message translates to:
  /// **'Cette vidéo n’a pas de son.'**
  String get videoWithoutSound;

  /// No description provided for @soundImporting.
  ///
  /// In fr, this message translates to:
  /// **'Import du son…'**
  String get soundImporting;

  /// No description provided for @soundImported.
  ///
  /// In fr, this message translates to:
  /// **'Son importé'**
  String get soundImported;

  /// No description provided for @soundLoading.
  ///
  /// In fr, this message translates to:
  /// **'Chargement du son…'**
  String get soundLoading;

  /// No description provided for @soundKeptNote.
  ///
  /// In fr, this message translates to:
  /// **'Gardé dans Mes sons'**
  String get soundKeptNote;

  /// No description provided for @soundKeepFailed.
  ///
  /// In fr, this message translates to:
  /// **'Impossible de garder ce son : {error}'**
  String soundKeepFailed(String error);

  /// No description provided for @rename.
  ///
  /// In fr, this message translates to:
  /// **'Renommer'**
  String get rename;

  /// No description provided for @ok.
  ///
  /// In fr, this message translates to:
  /// **'OK'**
  String get ok;

  /// No description provided for @deleteNamed.
  ///
  /// In fr, this message translates to:
  /// **'Supprimer « {name} » ?'**
  String deleteNamed(String name);

  /// No description provided for @deleteSoundNote.
  ///
  /// In fr, this message translates to:
  /// **'Les stickers qui l’utilisent gardent leur son.'**
  String get deleteSoundNote;

  /// No description provided for @delete.
  ///
  /// In fr, this message translates to:
  /// **'Supprimer'**
  String get delete;

  /// No description provided for @tabMySounds.
  ///
  /// In fr, this message translates to:
  /// **'Mes sons'**
  String get tabMySounds;

  /// No description provided for @tabEffects.
  ///
  /// In fr, this message translates to:
  /// **'Bruitages'**
  String get tabEffects;

  /// No description provided for @gotIt.
  ///
  /// In fr, this message translates to:
  /// **'Compris'**
  String get gotIt;

  /// No description provided for @record.
  ///
  /// In fr, this message translates to:
  /// **'Enregistrer'**
  String get record;

  /// No description provided for @import.
  ///
  /// In fr, this message translates to:
  /// **'Importer'**
  String get import;

  /// No description provided for @noSound.
  ///
  /// In fr, this message translates to:
  /// **'Aucun son'**
  String get noSound;

  /// No description provided for @more.
  ///
  /// In fr, this message translates to:
  /// **'Plus'**
  String get more;

  /// No description provided for @stop.
  ///
  /// In fr, this message translates to:
  /// **'Arrêter'**
  String get stop;

  /// No description provided for @listen.
  ///
  /// In fr, this message translates to:
  /// **'Écouter'**
  String get listen;

  /// No description provided for @ssYourStickerHasSound.
  ///
  /// In fr, this message translates to:
  /// **'Ton sticker a du son'**
  String get ssYourStickerHasSound;

  /// No description provided for @ssWhatsappMutes.
  ///
  /// In fr, this message translates to:
  /// **'Ton WhatsApp coupe le son des packs. La version sonore le garde.'**
  String get ssWhatsappMutes;

  /// No description provided for @ssCreateSoundVersion.
  ///
  /// In fr, this message translates to:
  /// **'Créer la version sonore'**
  String get ssCreateSoundVersion;

  /// No description provided for @later.
  ///
  /// In fr, this message translates to:
  /// **'Plus tard'**
  String get later;

  /// No description provided for @ssAndroidOnly.
  ///
  /// In fr, this message translates to:
  /// **'Les stickers sonores ne sont pas disponibles sur ce téléphone.'**
  String get ssAndroidOnly;

  /// No description provided for @ssAddSoundFirst.
  ///
  /// In fr, this message translates to:
  /// **'Ajoute d’abord un son : Modifier › Son.'**
  String get ssAddSoundFirst;

  /// No description provided for @ssNoWhatsapp.
  ///
  /// In fr, this message translates to:
  /// **'WhatsApp n’est pas installé sur cet appareil.'**
  String get ssNoWhatsapp;

  /// No description provided for @ssSendWith.
  ///
  /// In fr, this message translates to:
  /// **'Envoyer avec…'**
  String get ssSendWith;

  /// No description provided for @ssCreateIn.
  ///
  /// In fr, this message translates to:
  /// **'Créer le sticker dans…'**
  String get ssCreateIn;

  /// No description provided for @ssPreparing.
  ///
  /// In fr, this message translates to:
  /// **'Préparation du sticker sonore…'**
  String get ssPreparing;

  /// No description provided for @ssVideoFailed.
  ///
  /// In fr, this message translates to:
  /// **'Impossible de préparer la vidéo : {error}'**
  String ssVideoFailed(String error);

  /// No description provided for @ssCantOpen.
  ///
  /// In fr, this message translates to:
  /// **'Impossible d’ouvrir {app}.'**
  String ssCantOpen(String app);

  /// No description provided for @ssAllowFiles.
  ///
  /// In fr, this message translates to:
  /// **'Autorise l’accès aux fichiers, puis touche à nouveau « Créer dans WhatsApp ».'**
  String get ssAllowFiles;

  /// No description provided for @ssSaveFailed.
  ///
  /// In fr, this message translates to:
  /// **'Impossible d’enregistrer la vidéo dans la galerie.'**
  String get ssSaveFailed;

  /// No description provided for @ssVideoReady.
  ///
  /// In fr, this message translates to:
  /// **'Vidéo sonore prête ({secs} s)'**
  String ssVideoReady(String secs);

  /// No description provided for @ssInGallery.
  ///
  /// In fr, this message translates to:
  /// **'Dans ta galerie (Films › Stikio). Dans {app} :'**
  String ssInGallery(String app);

  /// No description provided for @ssStep1Title.
  ///
  /// In fr, this message translates to:
  /// **'Créer un sticker'**
  String get ssStep1Title;

  /// No description provided for @ssStep1Body.
  ///
  /// In fr, this message translates to:
  /// **'Discussion › Emoji › Stickers › Créer.'**
  String get ssStep1Body;

  /// No description provided for @ssStep2Title.
  ///
  /// In fr, this message translates to:
  /// **'Choisis la vidéo Stikio'**
  String get ssStep2Title;

  /// No description provided for @ssStep2Long.
  ///
  /// In fr, this message translates to:
  /// **'La 1re des « Récents ». Garde le bon passage (5 s), puis « Terminé ».'**
  String get ssStep2Long;

  /// No description provided for @ssStep2Short.
  ///
  /// In fr, this message translates to:
  /// **'La 1re des « Récents », puis « Terminé ».'**
  String get ssStep2Short;

  /// No description provided for @ssStep3Title.
  ///
  /// In fr, this message translates to:
  /// **'Active le son'**
  String get ssStep3Title;

  /// No description provided for @ssStep3Body.
  ///
  /// In fr, this message translates to:
  /// **'Touche l’onde sonore (elle devient verte), puis ajoute.'**
  String get ssStep3Body;

  /// No description provided for @ssNoWave.
  ///
  /// In fr, this message translates to:
  /// **'Pas d’onde sonore ? WhatsApp l’active compte par compte. Envoie-le alors en vidéo.'**
  String get ssNoWave;

  /// No description provided for @ssOpenApp.
  ///
  /// In fr, this message translates to:
  /// **'Ouvrir {app}'**
  String ssOpenApp(String app);

  /// No description provided for @ssSendAsVideoInstead.
  ///
  /// In fr, this message translates to:
  /// **'Envoyer plutôt en vidéo'**
  String get ssSendAsVideoInstead;

  /// No description provided for @ssSoundVersion.
  ///
  /// In fr, this message translates to:
  /// **'Version sonore'**
  String get ssSoundVersion;

  /// No description provided for @ssBackground.
  ///
  /// In fr, this message translates to:
  /// **'FOND'**
  String get ssBackground;

  /// No description provided for @ssCreateInWhatsApp.
  ///
  /// In fr, this message translates to:
  /// **'Créer dans WhatsApp'**
  String get ssCreateInWhatsApp;

  /// No description provided for @ssSendAsVideo.
  ///
  /// In fr, this message translates to:
  /// **'Envoyer en vidéo'**
  String get ssSendAsVideo;

  /// No description provided for @cropNeed3.
  ///
  /// In fr, this message translates to:
  /// **'Pose au moins 3 coins sur l’image.'**
  String get cropNeed3;

  /// No description provided for @cropCircleHint.
  ///
  /// In fr, this message translates to:
  /// **'Déplace le cercle et tire un coin pour l’agrandir.'**
  String get cropCircleHint;

  /// No description provided for @cropPolyStart.
  ///
  /// In fr, this message translates to:
  /// **'Touche l’image pour poser les coins ({count}/3 min).'**
  String cropPolyStart(int count);

  /// No description provided for @cropPolyAdjust.
  ///
  /// In fr, this message translates to:
  /// **'{count} coins · glisse un point pour l’ajuster.'**
  String cropPolyAdjust(int count);

  /// No description provided for @undo.
  ///
  /// In fr, this message translates to:
  /// **'Annuler'**
  String get undo;

  /// No description provided for @clear.
  ///
  /// In fr, this message translates to:
  /// **'Effacer'**
  String get clear;

  /// No description provided for @cropFree.
  ///
  /// In fr, this message translates to:
  /// **'Libre'**
  String get cropFree;

  /// No description provided for @cropSquare.
  ///
  /// In fr, this message translates to:
  /// **'1:1 Carré'**
  String get cropSquare;

  /// No description provided for @cropLassoHint.
  ///
  /// In fr, this message translates to:
  /// **'Entoure au doigt la zone à découper aux ciseaux.'**
  String get cropLassoHint;

  /// No description provided for @restart.
  ///
  /// In fr, this message translates to:
  /// **'Recommencer'**
  String get restart;

  /// No description provided for @cropTitle.
  ///
  /// In fr, this message translates to:
  /// **'Rogner & Découper'**
  String get cropTitle;

  /// No description provided for @cropCrop.
  ///
  /// In fr, this message translates to:
  /// **'Rogner'**
  String get cropCrop;

  /// No description provided for @cropCircle.
  ///
  /// In fr, this message translates to:
  /// **'Cercle'**
  String get cropCircle;

  /// No description provided for @cropPolygon.
  ///
  /// In fr, this message translates to:
  /// **'Polygone'**
  String get cropPolygon;

  /// No description provided for @cropScissors.
  ///
  /// In fr, this message translates to:
  /// **'Ciseaux'**
  String get cropScissors;

  /// No description provided for @cropCutting.
  ///
  /// In fr, this message translates to:
  /// **'Découpage…'**
  String get cropCutting;

  /// No description provided for @cropApply.
  ///
  /// In fr, this message translates to:
  /// **'Appliquer la découpe'**
  String get cropApply;

  /// No description provided for @waAndroidOnlyAdd.
  ///
  /// In fr, this message translates to:
  /// **'L’ajout direct à WhatsApp n’est pas disponible sur ce téléphone.'**
  String get waAndroidOnlyAdd;

  /// No description provided for @waAlreadyIn.
  ///
  /// In fr, this message translates to:
  /// **'Pack déjà dans WhatsApp. Tes modifications y sont synchronisées automatiquement.'**
  String get waAlreadyIn;

  /// No description provided for @waRefusedWord.
  ///
  /// In fr, this message translates to:
  /// **'refusé'**
  String get waRefusedWord;

  /// No description provided for @waCancelledWord.
  ///
  /// In fr, this message translates to:
  /// **'annulé'**
  String get waCancelledWord;

  /// No description provided for @waTargetOutcome.
  ///
  /// In fr, this message translates to:
  /// **'{message} {app} : {outcome}.'**
  String waTargetOutcome(String message, String app, String outcome);

  /// No description provided for @waRefusedPack.
  ///
  /// In fr, this message translates to:
  /// **'WhatsApp a refusé le pack : {error}'**
  String waRefusedPack(String error);

  /// No description provided for @waCancelledOrRefused.
  ///
  /// In fr, this message translates to:
  /// **'Ajout annulé ou refusé. Si tu n’as rien annulé, WhatsApp veut sans doute {min} stickers ({count} ici).'**
  String waCancelledOrRefused(int min, int count);

  /// No description provided for @waAddCancelled.
  ///
  /// In fr, this message translates to:
  /// **'Ajout annulé.'**
  String get waAddCancelled;

  /// No description provided for @and.
  ///
  /// In fr, this message translates to:
  /// **' et '**
  String get and;

  /// No description provided for @waWhere.
  ///
  /// In fr, this message translates to:
  /// **'« {pack} » est dans {apps}'**
  String waWhere(String pack, String apps);

  /// No description provided for @waWhereTip.
  ///
  /// In fr, this message translates to:
  /// **'{where} ! Discussion → Emoji → Stickers.'**
  String waWhereTip(String where);

  /// No description provided for @waNoSound.
  ///
  /// In fr, this message translates to:
  /// **'{where}, sans le son.'**
  String waNoSound(String where);

  /// No description provided for @waWithSound.
  ///
  /// In fr, this message translates to:
  /// **'{where}, avec le son.'**
  String waWithSound(String where);

  /// No description provided for @waSoundRefusedVersion.
  ///
  /// In fr, this message translates to:
  /// **'cette version le refuse encore'**
  String get waSoundRefusedVersion;

  /// No description provided for @waUpdateApp.
  ///
  /// In fr, this message translates to:
  /// **'mets {app} à jour'**
  String waUpdateApp(String app);

  /// No description provided for @waNoSoundWhy.
  ///
  /// In fr, this message translates to:
  /// **'{where}, sans le son : {why}.'**
  String waNoSoundWhy(String where, String why);

  /// No description provided for @waUpdateThem.
  ///
  /// In fr, this message translates to:
  /// **'mets-les à jour'**
  String get waUpdateThem;

  /// No description provided for @waNotAcceptedYet.
  ///
  /// In fr, this message translates to:
  /// **'pas encore accepté'**
  String get waNotAcceptedYet;

  /// No description provided for @waSoundMixed.
  ///
  /// In fr, this message translates to:
  /// **'{where}. Son : {loud} oui, {quiet} non ({why}).'**
  String waSoundMixed(String where, String loud, String quiet, String why);

  /// No description provided for @waSavedAlready.
  ///
  /// In fr, this message translates to:
  /// **'Enregistré. Déjà dans {where}.'**
  String waSavedAlready(String where);

  /// No description provided for @saved.
  ///
  /// In fr, this message translates to:
  /// **'Enregistré'**
  String get saved;

  /// No description provided for @openEllipsis.
  ///
  /// In fr, this message translates to:
  /// **'Ouvrir…'**
  String get openEllipsis;

  /// No description provided for @waSendAndroidOnly.
  ///
  /// In fr, this message translates to:
  /// **'L’envoi vers WhatsApp n’est pas disponible sur ce téléphone.'**
  String get waSendAndroidOnly;

  /// No description provided for @waReadyIn.
  ///
  /// In fr, this message translates to:
  /// **'Prêt dans {app}'**
  String waReadyIn(String app);

  /// No description provided for @waReadyPath.
  ///
  /// In fr, this message translates to:
  /// **'Discussion → Emoji → Stickers → « {pack} ».'**
  String waReadyPath(String pack);

  /// No description provided for @icon.
  ///
  /// In fr, this message translates to:
  /// **'icône'**
  String get icon;

  /// No description provided for @waAddPackTo.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter le pack à…'**
  String get waAddPackTo;

  /// No description provided for @waBoth.
  ///
  /// In fr, this message translates to:
  /// **'Les deux : tu confirmes dans chaque WhatsApp.'**
  String get waBoth;

  /// No description provided for @both.
  ///
  /// In fr, this message translates to:
  /// **'Les deux'**
  String get both;

  /// No description provided for @waPackCompliant.
  ///
  /// In fr, this message translates to:
  /// **'Pack conforme à WhatsApp'**
  String get waPackCompliant;

  /// No description provided for @waPointsToFix.
  ///
  /// In fr, this message translates to:
  /// **'{count} point(s) à corriger'**
  String waPointsToFix(int count);

  /// No description provided for @waAllRulesOk.
  ///
  /// In fr, this message translates to:
  /// **'Toutes les règles WhatsApp sont respectées (taille, format, icône, emojis, sons).'**
  String get waAllRulesOk;

  /// No description provided for @waWouldRefuse.
  ///
  /// In fr, this message translates to:
  /// **'WhatsApp refuserait le pack en l’état. Corrige ces points puis réessaie.'**
  String get waWouldRefuse;

  /// No description provided for @packFullMax.
  ///
  /// In fr, this message translates to:
  /// **'Pack plein : {max} stickers maximum.'**
  String packFullMax(int max);

  /// No description provided for @packFull.
  ///
  /// In fr, this message translates to:
  /// **'Pack plein.'**
  String get packFull;

  /// No description provided for @batchAdded.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{1 sticker ajouté} other{{count} stickers ajoutés}}'**
  String batchAdded(int count);

  /// No description provided for @batchNoCutout.
  ///
  /// In fr, this message translates to:
  /// **'{count} sans détourage'**
  String batchNoCutout(int count);

  /// No description provided for @batchExtra.
  ///
  /// In fr, this message translates to:
  /// **'{count} en trop'**
  String batchExtra(int count);

  /// No description provided for @batchFailed.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{1 échec} other{{count} échecs}}'**
  String batchFailed(int count);

  /// No description provided for @whichSticker.
  ///
  /// In fr, this message translates to:
  /// **'Quel sticker ?'**
  String get whichSticker;

  /// No description provided for @renamePack.
  ///
  /// In fr, this message translates to:
  /// **'Renommer le pack'**
  String get renamePack;

  /// No description provided for @name.
  ///
  /// In fr, this message translates to:
  /// **'Nom'**
  String get name;

  /// No description provided for @save.
  ///
  /// In fr, this message translates to:
  /// **'Enregistrer'**
  String get save;

  /// No description provided for @deletePackNamed.
  ///
  /// In fr, this message translates to:
  /// **'Supprimer « {name} » ?'**
  String deletePackNamed(String name);

  /// No description provided for @deletePackDetail.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =0{0 sticker} =1{1 sticker} other{{count} stickers}}'**
  String deletePackDetail(int count);

  /// No description provided for @deletePackDetailWa.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =0{0 sticker} =1{1 sticker} other{{count} stickers}}, ici et dans WhatsApp.'**
  String deletePackDetailWa(int count);

  /// No description provided for @stickerAnimated.
  ///
  /// In fr, this message translates to:
  /// **'Sticker animé'**
  String get stickerAnimated;

  /// No description provided for @sticker.
  ///
  /// In fr, this message translates to:
  /// **'Sticker'**
  String get sticker;

  /// No description provided for @trayUpdated.
  ///
  /// In fr, this message translates to:
  /// **'Icône du pack mise à jour'**
  String get trayUpdated;

  /// No description provided for @duplicated.
  ///
  /// In fr, this message translates to:
  /// **'Dupliqué'**
  String get duplicated;

  /// No description provided for @deleteThisSticker.
  ///
  /// In fr, this message translates to:
  /// **'Supprimer ce sticker ?'**
  String get deleteThisSticker;

  /// No description provided for @stickerDeleted.
  ///
  /// In fr, this message translates to:
  /// **'Sticker supprimé'**
  String get stickerDeleted;

  /// No description provided for @moveTo.
  ///
  /// In fr, this message translates to:
  /// **'Déplacer vers…'**
  String get moveTo;

  /// No description provided for @copyTo.
  ///
  /// In fr, this message translates to:
  /// **'Copier vers…'**
  String get copyTo;

  /// No description provided for @movedTo.
  ///
  /// In fr, this message translates to:
  /// **'Déplacé vers « {name} »'**
  String movedTo(String name);

  /// No description provided for @copiedTo.
  ///
  /// In fr, this message translates to:
  /// **'Copié vers « {name} »'**
  String copiedTo(String name);

  /// No description provided for @packIsFull.
  ///
  /// In fr, this message translates to:
  /// **'« {name} » est plein.'**
  String packIsFull(String name);

  /// No description provided for @full.
  ///
  /// In fr, this message translates to:
  /// **'Plein'**
  String get full;

  /// No description provided for @reorderHint.
  ///
  /// In fr, this message translates to:
  /// **'Maintiens un sticker, puis glisse-le.'**
  String get reorderHint;

  /// No description provided for @soundRefusedBy.
  ///
  /// In fr, this message translates to:
  /// **'Son refusé par {app}'**
  String soundRefusedBy(String app);

  /// No description provided for @soundVersion.
  ///
  /// In fr, this message translates to:
  /// **'Version sonore'**
  String get soundVersion;

  /// No description provided for @soundMutedOld.
  ///
  /// In fr, this message translates to:
  /// **'Son coupé : {app} trop ancien'**
  String soundMutedOld(String app);

  /// No description provided for @update.
  ///
  /// In fr, this message translates to:
  /// **'Mettre à jour'**
  String get update;

  /// No description provided for @headerAnimated.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{1 sticker · animé} other{{count} stickers · animés}}'**
  String headerAnimated(int count);

  /// No description provided for @headerFullSuffix.
  ///
  /// In fr, this message translates to:
  /// **' · plein'**
  String get headerFullSuffix;

  /// No description provided for @backTip.
  ///
  /// In fr, this message translates to:
  /// **'Retour'**
  String get backTip;

  /// No description provided for @finishReorder.
  ///
  /// In fr, this message translates to:
  /// **'Terminer le tri'**
  String get finishReorder;

  /// No description provided for @reorder.
  ///
  /// In fr, this message translates to:
  /// **'Réorganiser'**
  String get reorder;

  /// No description provided for @addToApp.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter à {app}'**
  String addToApp(String app);

  /// No description provided for @shareImages.
  ///
  /// In fr, this message translates to:
  /// **'Partager les images'**
  String get shareImages;

  /// No description provided for @checkForWhatsApp.
  ///
  /// In fr, this message translates to:
  /// **'Vérifier pour WhatsApp'**
  String get checkForWhatsApp;

  /// No description provided for @deletePack.
  ///
  /// In fr, this message translates to:
  /// **'Supprimer le pack'**
  String get deletePack;

  /// No description provided for @emptyPack.
  ///
  /// In fr, this message translates to:
  /// **'Pack vide'**
  String get emptyPack;

  /// No description provided for @openPackHint.
  ///
  /// In fr, this message translates to:
  /// **'Ouvre le pack dans WhatsApp, ou ajoute-le à l’autre WhatsApp.'**
  String get openPackHint;

  /// No description provided for @openApp.
  ///
  /// In fr, this message translates to:
  /// **'Ouvrir {app}'**
  String openApp(String app);

  /// No description provided for @addToWhatsApp.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter à WhatsApp'**
  String get addToWhatsApp;

  /// No description provided for @emojisLabel.
  ///
  /// In fr, this message translates to:
  /// **'Emojis {emojis}'**
  String emojisLabel(String emojis);

  /// No description provided for @edit.
  ///
  /// In fr, this message translates to:
  /// **'Modifier'**
  String get edit;

  /// No description provided for @send.
  ///
  /// In fr, this message translates to:
  /// **'Envoyer'**
  String get send;

  /// No description provided for @soundShort.
  ///
  /// In fr, this message translates to:
  /// **'Sonore'**
  String get soundShort;

  /// No description provided for @soundWord.
  ///
  /// In fr, this message translates to:
  /// **'Son'**
  String get soundWord;

  /// No description provided for @share.
  ///
  /// In fr, this message translates to:
  /// **'Partager'**
  String get share;

  /// No description provided for @editSound.
  ///
  /// In fr, this message translates to:
  /// **'Modifier le son'**
  String get editSound;

  /// No description provided for @packIcon.
  ///
  /// In fr, this message translates to:
  /// **'Icône du pack'**
  String get packIcon;

  /// No description provided for @duplicate.
  ///
  /// In fr, this message translates to:
  /// **'Dupliquer'**
  String get duplicate;

  /// No description provided for @stopSound.
  ///
  /// In fr, this message translates to:
  /// **'Arrêter le son'**
  String get stopSound;

  /// No description provided for @severalPhotos.
  ///
  /// In fr, this message translates to:
  /// **'Plusieurs photos'**
  String get severalPhotos;

  /// No description provided for @maxRemaining.
  ///
  /// In fr, this message translates to:
  /// **'{count} max'**
  String maxRemaining(int count);

  /// No description provided for @autoCutout.
  ///
  /// In fr, this message translates to:
  /// **'Détourage automatique'**
  String get autoCutout;

  /// No description provided for @whiteOutline.
  ///
  /// In fr, this message translates to:
  /// **'Contour blanc'**
  String get whiteOutline;

  /// No description provided for @shadow.
  ///
  /// In fr, this message translates to:
  /// **'Ombre'**
  String get shadow;

  /// No description provided for @choosePhotos.
  ///
  /// In fr, this message translates to:
  /// **'Choisir les photos'**
  String get choosePhotos;

  /// No description provided for @creatingStickers.
  ///
  /// In fr, this message translates to:
  /// **'Création des stickers…'**
  String get creatingStickers;

  /// No description provided for @toolImage.
  ///
  /// In fr, this message translates to:
  /// **'Image'**
  String get toolImage;

  /// No description provided for @toolText.
  ///
  /// In fr, this message translates to:
  /// **'Texte'**
  String get toolText;

  /// No description provided for @toolSound.
  ///
  /// In fr, this message translates to:
  /// **'Son'**
  String get toolSound;

  /// No description provided for @toolEmoji.
  ///
  /// In fr, this message translates to:
  /// **'Emoji'**
  String get toolEmoji;

  /// No description provided for @toolDraw.
  ///
  /// In fr, this message translates to:
  /// **'Dessin'**
  String get toolDraw;

  /// No description provided for @toolEffects.
  ///
  /// In fr, this message translates to:
  /// **'Effets'**
  String get toolEffects;

  /// No description provided for @videoSound.
  ///
  /// In fr, this message translates to:
  /// **'Son de la vidéo'**
  String get videoSound;

  /// No description provided for @videoNotFound.
  ///
  /// In fr, this message translates to:
  /// **'Vidéo introuvable : choisis-la à nouveau.'**
  String get videoNotFound;

  /// No description provided for @cannotOpenVideo.
  ///
  /// In fr, this message translates to:
  /// **'Impossible d’ouvrir la vidéo : {error}'**
  String cannotOpenVideo(String error);

  /// No description provided for @cutoutProgress.
  ///
  /// In fr, this message translates to:
  /// **'Détourage…'**
  String get cutoutProgress;

  /// No description provided for @cutoutProgressN.
  ///
  /// In fr, this message translates to:
  /// **'Détourage {i}/{n}'**
  String cutoutProgressN(int i, int n);

  /// No description provided for @cutoutUnavailable.
  ///
  /// In fr, this message translates to:
  /// **'Détourage indisponible sur cet appareil pour l’instant. Essaie « Fond uni » ou la gomme.'**
  String get cutoutUnavailable;

  /// No description provided for @cutoutFailed.
  ///
  /// In fr, this message translates to:
  /// **'Détourage impossible : {error}'**
  String cutoutFailed(String error);

  /// No description provided for @textDefault.
  ///
  /// In fr, this message translates to:
  /// **'TEXTE'**
  String get textDefault;

  /// No description provided for @allowMicShort.
  ///
  /// In fr, this message translates to:
  /// **'Autorise le micro pour enregistrer un son.'**
  String get allowMicShort;

  /// No description provided for @addedToMySounds.
  ///
  /// In fr, this message translates to:
  /// **'« {name} » ajouté à Mes sons'**
  String addedToMySounds(String name);

  /// No description provided for @stickerSound.
  ///
  /// In fr, this message translates to:
  /// **'Son du sticker'**
  String get stickerSound;

  /// No description provided for @soundProcessFailed.
  ///
  /// In fr, this message translates to:
  /// **'Traitement du son impossible : {error}'**
  String soundProcessFailed(String error);

  /// No description provided for @animatedPack.
  ///
  /// In fr, this message translates to:
  /// **'Pack animé'**
  String get animatedPack;

  /// No description provided for @animatedPackBody.
  ///
  /// In fr, this message translates to:
  /// **'WhatsApp ne mélange pas fixes et animés : les {count} sticker(s) fixe(s) de « {pack} » passeront au format animé, sans bouger.'**
  String animatedPackBody(int count, String pack);

  /// No description provided for @createError.
  ///
  /// In fr, this message translates to:
  /// **'Erreur lors de la création : {error}'**
  String createError(String error);

  /// No description provided for @discardSticker.
  ///
  /// In fr, this message translates to:
  /// **'Abandonner ce sticker ?'**
  String get discardSticker;

  /// No description provided for @discardChanges.
  ///
  /// In fr, this message translates to:
  /// **'Abandonner les modifications ?'**
  String get discardChanges;

  /// No description provided for @discard.
  ///
  /// In fr, this message translates to:
  /// **'Abandonner'**
  String get discard;

  /// No description provided for @redo.
  ///
  /// In fr, this message translates to:
  /// **'Rétablir'**
  String get redo;

  /// No description provided for @add2.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter'**
  String get add2;

  /// No description provided for @toolCut.
  ///
  /// In fr, this message translates to:
  /// **'Couper'**
  String get toolCut;

  /// No description provided for @toolCutout.
  ///
  /// In fr, this message translates to:
  /// **'Détourer'**
  String get toolCutout;

  /// No description provided for @toolEraser.
  ///
  /// In fr, this message translates to:
  /// **'Gomme'**
  String get toolEraser;

  /// No description provided for @toolRestore.
  ///
  /// In fr, this message translates to:
  /// **'Restaurer'**
  String get toolRestore;

  /// No description provided for @toolSolid.
  ///
  /// In fr, this message translates to:
  /// **'Fond uni'**
  String get toolSolid;

  /// No description provided for @toolCrop.
  ///
  /// In fr, this message translates to:
  /// **'Recadrer'**
  String get toolCrop;

  /// No description provided for @toolRotate.
  ///
  /// In fr, this message translates to:
  /// **'Pivoter'**
  String get toolRotate;

  /// No description provided for @toolMirror.
  ///
  /// In fr, this message translates to:
  /// **'Miroir'**
  String get toolMirror;

  /// No description provided for @toolCenter.
  ///
  /// In fr, this message translates to:
  /// **'Centrer'**
  String get toolCenter;

  /// No description provided for @toolReplace.
  ///
  /// In fr, this message translates to:
  /// **'Remplacer'**
  String get toolReplace;

  /// No description provided for @brushSize.
  ///
  /// In fr, this message translates to:
  /// **'Taille du pinceau'**
  String get brushSize;

  /// No description provided for @bgTolerance.
  ///
  /// In fr, this message translates to:
  /// **'Tolérance du fond'**
  String get bgTolerance;

  /// No description provided for @yourText.
  ///
  /// In fr, this message translates to:
  /// **'Ton texte'**
  String get yourText;

  /// No description provided for @newText.
  ///
  /// In fr, this message translates to:
  /// **'Nouveau texte'**
  String get newText;

  /// No description provided for @deleteThisText.
  ///
  /// In fr, this message translates to:
  /// **'Supprimer ce texte'**
  String get deleteThisText;

  /// No description provided for @tabFont.
  ///
  /// In fr, this message translates to:
  /// **'Police'**
  String get tabFont;

  /// No description provided for @tabStyle.
  ///
  /// In fr, this message translates to:
  /// **'Style'**
  String get tabStyle;

  /// No description provided for @tabColor.
  ///
  /// In fr, this message translates to:
  /// **'Couleur'**
  String get tabColor;

  /// No description provided for @tabSize.
  ///
  /// In fr, this message translates to:
  /// **'Taille'**
  String get tabSize;

  /// No description provided for @textSize.
  ///
  /// In fr, this message translates to:
  /// **'Taille du texte'**
  String get textSize;

  /// No description provided for @textAngle.
  ///
  /// In fr, this message translates to:
  /// **'Angle du texte'**
  String get textAngle;

  /// No description provided for @accentBackground.
  ///
  /// In fr, this message translates to:
  /// **'Fond'**
  String get accentBackground;

  /// No description provided for @accentShadow.
  ///
  /// In fr, this message translates to:
  /// **'Ombre'**
  String get accentShadow;

  /// No description provided for @accentOutline.
  ///
  /// In fr, this message translates to:
  /// **'Contour'**
  String get accentOutline;

  /// No description provided for @keepInMySounds.
  ///
  /// In fr, this message translates to:
  /// **'Garder dans Mes sons'**
  String get keepInMySounds;

  /// No description provided for @removeSound.
  ///
  /// In fr, this message translates to:
  /// **'Retirer le son'**
  String get removeSound;

  /// No description provided for @boost.
  ///
  /// In fr, this message translates to:
  /// **'Boost'**
  String get boost;

  /// No description provided for @fade.
  ///
  /// In fr, this message translates to:
  /// **'Fondu'**
  String get fade;

  /// No description provided for @addEmoji.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter {emoji}'**
  String addEmoji(String emoji);

  /// No description provided for @allEmojis.
  ///
  /// In fr, this message translates to:
  /// **'Tous les emojis'**
  String get allEmojis;

  /// No description provided for @emojiSize.
  ///
  /// In fr, this message translates to:
  /// **'Taille de l’emoji'**
  String get emojiSize;

  /// No description provided for @deleteThisEmoji.
  ///
  /// In fr, this message translates to:
  /// **'Supprimer cet emoji'**
  String get deleteThisEmoji;

  /// No description provided for @emojiAngle.
  ///
  /// In fr, this message translates to:
  /// **'Angle de l’emoji'**
  String get emojiAngle;

  /// No description provided for @strokeThickness.
  ///
  /// In fr, this message translates to:
  /// **'Épaisseur du trait'**
  String get strokeThickness;

  /// No description provided for @clearDrawings.
  ///
  /// In fr, this message translates to:
  /// **'Effacer les dessins'**
  String get clearDrawings;

  /// No description provided for @fxAnim.
  ///
  /// In fr, this message translates to:
  /// **'Anim'**
  String get fxAnim;

  /// No description provided for @fxOutline.
  ///
  /// In fr, this message translates to:
  /// **'Contour'**
  String get fxOutline;

  /// No description provided for @fxBackground.
  ///
  /// In fr, this message translates to:
  /// **'Fond'**
  String get fxBackground;

  /// No description provided for @fxShape.
  ///
  /// In fr, this message translates to:
  /// **'Forme'**
  String get fxShape;

  /// No description provided for @fxFilter.
  ///
  /// In fr, this message translates to:
  /// **'Filtre'**
  String get fxFilter;

  /// No description provided for @fxLight.
  ///
  /// In fr, this message translates to:
  /// **'Lumière'**
  String get fxLight;

  /// No description provided for @brightness.
  ///
  /// In fr, this message translates to:
  /// **'Luminosité'**
  String get brightness;

  /// No description provided for @contrast.
  ///
  /// In fr, this message translates to:
  /// **'Contraste'**
  String get contrast;

  /// No description provided for @speed.
  ///
  /// In fr, this message translates to:
  /// **'Vitesse'**
  String get speed;

  /// No description provided for @outlineThickness.
  ///
  /// In fr, this message translates to:
  /// **'Épaisseur du contour'**
  String get outlineThickness;

  /// No description provided for @stickerSoundLabel.
  ///
  /// In fr, this message translates to:
  /// **'Son du sticker, {label}'**
  String stickerSoundLabel(String label);

  /// No description provided for @stopShort.
  ///
  /// In fr, this message translates to:
  /// **'Arrêter'**
  String get stopShort;

  /// No description provided for @continueLabel.
  ///
  /// In fr, this message translates to:
  /// **'Continuer'**
  String get continueLabel;

  /// No description provided for @shapeNone.
  ///
  /// In fr, this message translates to:
  /// **'Libre'**
  String get shapeNone;

  /// No description provided for @shapeCircle.
  ///
  /// In fr, this message translates to:
  /// **'Cercle'**
  String get shapeCircle;

  /// No description provided for @shapeRoundedRect.
  ///
  /// In fr, this message translates to:
  /// **'Arrondi'**
  String get shapeRoundedRect;

  /// No description provided for @shapeStikioFold.
  ///
  /// In fr, this message translates to:
  /// **'Stikio'**
  String get shapeStikioFold;

  /// No description provided for @shapeHeart.
  ///
  /// In fr, this message translates to:
  /// **'Cœur'**
  String get shapeHeart;

  /// No description provided for @shapeStar.
  ///
  /// In fr, this message translates to:
  /// **'Étoile'**
  String get shapeStar;

  /// No description provided for @shapeBubble.
  ///
  /// In fr, this message translates to:
  /// **'Bulle'**
  String get shapeBubble;

  /// No description provided for @shapeHexagon.
  ///
  /// In fr, this message translates to:
  /// **'Hexagone'**
  String get shapeHexagon;

  /// No description provided for @filterNone.
  ///
  /// In fr, this message translates to:
  /// **'Original'**
  String get filterNone;

  /// No description provided for @filterVivid.
  ///
  /// In fr, this message translates to:
  /// **'Éclatant'**
  String get filterVivid;

  /// No description provided for @filterBw.
  ///
  /// In fr, this message translates to:
  /// **'N&B'**
  String get filterBw;

  /// No description provided for @filterSepia.
  ///
  /// In fr, this message translates to:
  /// **'Sépia'**
  String get filterSepia;

  /// No description provided for @filterWarm.
  ///
  /// In fr, this message translates to:
  /// **'Chaud'**
  String get filterWarm;

  /// No description provided for @filterCool.
  ///
  /// In fr, this message translates to:
  /// **'Froid'**
  String get filterCool;

  /// No description provided for @filterVintage.
  ///
  /// In fr, this message translates to:
  /// **'Rétro'**
  String get filterVintage;

  /// No description provided for @textStyleOutline.
  ///
  /// In fr, this message translates to:
  /// **'Contour'**
  String get textStyleOutline;

  /// No description provided for @textStylePill.
  ///
  /// In fr, this message translates to:
  /// **'Pastille'**
  String get textStylePill;

  /// No description provided for @textStyleShadow.
  ///
  /// In fr, this message translates to:
  /// **'Ombre'**
  String get textStyleShadow;

  /// No description provided for @textStylePlain.
  ///
  /// In fr, this message translates to:
  /// **'Simple'**
  String get textStylePlain;

  /// No description provided for @fontBricolage.
  ///
  /// In fr, this message translates to:
  /// **'Bricolage'**
  String get fontBricolage;

  /// No description provided for @fontDmSans.
  ///
  /// In fr, this message translates to:
  /// **'DM Sans'**
  String get fontDmSans;

  /// No description provided for @fontBebas.
  ///
  /// In fr, this message translates to:
  /// **'Impact'**
  String get fontBebas;

  /// No description provided for @fontAnton.
  ///
  /// In fr, this message translates to:
  /// **'Affiche'**
  String get fontAnton;

  /// No description provided for @fontBangers.
  ///
  /// In fr, this message translates to:
  /// **'BD'**
  String get fontBangers;

  /// No description provided for @fontLuckiest.
  ///
  /// In fr, this message translates to:
  /// **'Cartoon'**
  String get fontLuckiest;

  /// No description provided for @fontMarker.
  ///
  /// In fr, this message translates to:
  /// **'Marqueur'**
  String get fontMarker;

  /// No description provided for @fontPacifico.
  ///
  /// In fr, this message translates to:
  /// **'Script'**
  String get fontPacifico;

  /// No description provided for @fontLobster.
  ///
  /// In fr, this message translates to:
  /// **'Rétro'**
  String get fontLobster;

  /// No description provided for @fontPressStart.
  ///
  /// In fr, this message translates to:
  /// **'Pixel'**
  String get fontPressStart;

  /// No description provided for @fontMono.
  ///
  /// In fr, this message translates to:
  /// **'Mono'**
  String get fontMono;

  /// No description provided for @motionNone.
  ///
  /// In fr, this message translates to:
  /// **'Aucune'**
  String get motionNone;

  /// No description provided for @motionBounce.
  ///
  /// In fr, this message translates to:
  /// **'Rebond'**
  String get motionBounce;

  /// No description provided for @motionPulse.
  ///
  /// In fr, this message translates to:
  /// **'Pulsation'**
  String get motionPulse;

  /// No description provided for @motionJelly.
  ///
  /// In fr, this message translates to:
  /// **'Gelée'**
  String get motionJelly;

  /// No description provided for @motionShake.
  ///
  /// In fr, this message translates to:
  /// **'Secousse'**
  String get motionShake;

  /// No description provided for @motionSwing.
  ///
  /// In fr, this message translates to:
  /// **'Balancier'**
  String get motionSwing;

  /// No description provided for @motionSpin.
  ///
  /// In fr, this message translates to:
  /// **'Rotation'**
  String get motionSpin;

  /// No description provided for @motionFloat.
  ///
  /// In fr, this message translates to:
  /// **'Flotte'**
  String get motionFloat;

  /// No description provided for @motionZoom.
  ///
  /// In fr, this message translates to:
  /// **'Zoom'**
  String get motionZoom;

  /// No description provided for @motionRainbow.
  ///
  /// In fr, this message translates to:
  /// **'Arc-en-ciel'**
  String get motionRainbow;

  /// No description provided for @motionTypewriter.
  ///
  /// In fr, this message translates to:
  /// **'Machine à écrire'**
  String get motionTypewriter;

  /// No description provided for @motionBlink.
  ///
  /// In fr, this message translates to:
  /// **'Clignote'**
  String get motionBlink;

  /// No description provided for @fxBoing.
  ///
  /// In fr, this message translates to:
  /// **'Boing'**
  String get fxBoing;

  /// No description provided for @fxPop.
  ///
  /// In fr, this message translates to:
  /// **'Pop'**
  String get fxPop;

  /// No description provided for @fxDing.
  ///
  /// In fr, this message translates to:
  /// **'Ding'**
  String get fxDing;

  /// No description provided for @fxCoin.
  ///
  /// In fr, this message translates to:
  /// **'Pièce'**
  String get fxCoin;

  /// No description provided for @fxTada.
  ///
  /// In fr, this message translates to:
  /// **'Tadaa'**
  String get fxTada;

  /// No description provided for @fxBuzzer.
  ///
  /// In fr, this message translates to:
  /// **'Raté'**
  String get fxBuzzer;

  /// No description provided for @fxSadTrombone.
  ///
  /// In fr, this message translates to:
  /// **'Wah wah'**
  String get fxSadTrombone;

  /// No description provided for @fxLaser.
  ///
  /// In fr, this message translates to:
  /// **'Laser'**
  String get fxLaser;

  /// No description provided for @fxWhoosh.
  ///
  /// In fr, this message translates to:
  /// **'Whoosh'**
  String get fxWhoosh;

  /// No description provided for @fxDrumroll.
  ///
  /// In fr, this message translates to:
  /// **'Roulement'**
  String get fxDrumroll;

  /// No description provided for @fxSlide.
  ///
  /// In fr, this message translates to:
  /// **'Sifflet'**
  String get fxSlide;

  /// No description provided for @fxAlarm.
  ///
  /// In fr, this message translates to:
  /// **'Alarme'**
  String get fxAlarm;

  /// No description provided for @fxCrickets.
  ///
  /// In fr, this message translates to:
  /// **'Grillons'**
  String get fxCrickets;

  /// No description provided for @fxHeartbeat.
  ///
  /// In fr, this message translates to:
  /// **'Cœur'**
  String get fxHeartbeat;

  /// No description provided for @fxApplause.
  ///
  /// In fr, this message translates to:
  /// **'Bravo'**
  String get fxApplause;

  /// No description provided for @pvEmpty.
  ///
  /// In fr, this message translates to:
  /// **'Le pack est vide.'**
  String get pvEmpty;

  /// No description provided for @pvDocMin.
  ///
  /// In fr, this message translates to:
  /// **'La doc WhatsApp demande {min} stickers ({n} ici) : si WhatsApp refuse, ajoute-en un ou deux.'**
  String pvDocMin(int min, int n);

  /// No description provided for @pvMin.
  ///
  /// In fr, this message translates to:
  /// **'WhatsApp demande au moins {min} stickers : ajoute-en encore {missing}.'**
  String pvMin(int min, int missing);

  /// No description provided for @pvMax.
  ///
  /// In fr, this message translates to:
  /// **'Maximum {max} stickers par pack (actuellement {n}).'**
  String pvMax(int max, int n);

  /// No description provided for @pvNeedName.
  ///
  /// In fr, this message translates to:
  /// **'Le pack doit avoir un nom.'**
  String get pvNeedName;

  /// No description provided for @pvNameLong.
  ///
  /// In fr, this message translates to:
  /// **'Le nom du pack dépasse 128 caractères.'**
  String get pvNameLong;

  /// No description provided for @pvNeedAuthor.
  ///
  /// In fr, this message translates to:
  /// **'Indique un nom d’auteur.'**
  String get pvNeedAuthor;

  /// No description provided for @pvAuthorLong.
  ///
  /// In fr, this message translates to:
  /// **'Le nom d’auteur dépasse 128 caractères.'**
  String get pvAuthorLong;

  /// No description provided for @pvBadId.
  ///
  /// In fr, this message translates to:
  /// **'Identifiant de pack invalide.'**
  String get pvBadId;

  /// No description provided for @pvTrayMissing.
  ///
  /// In fr, this message translates to:
  /// **'L’icône du pack est manquante.'**
  String get pvTrayMissing;

  /// No description provided for @pvTrayHeavy.
  ///
  /// In fr, this message translates to:
  /// **'L’icône du pack pèse {size} (la doc WhatsApp indique 50 Ko).'**
  String pvTrayHeavy(String size);

  /// No description provided for @pvTraySquare.
  ///
  /// In fr, this message translates to:
  /// **'L’icône du pack doit être carrée (entre 24 et 512 px).'**
  String get pvTraySquare;

  /// No description provided for @pvSticker.
  ///
  /// In fr, this message translates to:
  /// **'Sticker {n}'**
  String pvSticker(int n);

  /// No description provided for @pvFileMissing.
  ///
  /// In fr, this message translates to:
  /// **'{label} : fichier introuvable.'**
  String pvFileMissing(String label);

  /// No description provided for @pvNotWebp.
  ///
  /// In fr, this message translates to:
  /// **'{label} : ce n’est pas un WebP valide.'**
  String pvNotWebp(String label);

  /// No description provided for @pvWrongSize.
  ///
  /// In fr, this message translates to:
  /// **'{label} : {w}x{h} px au lieu de 512x512.'**
  String pvWrongSize(String label, int w, int h);

  /// No description provided for @pvAnimHeavy.
  ///
  /// In fr, this message translates to:
  /// **'{label} : {size}, WhatsApp refuse un animé de plus de 500 Ko.'**
  String pvAnimHeavy(String label, String size);

  /// No description provided for @pvFrameShort.
  ///
  /// In fr, this message translates to:
  /// **'{label} : une image dure moins de 8 ms.'**
  String pvFrameShort(String label);

  /// No description provided for @pvAnimLong.
  ///
  /// In fr, this message translates to:
  /// **'{label} : animation de {secs} s (max 10 s).'**
  String pvAnimLong(String label, String secs);

  /// No description provided for @pvStaticHeavy.
  ///
  /// In fr, this message translates to:
  /// **'{label} : {size}, WhatsApp refuse un sticker fixe de plus de 100 Ko.'**
  String pvStaticHeavy(String label, String size);

  /// No description provided for @pvEmojiCount.
  ///
  /// In fr, this message translates to:
  /// **'{label} : il faut 1 à 3 emojis.'**
  String pvEmojiCount(String label);

  /// No description provided for @pvEmojiPick.
  ///
  /// In fr, this message translates to:
  /// **'{label} : choisis des emojis pour le retrouver dans la recherche WhatsApp.'**
  String pvEmojiPick(String label);

  /// No description provided for @pvSoundNotConverted.
  ///
  /// In fr, this message translates to:
  /// **'{label} : son non converti, il sera muet dans WhatsApp.'**
  String pvSoundNotConverted(String label);

  /// No description provided for @pvSoundBad.
  ///
  /// In fr, this message translates to:
  /// **'{label} : son non conforme ({error}), muet dans WhatsApp.'**
  String pvSoundBad(String label, String error);

  /// No description provided for @pvUnreadable.
  ///
  /// In fr, this message translates to:
  /// **'illisible'**
  String get pvUnreadable;

  /// No description provided for @pvMixed.
  ///
  /// In fr, this message translates to:
  /// **'Le pack mélange stickers animés et statiques : enregistre-le à nouveau pour le corriger.'**
  String get pvMixed;

  /// No description provided for @pvTip.
  ///
  /// In fr, this message translates to:
  /// **'Astuce : un pack plus fourni (6 à 30 stickers) est plus agréable à utiliser.'**
  String get pvTip;

  /// No description provided for @kbUnit.
  ///
  /// In fr, this message translates to:
  /// **'{n} Ko'**
  String kbUnit(int n);

  /// No description provided for @veNormal.
  ///
  /// In fr, this message translates to:
  /// **'Normal'**
  String get veNormal;

  /// No description provided for @veChipmunk.
  ///
  /// In fr, this message translates to:
  /// **'Écureuil'**
  String get veChipmunk;

  /// No description provided for @veGiant.
  ///
  /// In fr, this message translates to:
  /// **'Géant'**
  String get veGiant;

  /// No description provided for @veRobot.
  ///
  /// In fr, this message translates to:
  /// **'Robot'**
  String get veRobot;

  /// No description provided for @veEcho.
  ///
  /// In fr, this message translates to:
  /// **'Écho'**
  String get veEcho;

  /// No description provided for @veMegaphone.
  ///
  /// In fr, this message translates to:
  /// **'Mégaphone'**
  String get veMegaphone;

  /// No description provided for @veReverse.
  ///
  /// In fr, this message translates to:
  /// **'À l’envers'**
  String get veReverse;

  /// No description provided for @kindVoice.
  ///
  /// In fr, this message translates to:
  /// **'Voix'**
  String get kindVoice;

  /// No description provided for @kindSound.
  ///
  /// In fr, this message translates to:
  /// **'Son'**
  String get kindSound;

  /// No description provided for @kindVideo.
  ///
  /// In fr, this message translates to:
  /// **'Vidéo'**
  String get kindVideo;

  /// No description provided for @kindFx.
  ///
  /// In fr, this message translates to:
  /// **'Bruitage'**
  String get kindFx;

  /// No description provided for @shareErrType.
  ///
  /// In fr, this message translates to:
  /// **'Partage une image ou une vidéo.'**
  String get shareErrType;

  /// No description provided for @shareErrSize.
  ///
  /// In fr, this message translates to:
  /// **'Vidéo trop lourde (plus de 500 Mo).'**
  String get shareErrSize;

  /// No description provided for @shareErrSpace.
  ///
  /// In fr, this message translates to:
  /// **'Pas assez de place sur le téléphone.'**
  String get shareErrSpace;

  /// No description provided for @waErrNotInstalled.
  ///
  /// In fr, this message translates to:
  /// **'WhatsApp n’est pas installé.'**
  String get waErrNotInstalled;

  /// No description provided for @waErrInProgress.
  ///
  /// In fr, this message translates to:
  /// **'Un ajout est déjà en cours.'**
  String get waErrInProgress;

  /// No description provided for @waErrAlreadyAdded.
  ///
  /// In fr, this message translates to:
  /// **'Ce pack est déjà dans WhatsApp.'**
  String get waErrAlreadyAdded;

  /// No description provided for @waErrPreview.
  ///
  /// In fr, this message translates to:
  /// **'il signale un problème dans le pack (souvent un sticker trop lourd). Modifie ou supprime le dernier sticker ajouté puis réessaie.'**
  String get waErrPreview;

  /// No description provided for @packAlreadyFull.
  ///
  /// In fr, this message translates to:
  /// **'Le pack contient déjà {max} stickers.'**
  String packAlreadyFull(int max);

  /// No description provided for @trayCreateFailed.
  ///
  /// In fr, this message translates to:
  /// **'Impossible de créer l’icône du pack.'**
  String get trayCreateFailed;

  /// No description provided for @videoAndroidOnlyShort.
  ///
  /// In fr, this message translates to:
  /// **'Vidéo indisponible sur ce téléphone'**
  String get videoAndroidOnlyShort;

  /// No description provided for @stickerUnreadable.
  ///
  /// In fr, this message translates to:
  /// **'Sticker illisible'**
  String get stickerUnreadable;

  /// No description provided for @videoEncoderUnavailable.
  ///
  /// In fr, this message translates to:
  /// **'Encodeur vidéo indisponible'**
  String get videoEncoderUnavailable;

  /// No description provided for @noFrameToAnimate.
  ///
  /// In fr, this message translates to:
  /// **'Aucune image à animer.'**
  String get noFrameToAnimate;

  /// No description provided for @waIosSent.
  ///
  /// In fr, this message translates to:
  /// **'Pack envoyé à WhatsApp. Confirme l’ajout dans WhatsApp.'**
  String get waIosSent;

  /// No description provided for @waIosFailed.
  ///
  /// In fr, this message translates to:
  /// **'Impossible d’envoyer le pack à WhatsApp : {error}'**
  String waIosFailed(String error);

  /// No description provided for @waStickersPack.
  ///
  /// In fr, this message translates to:
  /// **'WhatsApp'**
  String get waStickersPack;

  /// No description provided for @waStickersTitle.
  ///
  /// In fr, this message translates to:
  /// **'Stickers WhatsApp'**
  String get waStickersTitle;

  /// No description provided for @waStickersMine.
  ///
  /// In fr, this message translates to:
  /// **'Mes stickers WhatsApp'**
  String get waStickersMine;

  /// No description provided for @waSync.
  ///
  /// In fr, this message translates to:
  /// **'Synchroniser'**
  String get waSync;

  /// No description provided for @waSyncIntro.
  ///
  /// In fr, this message translates to:
  /// **'Retrouve ici tes anciens stickers.'**
  String get waSyncIntro;

  /// No description provided for @waSyncWhy.
  ///
  /// In fr, this message translates to:
  /// **'Ton téléphone demande ton accord, une seule fois'**
  String get waSyncWhy;

  /// No description provided for @waSyncHow.
  ///
  /// In fr, this message translates to:
  /// **'Le bon dossier s’ouvre tout seul. Touche ces deux boutons, et tu reviens ici.'**
  String get waSyncHow;

  /// No description provided for @waSyncPrivacy.
  ///
  /// In fr, this message translates to:
  /// **'Stikio lit tes stickers, jamais tes messages.'**
  String get waSyncPrivacy;

  /// No description provided for @waSyncUseFolder.
  ///
  /// In fr, this message translates to:
  /// **'Utiliser ce dossier'**
  String get waSyncUseFolder;

  /// No description provided for @waSyncAllow.
  ///
  /// In fr, this message translates to:
  /// **'Autoriser'**
  String get waSyncAllow;

  /// No description provided for @waTabRecent.
  ///
  /// In fr, this message translates to:
  /// **'Récents'**
  String get waTabRecent;

  /// No description provided for @waTabPacks.
  ///
  /// In fr, this message translates to:
  /// **'Packs'**
  String get waTabPacks;

  /// No description provided for @waCreated.
  ///
  /// In fr, this message translates to:
  /// **'Créés'**
  String get waCreated;

  /// No description provided for @waPage.
  ///
  /// In fr, this message translates to:
  /// **'Page {count}'**
  String waPage(int count);

  /// No description provided for @waPagePrevious.
  ///
  /// In fr, this message translates to:
  /// **'Page précédente'**
  String get waPagePrevious;

  /// No description provided for @waPageNext.
  ///
  /// In fr, this message translates to:
  /// **'Page suivante'**
  String get waPageNext;

  /// No description provided for @waSoundsLeft.
  ///
  /// In fr, this message translates to:
  /// **'{count, plural, =1{1 son resté dans WhatsApp} other{{count} sons restés dans WhatsApp}}'**
  String waSoundsLeft(int count);

  /// No description provided for @waShareOne.
  ///
  /// In fr, this message translates to:
  /// **'Un seul sticker'**
  String get waShareOne;

  /// No description provided for @waShareTitle.
  ///
  /// In fr, this message translates to:
  /// **'Partager un sticker'**
  String get waShareTitle;

  /// No description provided for @waShareStep1.
  ///
  /// In fr, this message translates to:
  /// **'Appui long sur le sticker, dans un chat'**
  String get waShareStep1;

  /// No description provided for @waShareStep2.
  ///
  /// In fr, this message translates to:
  /// **'Les 3 points, puis Partager'**
  String get waShareStep2;

  /// No description provided for @waShareStep3.
  ///
  /// In fr, this message translates to:
  /// **'Stikio, parfois derrière « Plus »'**
  String get waShareStep3;

  /// No description provided for @waSelectAll.
  ///
  /// In fr, this message translates to:
  /// **'Tout'**
  String get waSelectAll;

  /// No description provided for @waSyncWrongFolder.
  ///
  /// In fr, this message translates to:
  /// **'Aucun sticker dans ce dossier. Garde celui qui s’ouvre tout seul.'**
  String get waSyncWrongFolder;

  /// No description provided for @waSyncCancelled.
  ///
  /// In fr, this message translates to:
  /// **'Reste sur le dossier qui s’ouvre et touche « Utiliser ce dossier ».'**
  String get waSyncCancelled;

  /// No description provided for @waSyncNone.
  ///
  /// In fr, this message translates to:
  /// **'Aucun sticker ici pour l’instant.'**
  String get waSyncNone;

  /// No description provided for @waSyncUnavailable.
  ///
  /// In fr, this message translates to:
  /// **'Ton téléphone ne permet pas d’ouvrir ce dossier.'**
  String get waSyncUnavailable;

  /// No description provided for @waSyncFailed.
  ///
  /// In fr, this message translates to:
  /// **'Impossible de lire tes stickers : {error}'**
  String waSyncFailed(String error);

  /// No description provided for @waAddTo.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter à'**
  String get waAddTo;

  /// No description provided for @waAddCount.
  ///
  /// In fr, this message translates to:
  /// **'Ajouter {count}'**
  String waAddCount(int count);

  /// No description provided for @waImporting.
  ///
  /// In fr, this message translates to:
  /// **'Ajout des stickers'**
  String get waImporting;

  /// No description provided for @waAlreadyHere.
  ///
  /// In fr, this message translates to:
  /// **'Déjà dans Stikio'**
  String get waAlreadyHere;

  /// No description provided for @waClearSelection.
  ///
  /// In fr, this message translates to:
  /// **'Tout désélectionner'**
  String get waClearSelection;
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  Future<AppLocalizations> load(Locale locale) {
    return SynchronousFuture<AppLocalizations>(lookupAppLocalizations(locale));
  }

  @override
  bool isSupported(Locale locale) =>
      <String>['en', 'fr'].contains(locale.languageCode);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

AppLocalizations lookupAppLocalizations(Locale locale) {
  // Lookup logic when only language code is specified.
  switch (locale.languageCode) {
    case 'en':
      return AppLocalizationsEn();
    case 'fr':
      return AppLocalizationsFr();
  }

  throw FlutterError(
    'AppLocalizations.delegate failed to load unsupported locale "$locale". This is likely '
    'an issue with the localizations generation tool. Please file an issue '
    'on GitHub with a reproducible sample app and the gen-l10n configuration '
    'that was used.',
  );
}
