// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get language => 'Language';

  @override
  String get languageSystem => 'Phone language';

  @override
  String get languageFrench => 'Français';

  @override
  String get languageEnglish => 'English';

  @override
  String get privacy => 'Privacy';

  @override
  String get linkCopied => 'Link copied';

  @override
  String get startupError => 'Startup error:';

  @override
  String get newPack => 'New pack';

  @override
  String get packName => 'Pack name';

  @override
  String get author => 'Author';

  @override
  String get cancel => 'Cancel';

  @override
  String get create => 'Create';

  @override
  String stickersAdded(int count, String pack) {
    return '$count sticker(s) added to \"$pack\"';
  }

  @override
  String get createMySticker => 'Create my sticker';

  @override
  String get noSticker => 'No stickers';

  @override
  String get createSticker => 'Create a sticker';

  @override
  String get open => 'Open';

  @override
  String get add => 'Add';

  @override
  String stickerCount(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stickers',
      one: '1 sticker',
    );
    return '$_temp0';
  }

  @override
  String stickerCountAnimated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stickers · animated',
      one: '1 sticker · animated',
    );
    return '$_temp0';
  }

  @override
  String get navStickers => 'Stickers';

  @override
  String get navSounds => 'Sounds';

  @override
  String get srcGallery => 'Gallery';

  @override
  String get srcVideo => 'Video';

  @override
  String get srcCamera => 'Camera';

  @override
  String get srcText => 'Text';

  @override
  String get srcMany => 'Several';

  @override
  String get next => 'Next';

  @override
  String get yourTurn => 'Your turn';

  @override
  String get videoAndroidOnly => 'Video is not available on this phone.';

  @override
  String cannotOpenFileWith(String error) {
    return 'Can’t open this file: $error';
  }

  @override
  String get cannotOpenFile => 'Can’t open this file.';

  @override
  String get scCreateTitle => 'Your first sticker';

  @override
  String get scCreateBody => 'It all starts here. Tap + to create it now.';

  @override
  String get scStickersTitle => 'Your packs';

  @override
  String get scStickersBody =>
      'Your stickers are stored here, ready for WhatsApp.';

  @override
  String get scSoundsTitle => 'Sounds';

  @override
  String get scSoundsBody =>
      'Your voice or a sound effect: your stickers make noise in WhatsApp.';

  @override
  String get scGalleryTitle => 'Gallery';

  @override
  String get scGalleryBody =>
      'A photo from your phone. The background disappears on its own.';

  @override
  String get scVideoTitle => 'Video';

  @override
  String get scVideoBody =>
      'Pick a moment: it becomes an animated sticker, with sound.';

  @override
  String get scTextTitle => 'Text';

  @override
  String get scTextBody => 'A few words are enough for a sticker.';

  @override
  String get scCameraTitle => 'Camera';

  @override
  String get scCameraBody => 'Take a photo and transform it right away.';

  @override
  String get scEditorImageTitle => 'Image';

  @override
  String get scEditorImageBody =>
      'Cut out, erase, crop or change the background.';

  @override
  String get scEditorImageBodyNoCutout =>
      'Erase, crop or change the background.';

  @override
  String get scEditorTextTitle => 'Text';

  @override
  String get scEditorTextBody =>
      'Add a sentence, then pick the font and color.';

  @override
  String get scEditorSoundTitle => 'Sound';

  @override
  String get scEditorSoundBody =>
      'Add your voice, a sound or a sound effect to your sticker.';

  @override
  String get scEditorSaveTitle => 'Add';

  @override
  String get scEditorSaveBody =>
      'When you like it, add the sticker to your pack.';

  @override
  String get scPackAddTitle => 'More stickers';

  @override
  String get scPackAddBody => 'WhatsApp needs at least 3 stickers per pack.';

  @override
  String get scPackWhatsAppTitle => 'Add to WhatsApp';

  @override
  String get scPackWhatsAppBody =>
      'Send your pack to WhatsApp. Sounds come along if WhatsApp is up to date.';

  @override
  String get scSoundsSegmentsTitle => 'My sounds and effects';

  @override
  String get scSoundsSegmentsBody =>
      'Your recordings, and ready-to-use sound effects.';

  @override
  String get scSoundsRecorderTitle => 'Record';

  @override
  String get scSoundsRecorderBody =>
      'Record your voice, import a sound or take one from a video, then make a sticker with it.';

  @override
  String get linkVideoGeneric => 'Video from a link';

  @override
  String linkVideoFrom(String source) {
    return '$source video';
  }

  @override
  String get linkSaveFirst => 'First save the video to your phone.';

  @override
  String get linkAppGeneric => 'the app';

  @override
  String get linkSaveTikTok => 'Share, then Save video';

  @override
  String get linkSaveOther => 'save the video';

  @override
  String linkStep1(String app, String save) {
    return 'In $app: $save';
  }

  @override
  String get linkStep2 => 'Come back here: the gallery opens';

  @override
  String get back => 'Back';

  @override
  String backTo(String source) {
    return 'Back to $source';
  }

  @override
  String get alreadySaved => 'Already saved';

  @override
  String get emojiCatEmotions => 'Emotions';

  @override
  String get emojiCatLove => 'Love';

  @override
  String get emojiCatGestures => 'Gestures';

  @override
  String get emojiCatParty => 'Party';

  @override
  String get emojiCatAnimals => 'Animals';

  @override
  String get emojiCatFood => 'Food';

  @override
  String get emojiCatMisc => 'Misc';

  @override
  String get stickerEmojis => 'Sticker emojis';

  @override
  String get emojiHint =>
      'WhatsApp suggests your sticker when you type these emojis.';

  @override
  String get confirm => 'Confirm';

  @override
  String get videoUnreadable => 'Can’t read this video.';

  @override
  String cutFailed(String error) {
    return 'Cut failed: $error';
  }

  @override
  String get close => 'Close';

  @override
  String get cut => 'Cut';

  @override
  String get done => 'Done';

  @override
  String get pause => 'Pause';

  @override
  String get play => 'Play';

  @override
  String get trimStart => 'Start';

  @override
  String get trimEnd => 'End';

  @override
  String get trimHint => 'Long-press an edge: fine adjustment';

  @override
  String get noColor => 'No color';

  @override
  String get color => 'Color';

  @override
  String get sounds => 'Sounds';

  @override
  String get skipAll => 'Skip all';

  @override
  String get use => 'Use';

  @override
  String get allowMic => 'Allow the microphone to record.';

  @override
  String recordFailed(String error) {
    return 'Can’t record: $error';
  }

  @override
  String get soundUnreadable => 'This sound can’t be played on this device.';

  @override
  String get whatsNew => 'What’s new';

  @override
  String get newsVideoSoundTitle => 'The sound of your videos';

  @override
  String get newsVideoSoundBody =>
      'In Sounds, tap Import, then Video. Stikio keeps just the sound, ready for a sticker.';

  @override
  String get tryIt => 'Try it';

  @override
  String get videoWithoutSound => 'This video has no sound.';

  @override
  String get soundImporting => 'Importing sound…';

  @override
  String get soundImported => 'Sound imported';

  @override
  String get soundLoading => 'Loading sound…';

  @override
  String get soundKeptNote => 'Saved in My sounds';

  @override
  String soundKeepFailed(String error) {
    return 'Can’t keep this sound: $error';
  }

  @override
  String get rename => 'Rename';

  @override
  String get ok => 'OK';

  @override
  String deleteNamed(String name) {
    return 'Delete \"$name\"?';
  }

  @override
  String get deleteSoundNote => 'Stickers using it keep their sound.';

  @override
  String get delete => 'Delete';

  @override
  String get tabMySounds => 'My sounds';

  @override
  String get tabEffects => 'Effects';

  @override
  String get gotIt => 'Got it';

  @override
  String get record => 'Record';

  @override
  String get import => 'Import';

  @override
  String get noSound => 'No sounds';

  @override
  String get more => 'More';

  @override
  String get stop => 'Stop';

  @override
  String get listen => 'Listen';

  @override
  String get ssYourStickerHasSound => 'Your sticker has sound';

  @override
  String get ssWhatsappMutes =>
      'Your WhatsApp mutes pack sounds. The sound version keeps it.';

  @override
  String get ssCreateSoundVersion => 'Create the sound version';

  @override
  String get later => 'Later';

  @override
  String get ssAndroidOnly => 'Sound stickers are not available on this phone.';

  @override
  String get ssAddSoundFirst => 'Add a sound first: Edit › Sound.';

  @override
  String get ssNoWhatsapp => 'WhatsApp isn’t installed on this device.';

  @override
  String get ssSendWith => 'Send with…';

  @override
  String get ssCreateIn => 'Create the sticker in…';

  @override
  String get ssPreparing => 'Preparing the sound sticker…';

  @override
  String ssVideoFailed(String error) {
    return 'Can’t prepare the video: $error';
  }

  @override
  String ssCantOpen(String app) {
    return 'Can’t open $app.';
  }

  @override
  String get ssAllowFiles =>
      'Allow file access, then tap \"Create in WhatsApp\" again.';

  @override
  String get ssSaveFailed => 'Can’t save the video to the gallery.';

  @override
  String ssVideoReady(String secs) {
    return 'Sound video ready ($secs s)';
  }

  @override
  String ssInGallery(String app) {
    return 'In your gallery (Movies › Stikio). In $app:';
  }

  @override
  String get ssStep1Title => 'Create a sticker';

  @override
  String get ssStep1Body => 'Chat › Emoji › Stickers › Create.';

  @override
  String get ssStep2Title => 'Pick the Stikio video';

  @override
  String get ssStep2Long =>
      'The first one under \"Recents\". Keep the right part (5 s), then \"Done\".';

  @override
  String get ssStep2Short => 'The first one under \"Recents\", then \"Done\".';

  @override
  String get ssStep3Title => 'Turn on the sound';

  @override
  String get ssStep3Body => 'Tap the sound wave (it turns green), then add.';

  @override
  String get ssNoWave =>
      'No sound wave? WhatsApp enables it account by account. Send it as a video instead.';

  @override
  String ssOpenApp(String app) {
    return 'Open $app';
  }

  @override
  String get ssSendAsVideoInstead => 'Send as a video instead';

  @override
  String get ssSoundVersion => 'Sound version';

  @override
  String get ssBackground => 'BACKGROUND';

  @override
  String get ssCreateInWhatsApp => 'Create in WhatsApp';

  @override
  String get ssSendAsVideo => 'Send as video';

  @override
  String get cropNeed3 => 'Place at least 3 corners on the image.';

  @override
  String get cropCircleHint =>
      'Move the circle and drag a corner to enlarge it.';

  @override
  String cropPolyStart(int count) {
    return 'Tap the image to place corners ($count/3 min).';
  }

  @override
  String cropPolyAdjust(int count) {
    return '$count corners · drag a point to adjust it.';
  }

  @override
  String get undo => 'Undo';

  @override
  String get clear => 'Clear';

  @override
  String get cropFree => 'Free';

  @override
  String get cropSquare => '1:1 Square';

  @override
  String get cropLassoHint => 'Trace the area to cut out with your finger.';

  @override
  String get restart => 'Start over';

  @override
  String get cropTitle => 'Crop & Cut';

  @override
  String get cropCrop => 'Crop';

  @override
  String get cropCircle => 'Circle';

  @override
  String get cropPolygon => 'Polygon';

  @override
  String get cropScissors => 'Scissors';

  @override
  String get cropCutting => 'Cutting…';

  @override
  String get cropApply => 'Apply the cut';

  @override
  String get waAndroidOnlyAdd =>
      'Adding directly to WhatsApp is not available on this phone.';

  @override
  String get waAlreadyIn =>
      'Pack already in WhatsApp. Your changes sync automatically.';

  @override
  String get waRefusedWord => 'refused';

  @override
  String get waCancelledWord => 'cancelled';

  @override
  String waTargetOutcome(String message, String app, String outcome) {
    return '$message $app: $outcome.';
  }

  @override
  String waRefusedPack(String error) {
    return 'WhatsApp refused the pack: $error';
  }

  @override
  String waCancelledOrRefused(int min, int count) {
    return 'Add cancelled or refused. If you didn’t cancel, WhatsApp probably wants $min stickers ($count here).';
  }

  @override
  String get waAddCancelled => 'Add cancelled.';

  @override
  String get and => ' and ';

  @override
  String waWhere(String pack, String apps) {
    return '\"$pack\" is in $apps';
  }

  @override
  String waWhereTip(String where) {
    return '$where! Chat → Emoji → Stickers.';
  }

  @override
  String waNoSound(String where) {
    return '$where, without sound.';
  }

  @override
  String waWithSound(String where) {
    return '$where, with sound.';
  }

  @override
  String get waSoundRefusedVersion => 'this version still refuses it';

  @override
  String waUpdateApp(String app) {
    return 'update $app';
  }

  @override
  String waNoSoundWhy(String where, String why) {
    return '$where, without sound: $why.';
  }

  @override
  String get waUpdateThem => 'update them';

  @override
  String get waNotAcceptedYet => 'not accepted yet';

  @override
  String waSoundMixed(String where, String loud, String quiet, String why) {
    return '$where. Sound: $loud yes, $quiet no ($why).';
  }

  @override
  String waSavedAlready(String where) {
    return 'Saved. Already in $where.';
  }

  @override
  String get saved => 'Saved';

  @override
  String get openEllipsis => 'Open…';

  @override
  String get waSendAndroidOnly =>
      'Sending to WhatsApp is not available on this phone.';

  @override
  String waReadyIn(String app) {
    return 'Ready in $app';
  }

  @override
  String waReadyPath(String pack) {
    return 'Chat → Emoji → Stickers → \"$pack\".';
  }

  @override
  String get icon => 'icon';

  @override
  String get waAddPackTo => 'Add the pack to…';

  @override
  String get waBoth => 'Both: you confirm in each WhatsApp.';

  @override
  String get both => 'Both';

  @override
  String get waPackCompliant => 'Pack meets WhatsApp rules';

  @override
  String waPointsToFix(int count) {
    return '$count issue(s) to fix';
  }

  @override
  String get waAllRulesOk =>
      'All WhatsApp rules are met (size, format, icon, emojis, sounds).';

  @override
  String get waWouldRefuse =>
      'WhatsApp would refuse the pack as it is. Fix these points and try again.';

  @override
  String packFullMax(int max) {
    return 'Pack full: $max stickers maximum.';
  }

  @override
  String get packFull => 'Pack full.';

  @override
  String batchAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stickers added',
      one: '1 sticker added',
    );
    return '$_temp0';
  }

  @override
  String batchNoCutout(int count) {
    return '$count without cutout';
  }

  @override
  String batchExtra(int count) {
    return '$count over the limit';
  }

  @override
  String batchFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count failures',
      one: '1 failure',
    );
    return '$_temp0';
  }

  @override
  String get whichSticker => 'Which sticker?';

  @override
  String get renamePack => 'Rename the pack';

  @override
  String get name => 'Name';

  @override
  String get save => 'Save';

  @override
  String deletePackNamed(String name) {
    return 'Delete \"$name\"?';
  }

  @override
  String deletePackDetail(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stickers',
      one: '1 sticker',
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
    );
    return '$_temp0, here and in WhatsApp.';
  }

  @override
  String get stickerAnimated => 'Animated sticker';

  @override
  String get sticker => 'Sticker';

  @override
  String get trayUpdated => 'Pack icon updated';

  @override
  String get duplicated => 'Duplicated';

  @override
  String get deleteThisSticker => 'Delete this sticker?';

  @override
  String get stickerDeleted => 'Sticker deleted';

  @override
  String get moveTo => 'Move to…';

  @override
  String get copyTo => 'Copy to…';

  @override
  String movedTo(String name) {
    return 'Moved to \"$name\"';
  }

  @override
  String copiedTo(String name) {
    return 'Copied to \"$name\"';
  }

  @override
  String packIsFull(String name) {
    return '\"$name\" is full.';
  }

  @override
  String get full => 'Full';

  @override
  String get reorderHint => 'Hold a sticker, then drag it.';

  @override
  String soundRefusedBy(String app) {
    return 'Sound refused by $app';
  }

  @override
  String get soundVersion => 'Sound version';

  @override
  String soundMutedOld(String app) {
    return 'Sound off: $app is too old';
  }

  @override
  String get update => 'Update';

  @override
  String headerAnimated(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count stickers · animated',
      one: '1 sticker · animated',
    );
    return '$_temp0';
  }

  @override
  String get headerFullSuffix => ' · full';

  @override
  String get backTip => 'Back';

  @override
  String get finishReorder => 'Finish sorting';

  @override
  String get reorder => 'Reorder';

  @override
  String addToApp(String app) {
    return 'Add to $app';
  }

  @override
  String get shareImages => 'Share the images';

  @override
  String get checkForWhatsApp => 'Check for WhatsApp';

  @override
  String get deletePack => 'Delete the pack';

  @override
  String get emptyPack => 'Empty pack';

  @override
  String get openPackHint =>
      'Open the pack in WhatsApp, or add it to the other WhatsApp.';

  @override
  String openApp(String app) {
    return 'Open $app';
  }

  @override
  String get addToWhatsApp => 'Add to WhatsApp';

  @override
  String emojisLabel(String emojis) {
    return 'Emojis $emojis';
  }

  @override
  String get edit => 'Edit';

  @override
  String get send => 'Send';

  @override
  String get soundShort => 'Sound';

  @override
  String get soundWord => 'Sound';

  @override
  String get share => 'Share';

  @override
  String get editSound => 'Edit the sound';

  @override
  String get packIcon => 'Pack icon';

  @override
  String get duplicate => 'Duplicate';

  @override
  String get stopSound => 'Stop the sound';

  @override
  String get severalPhotos => 'Several photos';

  @override
  String maxRemaining(int count) {
    return '$count max';
  }

  @override
  String get autoCutout => 'Automatic cutout';

  @override
  String get whiteOutline => 'White outline';

  @override
  String get shadow => 'Shadow';

  @override
  String get choosePhotos => 'Choose photos';

  @override
  String get creatingStickers => 'Creating stickers…';

  @override
  String get toolImage => 'Image';

  @override
  String get toolText => 'Text';

  @override
  String get toolSound => 'Sound';

  @override
  String get toolEmoji => 'Emoji';

  @override
  String get toolDraw => 'Draw';

  @override
  String get toolEffects => 'Effects';

  @override
  String get videoSound => 'Video sound';

  @override
  String get videoNotFound => 'Video not found: pick it again.';

  @override
  String cannotOpenVideo(String error) {
    return 'Can’t open the video: $error';
  }

  @override
  String get cutoutProgress => 'Cutting out…';

  @override
  String cutoutProgressN(int i, int n) {
    return 'Cutting out $i/$n';
  }

  @override
  String get cutoutUnavailable =>
      'Cutout isn’t available on this device right now. Try \"Solid\" or the eraser.';

  @override
  String cutoutFailed(String error) {
    return 'Cutout failed: $error';
  }

  @override
  String get textDefault => 'TEXT';

  @override
  String get allowMicShort => 'Allow the microphone to record a sound.';

  @override
  String addedToMySounds(String name) {
    return '\"$name\" added to My sounds';
  }

  @override
  String get stickerSound => 'Sticker sound';

  @override
  String soundProcessFailed(String error) {
    return 'Can’t process the sound: $error';
  }

  @override
  String get animatedPack => 'Animated pack';

  @override
  String animatedPackBody(int count, String pack) {
    return 'WhatsApp doesn’t mix still and animated stickers: the $count still sticker(s) in \"$pack\" will switch to animated format, without moving.';
  }

  @override
  String createError(String error) {
    return 'Error while creating: $error';
  }

  @override
  String get discardSticker => 'Discard this sticker?';

  @override
  String get discardChanges => 'Discard changes?';

  @override
  String get discard => 'Discard';

  @override
  String get redo => 'Redo';

  @override
  String get add2 => 'Add';

  @override
  String get toolCut => 'Cut';

  @override
  String get toolCutout => 'Cut out';

  @override
  String get toolEraser => 'Eraser';

  @override
  String get toolRestore => 'Restore';

  @override
  String get toolSolid => 'Solid';

  @override
  String get toolCrop => 'Crop';

  @override
  String get toolRotate => 'Rotate';

  @override
  String get toolMirror => 'Mirror';

  @override
  String get toolCenter => 'Center';

  @override
  String get toolReplace => 'Replace';

  @override
  String get brushSize => 'Brush size';

  @override
  String get bgTolerance => 'Background tolerance';

  @override
  String get yourText => 'Your text';

  @override
  String get newText => 'New text';

  @override
  String get deleteThisText => 'Delete this text';

  @override
  String get tabFont => 'Font';

  @override
  String get tabStyle => 'Style';

  @override
  String get tabColor => 'Color';

  @override
  String get tabSize => 'Size';

  @override
  String get textSize => 'Text size';

  @override
  String get textAngle => 'Text angle';

  @override
  String get accentBackground => 'Background';

  @override
  String get accentShadow => 'Shadow';

  @override
  String get accentOutline => 'Outline';

  @override
  String get keepInMySounds => 'Keep in My sounds';

  @override
  String get removeSound => 'Remove the sound';

  @override
  String get boost => 'Boost';

  @override
  String get fade => 'Fade';

  @override
  String addEmoji(String emoji) {
    return 'Add $emoji';
  }

  @override
  String get allEmojis => 'All emojis';

  @override
  String get emojiSize => 'Emoji size';

  @override
  String get deleteThisEmoji => 'Delete this emoji';

  @override
  String get emojiAngle => 'Emoji angle';

  @override
  String get strokeThickness => 'Stroke thickness';

  @override
  String get clearDrawings => 'Clear drawings';

  @override
  String get fxAnim => 'Anim';

  @override
  String get fxOutline => 'Outline';

  @override
  String get fxBackground => 'Background';

  @override
  String get fxShape => 'Shape';

  @override
  String get fxFilter => 'Filter';

  @override
  String get fxLight => 'Light';

  @override
  String get brightness => 'Brightness';

  @override
  String get contrast => 'Contrast';

  @override
  String get speed => 'Speed';

  @override
  String get outlineThickness => 'Outline thickness';

  @override
  String stickerSoundLabel(String label) {
    return 'Sticker sound, $label';
  }

  @override
  String get stopShort => 'Stop';

  @override
  String get continueLabel => 'Continue';

  @override
  String get shapeNone => 'Free';

  @override
  String get shapeCircle => 'Circle';

  @override
  String get shapeRoundedRect => 'Rounded';

  @override
  String get shapeStikioFold => 'Stikio';

  @override
  String get shapeHeart => 'Heart';

  @override
  String get shapeStar => 'Star';

  @override
  String get shapeBubble => 'Bubble';

  @override
  String get shapeHexagon => 'Hexagon';

  @override
  String get filterNone => 'Original';

  @override
  String get filterVivid => 'Vivid';

  @override
  String get filterBw => 'B&W';

  @override
  String get filterSepia => 'Sepia';

  @override
  String get filterWarm => 'Warm';

  @override
  String get filterCool => 'Cool';

  @override
  String get filterVintage => 'Retro';

  @override
  String get textStyleOutline => 'Outline';

  @override
  String get textStylePill => 'Pill';

  @override
  String get textStyleShadow => 'Shadow';

  @override
  String get textStylePlain => 'Plain';

  @override
  String get fontBricolage => 'Bricolage';

  @override
  String get fontDmSans => 'DM Sans';

  @override
  String get fontBebas => 'Impact';

  @override
  String get fontAnton => 'Poster';

  @override
  String get fontBangers => 'Comic';

  @override
  String get fontLuckiest => 'Cartoon';

  @override
  String get fontMarker => 'Marker';

  @override
  String get fontPacifico => 'Script';

  @override
  String get fontLobster => 'Retro';

  @override
  String get fontPressStart => 'Pixel';

  @override
  String get fontMono => 'Mono';

  @override
  String get motionNone => 'None';

  @override
  String get motionBounce => 'Bounce';

  @override
  String get motionPulse => 'Pulse';

  @override
  String get motionJelly => 'Jelly';

  @override
  String get motionShake => 'Shake';

  @override
  String get motionSwing => 'Swing';

  @override
  String get motionSpin => 'Spin';

  @override
  String get motionFloat => 'Float';

  @override
  String get motionZoom => 'Zoom';

  @override
  String get motionRainbow => 'Rainbow';

  @override
  String get motionTypewriter => 'Typewriter';

  @override
  String get motionBlink => 'Blink';

  @override
  String get fxBoing => 'Boing';

  @override
  String get fxPop => 'Pop';

  @override
  String get fxDing => 'Ding';

  @override
  String get fxCoin => 'Coin';

  @override
  String get fxTada => 'Tada';

  @override
  String get fxBuzzer => 'Buzzer';

  @override
  String get fxSadTrombone => 'Wah wah';

  @override
  String get fxLaser => 'Laser';

  @override
  String get fxWhoosh => 'Whoosh';

  @override
  String get fxDrumroll => 'Drumroll';

  @override
  String get fxSlide => 'Slide';

  @override
  String get fxAlarm => 'Alarm';

  @override
  String get fxCrickets => 'Crickets';

  @override
  String get fxHeartbeat => 'Heartbeat';

  @override
  String get fxApplause => 'Applause';

  @override
  String get pvEmpty => 'The pack is empty.';

  @override
  String pvDocMin(int min, int n) {
    return 'WhatsApp’s docs ask for $min stickers ($n here): if WhatsApp refuses, add one or two.';
  }

  @override
  String pvMin(int min, int missing) {
    return 'WhatsApp needs at least $min stickers: add $missing more.';
  }

  @override
  String pvMax(int max, int n) {
    return 'Maximum $max stickers per pack (currently $n).';
  }

  @override
  String get pvNeedName => 'The pack needs a name.';

  @override
  String get pvNameLong => 'The pack name is over 128 characters.';

  @override
  String get pvNeedAuthor => 'Enter an author name.';

  @override
  String get pvAuthorLong => 'The author name is over 128 characters.';

  @override
  String get pvBadId => 'Invalid pack identifier.';

  @override
  String get pvTrayMissing => 'The pack icon is missing.';

  @override
  String pvTrayHeavy(String size) {
    return 'The pack icon weighs $size (WhatsApp’s docs say 50 KB).';
  }

  @override
  String get pvTraySquare => 'The pack icon must be square (24 to 512 px).';

  @override
  String pvSticker(int n) {
    return 'Sticker $n';
  }

  @override
  String pvFileMissing(String label) {
    return '$label: file not found.';
  }

  @override
  String pvNotWebp(String label) {
    return '$label: not a valid WebP.';
  }

  @override
  String pvWrongSize(String label, int w, int h) {
    return '$label: ${w}x$h px instead of 512x512.';
  }

  @override
  String pvAnimHeavy(String label, String size) {
    return '$label: $size, WhatsApp refuses animated stickers over 500 KB.';
  }

  @override
  String pvFrameShort(String label) {
    return '$label: a frame lasts under 8 ms.';
  }

  @override
  String pvAnimLong(String label, String secs) {
    return '$label: $secs s animation (max 10 s).';
  }

  @override
  String pvStaticHeavy(String label, String size) {
    return '$label: $size, WhatsApp refuses still stickers over 100 KB.';
  }

  @override
  String pvEmojiCount(String label) {
    return '$label: it needs 1 to 3 emojis.';
  }

  @override
  String pvEmojiPick(String label) {
    return '$label: pick emojis so it shows up in WhatsApp search.';
  }

  @override
  String pvSoundNotConverted(String label) {
    return '$label: sound not converted, it will be muted in WhatsApp.';
  }

  @override
  String pvSoundBad(String label, String error) {
    return '$label: sound not compliant ($error), muted in WhatsApp.';
  }

  @override
  String get pvUnreadable => 'unreadable';

  @override
  String get pvMixed =>
      'The pack mixes animated and still stickers: save it again to fix it.';

  @override
  String get pvTip => 'Tip: a fuller pack (6 to 30 stickers) is nicer to use.';

  @override
  String kbUnit(int n) {
    return '$n KB';
  }

  @override
  String get veNormal => 'Normal';

  @override
  String get veChipmunk => 'Chipmunk';

  @override
  String get veGiant => 'Giant';

  @override
  String get veRobot => 'Robot';

  @override
  String get veEcho => 'Echo';

  @override
  String get veMegaphone => 'Megaphone';

  @override
  String get veReverse => 'Reversed';

  @override
  String get kindVoice => 'Voice';

  @override
  String get kindSound => 'Sound';

  @override
  String get kindVideo => 'Video';

  @override
  String get kindFx => 'Effect';

  @override
  String get shareErrType => 'Share an image or a video.';

  @override
  String get shareErrSize => 'Video too large (over 500 MB).';

  @override
  String get shareErrSpace => 'Not enough space on the phone.';

  @override
  String get waErrNotInstalled => 'WhatsApp isn’t installed.';

  @override
  String get waErrInProgress => 'An add is already in progress.';

  @override
  String get waErrAlreadyAdded => 'This pack is already in WhatsApp.';

  @override
  String get waErrPreview =>
      'it reports a problem in the pack (often a sticker that is too heavy). Edit or delete the last sticker you added, then try again.';

  @override
  String packAlreadyFull(int max) {
    return 'The pack already has $max stickers.';
  }

  @override
  String get trayCreateFailed => 'Can’t create the pack icon.';

  @override
  String get videoAndroidOnlyShort => 'Video is not available on this phone';

  @override
  String get stickerUnreadable => 'Unreadable sticker';

  @override
  String get videoEncoderUnavailable => 'Video encoder unavailable';

  @override
  String get noFrameToAnimate => 'No frame to animate.';

  @override
  String get waIosSent => 'Pack sent to WhatsApp. Confirm the add in WhatsApp.';

  @override
  String waIosFailed(String error) {
    return 'Can’t send the pack to WhatsApp: $error';
  }

  @override
  String get waStickersPack => 'WhatsApp';

  @override
  String get waStickersTitle => 'WhatsApp stickers';

  @override
  String get waStickersMine => 'My WhatsApp stickers';

  @override
  String get waSync => 'Sync';

  @override
  String get waSyncIntro => 'Find your old stickers here.';

  @override
  String get waSyncWhy => 'Your phone asks for your permission, only once';

  @override
  String get waSyncHow =>
      'The right folder opens by itself. Tap these two buttons, and you’re back here.';

  @override
  String get waSyncPrivacy =>
      'Stikio reads your stickers, never your messages.';

  @override
  String get waSyncUseFolder => 'Use this folder';

  @override
  String get waSyncAllow => 'Allow';

  @override
  String get waTabRecent => 'Recent';

  @override
  String get waTabPacks => 'Packs';

  @override
  String get waCreated => 'Created';

  @override
  String waPage(int count) {
    return 'Page $count';
  }

  @override
  String get waPagePrevious => 'Previous page';

  @override
  String get waPageNext => 'Next page';

  @override
  String waSoundsLeft(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count sounds stayed in WhatsApp',
      one: '1 sound stayed in WhatsApp',
    );
    return '$_temp0';
  }

  @override
  String get waShareOne => 'Just one sticker';

  @override
  String get waShareTitle => 'Share a sticker';

  @override
  String get waShareStep1 => 'Long-press the sticker, in a chat';

  @override
  String get waShareStep2 => 'The 3 dots, then Share';

  @override
  String get waShareStep3 => 'Stikio, sometimes behind “More”';

  @override
  String get waSelectAll => 'All';

  @override
  String get waSyncWrongFolder =>
      'No stickers in this folder. Keep the one that opens by itself.';

  @override
  String get waSyncCancelled =>
      'Stay on the folder that opens and tap “Use this folder”.';

  @override
  String get waSyncNone => 'No stickers here yet.';

  @override
  String get waSyncUnavailable => 'Your phone can’t open this folder.';

  @override
  String waSyncFailed(String error) {
    return 'Can’t read your stickers: $error';
  }

  @override
  String get waAddTo => 'Add to';

  @override
  String waAddCount(int count) {
    return 'Add $count';
  }

  @override
  String get waImporting => 'Adding stickers';

  @override
  String get waAlreadyHere => 'Already in Stikio';

  @override
  String get waClearSelection => 'Clear selection';
}
