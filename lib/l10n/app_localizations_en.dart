// ignore: unused_import
import 'package:intl/intl.dart' as intl;
import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get commonCancel => 'Cancel';

  @override
  String get commonDelete => 'Delete';

  @override
  String get commonSave => 'Save';

  @override
  String get commonClose => 'Close';

  @override
  String get commonCreate => 'Create';

  @override
  String get commonRename => 'Rename';

  @override
  String get commonConfirm => 'Confirm';

  @override
  String get commonSet => 'Set';

  @override
  String get commonNone => 'None';

  @override
  String get commonExport => 'Export';

  @override
  String get commonOverwrite => 'OVERWRITE';

  @override
  String get commonSaveChanges => 'SAVE CHANGES';

  @override
  String get mainGallery => 'Gallery';

  @override
  String get mainTools => 'Tools';

  @override
  String get mainSave => 'Save';

  @override
  String get mainExport => 'Export';

  @override
  String get mainEdit => 'Edit';

  @override
  String get mainEnterPrompt => 'Enter Prompt';

  @override
  String get mainHelp => 'Help';

  @override
  String get mainAuthError => 'Authentication error: please check API settings';

  @override
  String get mainSettings => 'Settings';

  @override
  String get mainSavePreset => 'Save Preset';

  @override
  String get mainPresetName => 'Preset Name';

  @override
  String get mainAdvancedSettings => 'Advanced Settings';

  @override
  String get mainExitConfirmation => 'Are you sure you want to exit?';

  @override
  String get settingsApiSettings => 'API Settings';

  @override
  String get settingsGeneralSettings => 'General Settings';

  @override
  String get settingsUiSettings => 'UI Settings';

  @override
  String get settingsExport => 'Export';

  @override
  String get settingsSecurity => 'Security';

  @override
  String get settingsDemoMode => 'Guest Mode';

  @override
  String get settingsLinks => 'Links';

  @override
  String get settingsLanguage => 'Language';

  @override
  String get settingsApiKeyLabel => 'NovelAI API Key';

  @override
  String get settingsApiKeyHint => 'pst-xxxx...';

  @override
  String get settingsAutoSave => 'Auto-Save Images';

  @override
  String get settingsAutoSaveDesc =>
      'Automatically save all generated images to the output folder';

  @override
  String get settingsSmartStyleImport => 'Smart Style Import';

  @override
  String get settingsSmartStyleImportDesc =>
      'Strip style tags from imported prompts and restore style selections instead';

  @override
  String get settingsCharInsertTarget => 'Add Saved Characters To Editor';

  @override
  String get settingsCharInsertTargetDesc =>
      'Picking a saved character from the prompt box adds a character card instead of inserting its tags into the main prompt';

  @override
  String get settingsRememberSession => 'Remember Session';

  @override
  String get settingsRememberSessionDesc =>
      'Auto-save your prompt, settings, and references for crash recovery';

  @override
  String get settingsPersistCascadePreviews => 'Persist cascade beat images';

  @override
  String get settingsPersistCascadePreviewsDesc =>
      'Save each beat\'s last generated image to disk and restore it when you reopen that cascade. Off by default.';

  @override
  String get settingsImg2ImgImportPrompt => 'Img2Img Import Prompt';

  @override
  String get settingsImg2ImgImportPromptDesc =>
      'Auto-fill img2img prompt when selecting a source image with metadata';

  @override
  String get settingsSaveToAlbum => 'Save to Album';

  @override
  String get settingsSaveToAlbumDesc =>
      'Auto-add new generations to this album';

  @override
  String get settingsEditButton => 'Edit Button';

  @override
  String get settingsEditButtonDesc =>
      'Show the edit/inpainting button on the image viewer';

  @override
  String get settingsDirectorRefShelf => 'Director Reference Shelf';

  @override
  String get settingsDirectorRefShelfDesc =>
      'Show the reference image shelf on the main screen';

  @override
  String get settingsVibeTransferShelf => 'Vibe Transfer Shelf';

  @override
  String get settingsVibeTransferShelfDesc =>
      'Show the vibe transfer shelf on the main screen';

  @override
  String get settingsCharEditorMode => 'Character Editor Mode';

  @override
  String get settingsCharEditorModeDesc =>
      'Use the expanded character editor in the settings panel instead of the compact shelf';

  @override
  String get settingsThemeBuilder => 'Theme Builder';

  @override
  String get settingsStripMetadata => 'Strip Metadata on Export';

  @override
  String get settingsStripMetadataDesc =>
      'Remove generation data (prompt, settings) from exported images';

  @override
  String get settingsPinLock => 'PIN Lock';

  @override
  String get settingsPinLockDesc =>
      'Require a PIN (4-8 digits) to open the app';

  @override
  String get settingsLockOnResume => 'Lock on Resume';

  @override
  String get settingsLockOnResumeDesc =>
      'Re-lock app when returning from background';

  @override
  String get settingsBiometricUnlock => 'Biometric Unlock';

  @override
  String get settingsBiometricUnlockDesc => 'Use fingerprint or face unlock';

  @override
  String get settingsBiometricsUnavailable =>
      'Biometrics not available on this device';

  @override
  String get settingsSetPin => 'Set PIN';

  @override
  String get settingsPinDigitsHint => '4-8 digits';

  @override
  String get settingsPinMustBeDigits => 'PIN must be 4-8 digits';

  @override
  String get settingsPinsDoNotMatch => 'PINs do not match';

  @override
  String get settingsEnterCurrentPin => 'Enter Current PIN';

  @override
  String get settingsEnterPinHint => 'Enter PIN';

  @override
  String get settingsIncorrectPin => 'Incorrect PIN';

  @override
  String get settingsDemoModeDesc =>
      'For when someone\'s looking. Shows only your Guest List and puts your own work away';

  @override
  String get settingsSelectDemoImages => 'Edit Guest List';

  @override
  String get settingsTagSuggestionsHidden =>
      'Tag suggestions are hidden while Guest Mode is on';

  @override
  String get settingsPositivePrefix => 'Positive Prefix';

  @override
  String get settingsNegativePrefix => 'Negative Prefix';

  @override
  String get settingsEditPositivePrefix => 'Edit Positive Prefix';

  @override
  String get settingsEditNegativePrefix => 'Edit Negative Prefix';

  @override
  String get settingsDemoPrefixes => 'Guest Prompt Tags';

  @override
  String get settingsNotSet => '(not set)';

  @override
  String get settingsGithubRepository => 'GitHub Repository';

  @override
  String get settingsGithubPlaceholder => 'GitHub link placeholder';

  @override
  String get galleryTitle => 'Gallery';

  @override
  String get galleryDemoTitle => 'Gallery (Guest)';

  @override
  String get gallerySearchTags => 'Search Tags...';

  @override
  String gallerySelectedCount(int count) {
    return '$count Selected';
  }

  @override
  String get galleryDeselectAll => 'Deselect all';

  @override
  String get gallerySelectAll => 'Select all';

  @override
  String get galleryFavoritesFilter => 'Favorites filter';

  @override
  String get gallerySort => 'Sort';

  @override
  String get gallerySelectMode => 'Select mode';

  @override
  String galleryColumnsCount(int count) {
    return '$count columns';
  }

  @override
  String get gallerySortDateNewest => 'Date (Newest)';

  @override
  String get gallerySortDateOldest => 'Date (Oldest)';

  @override
  String get gallerySortNameAZ => 'Name (A-Z)';

  @override
  String get gallerySortNameZA => 'Name (Z-A)';

  @override
  String get gallerySortSizeLargest => 'Size (Largest)';

  @override
  String get gallerySortSizeSmallest => 'Size (Smallest)';

  @override
  String get galleryNoDemoImages => 'Your Guest List is empty';

  @override
  String get galleryNoFavorites => 'No Favorites';

  @override
  String get galleryNoImagesInAlbum => 'No Images in Album';

  @override
  String get galleryNoImagesFound => 'No Images Found';

  @override
  String get galleryAll => 'All';

  @override
  String galleryCopiedCount(int count) {
    return '$count Copied';
  }

  @override
  String galleryImagesCopiedCount(int count) {
    return '$count Images Copied';
  }

  @override
  String galleryPasteInto(String name) {
    return 'Paste Into $name';
  }

  @override
  String galleryPastedIntoAlbum(int count, String name) {
    return '$count images pasted into $name';
  }

  @override
  String get galleryClearClipboard => 'Clear Clipboard';

  @override
  String get galleryNewAlbum => 'New Album';

  @override
  String get galleryAlbumName => 'Album Name';

  @override
  String get galleryRenameAlbum => 'Rename Album';

  @override
  String get galleryAddToAlbum => 'Add to Album';

  @override
  String galleryDeleteCount(int count) {
    return 'Delete $count images?';
  }

  @override
  String get galleryCannotUndo => 'This cannot be undone.';

  @override
  String galleryDeleteFailed(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Could not delete $count images. They may be open in another app or write-protected.',
      one:
          'Could not delete the image. It may be open in another app or write-protected.',
    );
    return '$_temp0';
  }

  @override
  String get galleryCompare => 'Compare';

  @override
  String get galleryCopy => 'Copy';

  @override
  String get galleryCopiedToClipboard => 'Copied to clipboard';

  @override
  String get galleryPinControls => 'Keep controls visible';

  @override
  String get galleryUnpinControls => 'Auto-hide controls';

  @override
  String get galleryShare => 'Share';

  @override
  String get galleryPaste => 'Paste';

  @override
  String get galleryAlbum => 'Album';

  @override
  String get galleryFavorite => 'Favorite';

  @override
  String gallerySavedToDeviceCount(int saved, int total) {
    return 'Saved $saved/$total to device gallery';
  }

  @override
  String galleryExportDialogTitle(int count) {
    return 'Export $count Images';
  }

  @override
  String galleryExportedToFolder(int count, String folder) {
    return 'Exported $count images to $folder';
  }

  @override
  String galleryExportFailed(String error) {
    return 'Export failed: $error';
  }

  @override
  String galleryImagesCopied(int count) {
    return '$count images copied';
  }

  @override
  String galleryImagesPasted(int count) {
    return '$count images pasted';
  }

  @override
  String get galleryDeleteImage => 'Delete Image?';

  @override
  String get gallerySavedToDevice => 'Saved to device gallery';

  @override
  String get galleryExportImageDialog => 'Export Image';

  @override
  String gallerySavedTo(String name) {
    return 'Saved to $name';
  }

  @override
  String get galleryToggleFavorite => 'Toggle favorite';

  @override
  String get galleryExportImage => 'Export image';

  @override
  String get galleryDeleteImageTooltip => 'Delete image';

  @override
  String get galleryNoPrompt => 'No Prompt';

  @override
  String get galleryNoMetadata => 'No Metadata';

  @override
  String get galleryPrompt => 'Prompt';

  @override
  String get galleryImg2img => 'IMG2IMG';

  @override
  String get galleryCharRef => 'Char Ref';

  @override
  String get galleryVibe => 'Vibe';

  @override
  String get gallerySlideshow => 'Slideshow';

  @override
  String get galleryAddedAsCharRef => 'Added as character reference';

  @override
  String get galleryAddedAsVibe => 'Added as vibe transfer';

  @override
  String galleryVibeTransferFailed(String error) {
    return 'Vibe transfer failed: $error';
  }

  @override
  String get galleryScale => 'Scale';

  @override
  String get gallerySteps => 'Steps';

  @override
  String get gallerySampler => 'Sampler';

  @override
  String get gallerySeed => 'Seed';

  @override
  String get galleryResolution => 'Res';

  @override
  String get galleryEnhance => 'Enhance';

  @override
  String get galleryDirectorTools => 'Director';

  @override
  String get galleryImport => 'Import Images';

  @override
  String get galleryImporting => 'Importing...';

  @override
  String galleryImportProgress(int current, int total) {
    return 'Importing $current/$total...';
  }

  @override
  String get galleryImportPreparing => 'Preparing...';

  @override
  String galleryImportSuccess(int count, int metadata) {
    return 'Imported $count images ($metadata with NovelAI metadata)';
  }

  @override
  String galleryImportConverted(int count, int converted) {
    return 'Imported $count images ($converted converted to PNG)';
  }

  @override
  String galleryImportFailed(String error) {
    return 'Import failed: $error';
  }

  @override
  String get panelAdvancedSettings => 'Advanced Settings';

  @override
  String get panelDimensions => 'Dimensions';

  @override
  String get panelSeed => 'Seed';

  @override
  String get panelCustom => 'Custom';

  @override
  String get panelSteps => 'Steps';

  @override
  String get panelScale => 'Scale';

  @override
  String get panelSampler => 'Sampler';

  @override
  String get panelPostProcessing => 'Post-Processing';

  @override
  String get panelStyles => 'Styles';

  @override
  String get modelStepsRemembered =>
      'Steps and CFG are remembered per model (V4.5 / V5)';

  @override
  String get panelManageStyles => 'Manage Styles';

  @override
  String get panelEnabled => 'Enabled';

  @override
  String get panelNoStylesDefined => 'No Styles Defined';

  @override
  String get panelNegativePrompt => 'Negative Prompt';

  @override
  String get panelPresets => 'Presets';

  @override
  String get panelNoPresetsSaved => 'No Presets Saved';

  @override
  String get panelDeletePreset => 'Delete Preset';

  @override
  String panelDeletePresetConfirm(String name) {
    return 'Delete \"$name\"?';
  }

  @override
  String get panelSaveToAlbum => 'Save to Album';

  @override
  String get panelNew => 'New';

  @override
  String get panelNewAlbum => 'New Album';

  @override
  String get panelAlbumName => 'Album Name';

  @override
  String get resNormalPortrait => 'Normal Portrait';

  @override
  String get resNormalLandscape => 'Normal Landscape';

  @override
  String get resNormalSquare => 'Normal Square';

  @override
  String get resLargePortrait => 'Large Portrait';

  @override
  String get resLargeLandscape => 'Large Landscape';

  @override
  String get resLargeSquare => 'Large Square';

  @override
  String get resWallpaperPortrait => 'Wallpaper Portrait';

  @override
  String get resWallpaperLandscape => 'Wallpaper Landscape';

  @override
  String get toolsHub => 'Tools Hub';

  @override
  String get toolsTitle => 'Tools';

  @override
  String get toolsWildcards => 'Wildcards';

  @override
  String get toolsTagLibrary => 'Tag Library';

  @override
  String get toolsPresets => 'Presets';

  @override
  String get toolsStyles => 'Styles';

  @override
  String get toolsReferences => 'References';

  @override
  String get toolsCascadeEditor => 'Cascade Editor';

  @override
  String get toolsImg2imgEditor => 'IMG2IMG Editor';

  @override
  String get toolsSlideshow => 'Slideshow';

  @override
  String get toolsPacks => 'Packs';

  @override
  String get toolsTheme => 'Theme';

  @override
  String get toolsSettings => 'Settings';

  @override
  String get helpTitle => 'NAIWeaver';

  @override
  String get helpShortcuts => 'Shortcuts';

  @override
  String get helpFeatures => 'Features';

  @override
  String get helpShortcutWildcard => 'Random line from wildcards/name.txt';

  @override
  String get helpShortcutWildcardBrowse => 'Browse wildcard file to insert';

  @override
  String get helpShortcutHoldDismiss => 'Dismiss tag suggestion';

  @override
  String get helpShortcutFavorites => 'Show all favorite tags';

  @override
  String get helpShortcutFavCategories => 'Favorites by category';

  @override
  String get helpShortcutArtistPrefix => 'Filter tag suggestions to artists';

  @override
  String get helpShortcutSourceAction => 'Character performing action';

  @override
  String get helpShortcutTargetAction => 'Character receiving action';

  @override
  String get helpShortcutMutualAction => 'Shared action between characters';

  @override
  String get helpShortcutEnter => 'Generate (or select tag suggestion)';

  @override
  String get helpShortcutDragDrop => 'Import generation settings';

  @override
  String get helpFeatureGallery => 'Gallery';

  @override
  String get helpFeatureGalleryDesc =>
      'Browse, favorite, compare, and album-sort outputs';

  @override
  String get helpFeatureWildcards => 'Wildcards';

  @override
  String get helpFeatureWildcardsDesc =>
      '__pattern__ random substitution from text files';

  @override
  String get helpFeatureStyles => 'Styles';

  @override
  String get helpFeatureStylesDesc =>
      'Auto-inject prefix/suffix/negative into prompts';

  @override
  String get helpFeaturePresets => 'Presets';

  @override
  String get helpFeaturePresetsDesc =>
      'Save & restore full generation configurations';

  @override
  String get helpFeatureDirectorRef => 'Director Reference';

  @override
  String get helpFeatureDirectorRefDesc =>
      'Guide character/style appearance with ref images';

  @override
  String get helpFeatureVibeTransfer => 'Vibe Transfer';

  @override
  String get helpFeatureVibeTransferDesc =>
      'Influence composition & mood with ref images';

  @override
  String get helpFeatureCascade => 'Cascade';

  @override
  String get helpFeatureCascadeDesc => 'Multi-beat sequential scene generation';

  @override
  String get helpFeatureImg2img => 'IMG2IMG';

  @override
  String get helpFeatureImg2imgDesc =>
      'Edit/refine images with inpainting & variation';

  @override
  String get helpFeatureThemes => 'Themes';

  @override
  String get helpFeatureThemesDesc => 'Customize all colors, fonts, and scale';

  @override
  String get helpFeaturePacks => 'Packs';

  @override
  String get helpFeaturePacksDesc =>
      'Export/import presets, styles, wildcards as .vpack';

  @override
  String get wildcardManager => 'WILDCARD MANAGER';

  @override
  String get wildcardManageDesc => 'MANAGE AND EDIT YOUR WILDCARD FILES';

  @override
  String get wildcardFiles => 'FILES';

  @override
  String get wildcardNew => 'NEW WILDCARD';

  @override
  String get wildcardSelectOrCreate => 'SELECT OR CREATE A WILDCARD FILE';

  @override
  String get wildcardValidateTags => 'VALIDATE TAGS';

  @override
  String wildcardRecognized(int valid, int total) {
    return '$valid/$total RECOGNIZED';
  }

  @override
  String get wildcardClear => 'CLEAR';

  @override
  String get wildcardStartTyping => 'START TYPING TAGS...';

  @override
  String wildcardUnrecognized(int count) {
    return '$count UNRECOGNIZED';
  }

  @override
  String get wildcardCreateTitle => 'CREATE WILDCARD';

  @override
  String get wildcardFileName => 'FILE NAME';

  @override
  String get wildcardHelp => 'WILDCARD HELP';

  @override
  String get wildcardHelpTitle => 'WILDCARD HELP';

  @override
  String get wildcardHelpRandom =>
      '__name__ picks a random line from that wildcard file';

  @override
  String get wildcardHelpDotSyntax => 'Use dots for multi-word names';

  @override
  String get wildcardHelpBrowse =>
      'Type __ to browse and insert a wildcard from autocomplete';

  @override
  String get wildcardHelpNesting => 'Nesting';

  @override
  String get wildcardHelpNestingDesc =>
      'Wildcards can reference other wildcards (up to 5 levels deep)';

  @override
  String get wildcardHelpTip =>
      'Drag to reorder files — the order is used in autocomplete';

  @override
  String get wildcardMode => 'MODE';

  @override
  String get wildcardModeRandom => 'RANDOM';

  @override
  String get wildcardModeRandomDesc =>
      'Picks a random line each time the wildcard is used';

  @override
  String get wildcardModeSequential => 'SEQUENTIAL';

  @override
  String get wildcardModeSequentialDesc =>
      'Cycles through lines in order, looping back to the start';

  @override
  String get wildcardModeShuffle => 'SHUFFLE';

  @override
  String get wildcardModeShuffleDesc =>
      'Shuffles all lines randomly, then cycles through without repeats';

  @override
  String get wildcardModeWeighted => 'WEIGHTED';

  @override
  String get wildcardModeWeightedDesc =>
      'Uses weight syntax (e.g. 10::option) to bias selection probability';

  @override
  String get wildcardHelpFavorites =>
      'Favorited wildcards appear with a gold outline in tag completion';

  @override
  String get wildcardDeleteTitle => 'DELETE WILDCARD';

  @override
  String wildcardDeleteConfirm(String name) {
    return 'Are you sure you want to delete \'\'$name\'\'?';
  }

  @override
  String get wildcardRenameTitle => 'RENAME WILDCARD';

  @override
  String get wildcardRenameExists => 'A wildcard with this name already exists';

  @override
  String get tagLibTitle => 'TAG LIBRARY';

  @override
  String get tagLibPreviewSettings => 'PREVIEW SETTINGS';

  @override
  String get tagLibAddTag => 'ADD TAG';

  @override
  String get tagLibSearchTags => 'SEARCH TAGS...';

  @override
  String get tagLibAll => 'ALL';

  @override
  String get tagLibFavorites => 'FAVORITES';

  @override
  String get tagLibImages => 'IMAGES';

  @override
  String get tagLibSort => 'SORT:';

  @override
  String get tagLibSortCountDesc => 'COUNT ↓';

  @override
  String get tagLibSortCountAsc => 'COUNT ↑';

  @override
  String get tagLibSortAZ => 'A-Z';

  @override
  String get tagLibSortZA => 'Z-A';

  @override
  String get tagLibSortFavsFirst => 'FAVS FIRST';

  @override
  String tagLibTagCount(int count) {
    return '$count TAGS';
  }

  @override
  String get tagLibDeleteTag => 'DELETE TAG';

  @override
  String tagLibRemoveConfirm(String tag) {
    return 'REMOVE \'$tag\' FROM LIBRARY?';
  }

  @override
  String get tagLibTestTag => 'TEST TAG';

  @override
  String get tagLibAddNewTag => 'ADD NEW TAG';

  @override
  String get tagLibTagName => 'TAG NAME';

  @override
  String get tagLibCount => 'COUNT';

  @override
  String get tagLibAddTagBtn => 'ADD TAG';

  @override
  String get tagLibDeleteExample => 'DELETE EXAMPLE';

  @override
  String get tagLibDeleteExampleConfirm => 'DELETE THIS VISUAL EXAMPLE?';

  @override
  String tagLibTesting(String tag) {
    return 'TESTING: $tag';
  }

  @override
  String get tagLibGeneratingPreview => 'GENERATING PREVIEW...';

  @override
  String get tagLibGenerationFailed => 'GENERATION FAILED';

  @override
  String get tagLibExampleSaved => 'EXAMPLE SAVED';

  @override
  String get tagLibSaveAsExample => 'SAVE AS EXAMPLE';

  @override
  String get tagLibPreviewSettingsTitle => 'PREVIEW SETTINGS';

  @override
  String get tagLibPositivePromptBase => 'POSITIVE PROMPT (BASE)';

  @override
  String get tagLibNegativePrompt => 'NEGATIVE PROMPT';

  @override
  String get tagLibSampler => 'SAMPLER';

  @override
  String get tagLibSteps => 'STEPS';

  @override
  String get tagLibWidth => 'WIDTH';

  @override
  String get tagLibHeight => 'HEIGHT';

  @override
  String get tagLibScale => 'SCALE';

  @override
  String get tagLibSeed => 'SEED';

  @override
  String get tagLibRandom => 'RANDOM';

  @override
  String get presetManager => 'PRESET MANAGER';

  @override
  String get presetManageDesc => 'MANAGE AND EDIT YOUR GENERATION PRESETS';

  @override
  String get presetList => 'PRESETS';

  @override
  String get presetNew => 'NEW PRESET';

  @override
  String presetCharsInfo(int chars, int ints) {
    return '$chars CHARS, $ints INTS';
  }

  @override
  String presetCharsRefsInfo(int chars, int ints, int refs) {
    return '$chars CHARS, $ints INTS, $refs REFS';
  }

  @override
  String get presetSelectToEdit => 'SELECT A PRESET TO EDIT';

  @override
  String get presetIdentity => 'IDENTITY';

  @override
  String get presetName => 'NAME';

  @override
  String get presetPrompts => 'PROMPTS';

  @override
  String get presetPrompt => 'PROMPT';

  @override
  String get presetNegativePrompt => 'NEGATIVE PROMPT';

  @override
  String get presetGenSettings => 'GENERATION SETTINGS';

  @override
  String get presetWidth => 'WIDTH';

  @override
  String get presetHeight => 'HEIGHT';

  @override
  String get presetScale => 'SCALE';

  @override
  String get presetSteps => 'STEPS';

  @override
  String get presetSampler => 'SAMPLER';

  @override
  String get presetCharsAndInteractions => 'CHARACTERS & INTERACTIONS';

  @override
  String get presetNoChars => 'NO CHARACTERS SAVED IN THIS PRESET';

  @override
  String presetCharacterN(int n) {
    return 'CHARACTER $n';
  }

  @override
  String get presetInteractions => 'INTERACTIONS';

  @override
  String get presetReferences => 'REFERENCES';

  @override
  String get presetNoRefs => 'NO REFERENCES SAVED IN THIS PRESET';

  @override
  String get presetProcessing => 'PROCESSING...';

  @override
  String get presetAddReference => 'ADD REFERENCE';

  @override
  String get presetDeleteTitle => 'DELETE PRESET';

  @override
  String presetDeleteConfirm(String name) {
    return 'ARE YOU SURE YOU WANT TO DELETE \'\'$name\'\'?';
  }

  @override
  String get presetOverwriteTitle => 'OVERWRITE PRESET';

  @override
  String presetOverwriteConfirm(String name) {
    return 'A PRESET WITH THE NAME \'\'$name\'\' ALREADY EXISTS. OVERWRITE?';
  }

  @override
  String get styleEditor => 'STYLE EDITOR';

  @override
  String get styleManageDesc => 'MANAGE PROMPT SNIPPETS AND STYLE TAGS';

  @override
  String get styleList => 'STYLES';

  @override
  String get styleNew => 'NEW STYLE';

  @override
  String get styleResetDefaults => 'Reset styles to defaults';

  @override
  String get styleSelectToEdit => 'SELECT A STYLE TO EDIT';

  @override
  String get styleIdentity => 'IDENTITY';

  @override
  String get styleName => 'NAME';

  @override
  String get styleDefaultOnLaunch => 'DEFAULT ON LAUNCH';

  @override
  String get styleTargetPrompt => 'TARGET PROMPT';

  @override
  String get stylePositive => 'POSITIVE';

  @override
  String get styleNegative => 'NEGATIVE';

  @override
  String get styleNegativeContent => 'NEGATIVE CONTENT';

  @override
  String get stylePositiveContent => 'POSITIVE CONTENT';

  @override
  String get styleContent => 'CONTENT';

  @override
  String get stylePlacement => 'PLACEMENT';

  @override
  String get styleBeginningPrefix => 'BEGINNING (PREFIX)';

  @override
  String get styleEndSuffix => 'END (SUFFIX)';

  @override
  String get styleDeleteTitle => 'DELETE STYLE';

  @override
  String styleDeleteConfirm(String name) {
    return 'ARE YOU SURE YOU WANT TO DELETE \'\'$name\'\'?';
  }

  @override
  String get styleSaveAsNew => 'SAVE AS NEW';

  @override
  String get styleWorksWith => 'WORKS WITH';

  @override
  String panelStylesHidden(int count, String model) {
    return '$count styles hidden (made for $model)';
  }

  @override
  String get styleRenderOverride => 'APPLY CUSTOM STEPS AND CFG FOR THIS STYLE';

  @override
  String get styleSteps => 'STEPS';

  @override
  String get styleCfg => 'CFG (GUIDANCE)';

  @override
  String get styleOverwriteTitle => 'OVERWRITE STYLE';

  @override
  String styleOverwriteConfirm(String name) {
    return 'A STYLE WITH THE NAME \'\'$name\'\' ALREADY EXISTS. OVERWRITE?';
  }

  @override
  String get refPreciseReferences => 'PRECISE REFERENCES';

  @override
  String get refVibeTransfer => 'VIBE TRANSFER';

  @override
  String get refDialogCancel => 'CANCEL';

  @override
  String get refDialogSave => 'SAVE';

  @override
  String get refNameHint => 'NAME';

  @override
  String get refClearAll => 'CLEAR ALL';

  @override
  String get refSavedSection => 'SAVED';

  @override
  String get refSaveReference => 'SAVE REFERENCE';

  @override
  String refReferenceCount(int count) {
    return '$count REFERENCES';
  }

  @override
  String get refNoReferencesAdded => 'NO REFERENCES ADDED';

  @override
  String get refEmptyDescription =>
      'Upload reference images to maintain character\nappearance or artistic style across generations.';

  @override
  String get refAddReference => 'ADD REFERENCE';

  @override
  String get refEditorTitle => 'REFERENCE EDITOR';

  @override
  String get refTypeLabel => 'REFERENCE TYPE';

  @override
  String get refStrength => 'STRENGTH';

  @override
  String get refFidelity => 'FIDELITY';

  @override
  String get refStrengthShort => 'STR';

  @override
  String get refFidelityShort => 'FID';

  @override
  String get refTypeCharacter => 'CHARACTER';

  @override
  String get refTypeStyle => 'STYLE';

  @override
  String get refTypeCharAndStyle => 'CHAR & STYLE';

  @override
  String get refTypeOutfit => 'OUTFIT';

  @override
  String get refPreferSameOutfit => 'PREFER SAME OUTFIT';

  @override
  String get refOutfitV5Only =>
      'Outfit references are V5 only — kept, but not sent on V4.5.';

  @override
  String get refSaveVibe => 'SAVE VIBE';

  @override
  String get refVibeTransfers => 'VIBE TRANSFERS';

  @override
  String refVibeCount(int count) {
    return '$count VIBES';
  }

  @override
  String get refNoVibesAdded => 'NO VIBES ADDED';

  @override
  String get refVibeEmptyDescription =>
      'Upload reference images to transfer artistic\nstyle and mood to your generations.';

  @override
  String get refAddVibe => 'ADD VIBE';

  @override
  String get refVibeLabel => 'VIBE';

  @override
  String get refVibeEditorTitle => 'VIBE EDITOR';

  @override
  String get refInfoExtracted => 'INFO EXTRACTED';

  @override
  String get refInfoExtractedShort => 'INF';

  @override
  String get refApiKeyMissing => 'API key missing or invalid';

  @override
  String refVibeEncodeFailed(String error) {
    return 'Failed to encode vibe: $error';
  }

  @override
  String get refLoadSaved => 'LOAD SAVED';

  @override
  String get refPickImage => 'PICK IMAGE';

  @override
  String get refBrowseFiles => 'BROWSE FILES';

  @override
  String get refNoSavedRefs => 'NO SAVED REFERENCES';

  @override
  String refLibraryUnreadable(String path) {
    return 'The saved library could not be read, so changes to it won\'t be saved this session. A backup was kept at $path';
  }

  @override
  String get refLibraryUnreadableNoBackup =>
      'The saved library could not be read, so changes to it won\'t be saved this session.';

  @override
  String refLibraryIndexMissing(String path) {
    return 'The saved library\'s index file is missing but its image folder is not empty, so the library is read-only this session and nothing in it will be deleted. Restore index.json or move the images out of $path';
  }

  @override
  String refLibrarySaveFailed(String error) {
    return 'Could not save the reference library: $error';
  }

  @override
  String get refExportImage => 'Export original image';

  @override
  String get refSearchHint => 'Search name or tag';

  @override
  String get refClearFilters => 'Clear search and tag filters';

  @override
  String get refNoMatches => 'Nothing matches this search';

  @override
  String get refEditSaved => 'EDIT NAME & TAGS';

  @override
  String get refEditSavedReference => 'EDIT NAME, TYPE & TAGS';

  @override
  String get refTagsLabel => 'TAGS';

  @override
  String get refAddTagHint => 'Add tags, separated by commas or Enter';

  @override
  String get packTitle => 'NAIWEAVER PACKS';

  @override
  String get packDesc =>
      'Export and import presets, styles, and wildcards as .vpack files.';

  @override
  String get packExportLabel => 'EXPORT PACK';

  @override
  String get packExportDesc => 'Bundle presets, styles, and wildcards';

  @override
  String get packImportLabel => 'IMPORT PACK';

  @override
  String get packImportDesc => 'Load a .vpack file';

  @override
  String get packGalleryExport => 'GALLERY EXPORT';

  @override
  String get packGalleryExportDesc =>
      'Export gallery images as a ZIP file, organized by album folders.';

  @override
  String get packExportGalleryZip => 'EXPORT GALLERY AS ZIP';

  @override
  String get packExportGalleryZipDesc => 'Preserve album hierarchy in folders';

  @override
  String get packImportDialogTitle => 'Import NAIWeaver Pack';

  @override
  String packFailedRead(String error) {
    return 'Failed to read pack: $error';
  }

  @override
  String get packExportDialogTitle => 'EXPORT PACK';

  @override
  String get packName => 'PACK NAME';

  @override
  String get packDescriptionOptional => 'DESCRIPTION (OPTIONAL)';

  @override
  String packPresetsSection(int selected, int total) {
    return 'PRESETS ($selected/$total)';
  }

  @override
  String packStylesSection(int selected, int total) {
    return 'STYLES ($selected/$total)';
  }

  @override
  String packWildcardsSection(int selected, int total) {
    return 'WILDCARDS ($selected/$total)';
  }

  @override
  String packSavedRefsSection(int selected, int total) {
    return 'SAVED REFERENCES ($selected/$total)';
  }

  @override
  String packSavedVibesSection(int selected, int total) {
    return 'SAVED VIBES ($selected/$total)';
  }

  @override
  String packCharacterPresetsSection(int selected, int total) {
    return 'CHARACTER PRESETS ($selected/$total)';
  }

  @override
  String packThemesSection(int selected, int total) {
    return 'THEMES ($selected/$total)';
  }

  @override
  String packAlbumsSection(int selected, int total) {
    return 'ALBUMS ($selected/$total)';
  }

  @override
  String get packSettingsSection => 'APP & JUKEBOX SETTINGS';

  @override
  String get packSettingsItem => 'App & jukebox settings';

  @override
  String get packImportRestartHint =>
      'Imported. Restart the app to fully apply settings and themes.';

  @override
  String get packExportSuccess => 'Pack exported successfully';

  @override
  String packExportFailed(String error) {
    return 'Export failed: $error';
  }

  @override
  String get packImportDialogTitle2 => 'IMPORT PACK';

  @override
  String packImportCount(int count) {
    return 'IMPORT ($count)';
  }

  @override
  String get packImportSuccess => 'Pack imported successfully';

  @override
  String packWrongType(String name) {
    return '\"$name\" is not a .vpack file. Pick a file whose name ends in .vpack.';
  }

  @override
  String packUnreadable(String name) {
    return '\"$name\" could not be read. It is not a NAIWeaver pack, or the file is damaged or incomplete.';
  }

  @override
  String get packReadingTitle => 'READING PACK';

  @override
  String get packReadingHint =>
      'Opening the file. Large packs can take a moment.';

  @override
  String packImportFailed(String error) {
    return 'Import failed: $error';
  }

  @override
  String packImportPartial(String parts) {
    return 'Not imported: $parts. The rest was imported.';
  }

  @override
  String get packExportGalleryTitle => 'EXPORT GALLERY';

  @override
  String get packAlbums => 'ALBUMS';

  @override
  String packUnsortedCount(int count) {
    return 'UNSORTED ($count)';
  }

  @override
  String get packOptions => 'OPTIONS';

  @override
  String get packStripMetadata => 'STRIP METADATA';

  @override
  String get packFavoritesOnly => 'FAVORITES ONLY';

  @override
  String packExportCount(int count) {
    return 'EXPORT ($count)';
  }

  @override
  String get packSaveDialogTitle => 'Save NAIWeaver Pack';

  @override
  String get packExportGalleryZipDialog => 'Export Gallery ZIP';

  @override
  String packExportedToZip(int count) {
    return 'Exported $count images to ZIP';
  }

  @override
  String get themeSelectToEdit => 'SELECT A THEME TO EDIT';

  @override
  String get themeList => 'THEMES';

  @override
  String get themeNew => 'New Theme';

  @override
  String get themeSave => 'SAVE';

  @override
  String get themeReset => 'RESET';

  @override
  String get themePreview => 'PREVIEW';

  @override
  String get themeColors => 'COLORS';

  @override
  String get themeColorBackground => 'Background';

  @override
  String get themeColorSurfaceHigh => 'Surface High';

  @override
  String get themeColorSurfaceMid => 'Surface Mid';

  @override
  String get themeColorTextPrimary => 'Text Primary';

  @override
  String get themeColorTextSecondary => 'Text Secondary';

  @override
  String get themeColorTextTertiary => 'Text Tertiary';

  @override
  String get themeColorTextDisabled => 'Text Disabled';

  @override
  String get themeColorTextMinimal => 'Text Minimal';

  @override
  String get themeColorBorderStrong => 'Border Strong';

  @override
  String get themeColorBorderMedium => 'Border Medium';

  @override
  String get themeColorBorderSubtle => 'Border Subtle';

  @override
  String get themeColorAccent => 'Accent';

  @override
  String get themeColorAccentEdit => 'Accent Edit';

  @override
  String get themeColorAccentSuccess => 'Accent Success';

  @override
  String get themeColorAccentDanger => 'Accent Danger';

  @override
  String get themeColorLogo => 'Logo';

  @override
  String get themeColorCascade => 'Cascade';

  @override
  String get themeReferences => 'REFERENCES';

  @override
  String get themeColorVibeTransfer => 'Vibe Transfer';

  @override
  String get themeColorRefCharacter => 'Ref Character';

  @override
  String get themeColorRefStyle => 'Ref Style';

  @override
  String get themeColorRefCharStyle => 'Ref Char+Style';

  @override
  String get themeColorFavorite => 'Favorite';

  @override
  String get themeColorCharacter => 'Character';

  @override
  String get themeColorPositive => 'Positive';

  @override
  String get themeColorNegative => 'Negative';

  @override
  String get themeFont => 'FONT';

  @override
  String get themeTextScale => 'TEXT SCALE';

  @override
  String get themeHeaderScale => 'HEADER SCALE';

  @override
  String get themeTitleScale => 'TITLE SCALE';

  @override
  String get themeButtonScale => 'BUTTON SCALE';

  @override
  String get themeSmall => 'SMALL';

  @override
  String get themeLarge => 'LARGE';

  @override
  String get themePromptInput => 'PROMPT INPUT';

  @override
  String get themeFontSize => 'FONT SIZE';

  @override
  String get themeHeightLabel => 'HEIGHT';

  @override
  String themeLines(int count) {
    return '$count lines';
  }

  @override
  String get themeBrightMode => 'BRIGHT MODE';

  @override
  String get themeBrightText => 'BRIGHT TEXT';

  @override
  String get themeBrightDesc =>
      'Use brighter text colors for improved readability';

  @override
  String get themePanelLayout => 'PANEL LAYOUT';

  @override
  String get themePanelLayoutDesc =>
      'Drag to reorder Advanced Settings sections';

  @override
  String get themeDeleteTitle => 'DELETE THEME';

  @override
  String themeDeleteConfirm(String name) {
    return 'ARE YOU SURE YOU WANT TO DELETE \'\'$name\'\'?';
  }

  @override
  String get themeNewTitle => 'NEW THEME';

  @override
  String get themeCustomTheme => 'Custom Theme';

  @override
  String get themeThemeName => 'THEME NAME';

  @override
  String themeCreateFailed(String error) {
    return 'Failed to create theme: $error';
  }

  @override
  String get themeSectionModel => 'MODEL';

  @override
  String get themeSectionDimSeed => 'DIMENSIONS + SEED';

  @override
  String get themeSectionStepsScale => 'STEPS + SCALE';

  @override
  String get themeSectionSamplerPost => 'SAMPLER + POST-PROCESSING';

  @override
  String get themeSectionStyles => 'STYLES';

  @override
  String get themeSectionNegPrompt => 'NEGATIVE PROMPT';

  @override
  String get themeSectionPresets => 'PRESETS';

  @override
  String get themeSectionSaveAlbum => 'SAVE TO ALBUM';

  @override
  String get themePreviewHeader => 'HEADER TEXT';

  @override
  String get themePreviewSecondary => 'Secondary text content';

  @override
  String get themePreviewHint => 'Hint / tertiary text';

  @override
  String get themePreviewGenerate => 'GENERATE';

  @override
  String get themePreviewEdit => 'EDIT';

  @override
  String get cascadeEditorLabel => 'CASCADE EDITOR';

  @override
  String get cascadeSavedToLibrary => 'CASCADE SAVED TO LIBRARY';

  @override
  String get cascadeNoBeatSelected => 'NO BEAT SELECTED';

  @override
  String get cascadeScenePrompt => 'SCENE / ACTION';

  @override
  String get cascadeSceneSubLabel => 'what\'s happening + framing';

  @override
  String get cascadeSceneHint =>
      'what\'s happening: e.g. 2girls, hugging, wide shot, from above';

  @override
  String get cascadeEnvironmentPrompt => 'ENVIRONMENT PROMPT';

  @override
  String get cascadeEnvSubLabel => 'where it takes place';

  @override
  String get cascadeEnvHint =>
      'where: e.g. forest, night, indoors, cinematic lighting';

  @override
  String get cascadeApplyToAll => 'Apply to all';

  @override
  String get cascadeSceneApplied => 'SCENE APPLIED TO ALL BEATS';

  @override
  String get cascadeCharacterSlots => 'CHARACTER SLOTS';

  @override
  String cascadeCharacterSlotN(int n) {
    return 'CHARACTER SLOT $n';
  }

  @override
  String get cascadePosition => 'POSITION';

  @override
  String get cascadeAiPosition => 'AI POSITION';

  @override
  String get cascadePositivePrompt => 'POSITIVE PROMPT';

  @override
  String get cascadeCharHint => 'Character tags, appearance, state...';

  @override
  String get cascadeNegativePrompt => 'NEGATIVE PROMPT';

  @override
  String get cascadeAvoidHint => 'Avoid tags...';

  @override
  String get cascadeLinkAction => 'Link Action';

  @override
  String cascadeCastMemberN(int n) {
    return 'CHARACTER $n';
  }

  @override
  String get cascadeNewCharacter => 'New character';

  @override
  String get cascadeAddCharacter => 'Add character';

  @override
  String get cascadeRemoveCharacter => 'Remove character';

  @override
  String get cascadePlacementManual => 'MANUAL';

  @override
  String get cascadePlacementAi => 'AI';

  @override
  String get cascadeNoCharactersInBeat =>
      'No characters in this beat. Add one to place or prompt them.';

  @override
  String get interactionEditorTitle => 'INTERACTION EDITOR';

  @override
  String get interactionActionLabel => 'ACTION';

  @override
  String get interactionActionHint => 'ENTER ACTION (e.g., hugging)';

  @override
  String get interactionDirectionLabel => 'DIRECTION';

  @override
  String get interactionWithLabel => 'WITH';

  @override
  String get interactionNeedPartner =>
      'Add another character to set an interaction';

  @override
  String get interactionSave => 'SAVE INTERACTION';

  @override
  String get cascadeBeatSettings => 'BEAT SETTINGS';

  @override
  String get cascadeResolution => 'RESOLUTION';

  @override
  String get cascadeSampler => 'SAMPLER';

  @override
  String get cascadeSteps => 'STEPS';

  @override
  String get cascadeScale => 'SCALE';

  @override
  String get cascadeStyles => 'STYLES';

  @override
  String get cascadeNoStyles => 'NO STYLES AVAILABLE';

  @override
  String get cascadeLibrary => 'CASCADE LIBRARY';

  @override
  String cascadeSequencesSaved(int count) {
    return '$count SEQUENCES SAVED';
  }

  @override
  String get cascadeNew => 'NEW CASCADE';

  @override
  String get cascadeNoCascades => 'NO CASCADES FOUND';

  @override
  String cascadeBeatsAndSlots(int beats, int slots) {
    return '$beats BEATS • $slots CHARACTER SLOTS';
  }

  @override
  String get cascadeCreateNew => 'CREATE NEW CASCADE';

  @override
  String get cascadeName => 'CASCADE NAME';

  @override
  String get cascadeCharSlotsLabel => 'CHARACTER SLOTS';

  @override
  String get cascadeAutoPosition => 'AUTO POSITION (LET AI DECIDE)';

  @override
  String get cascadeDeleteTitle => 'DELETE CASCADE?';

  @override
  String cascadeDeleteConfirm(String name) {
    return 'Are you sure you want to delete \"$name\"?';
  }

  @override
  String get cascadeSelect => 'SELECT CASCADE';

  @override
  String get cascadeNoSaved => 'NO SAVED CASCADES FOUND';

  @override
  String cascadeCharactersAndBeats(int chars, int beats) {
    return '$chars CHARACTERS • $beats BEATS';
  }

  @override
  String cascadeCharTags(int n) {
    return 'CHAR $n TAGS';
  }

  @override
  String get cascadeGlobalScene => 'GLOBAL SCENE (tags for every beat)';

  @override
  String get cascadeGlobalStyle => 'GLOBAL STYLE / INJECTION';

  @override
  String get cascadeCaptionHint =>
      'Narrate this beat... (shown over the preview)';

  @override
  String get cascadeCaptionToggle => 'Show / hide captions';

  @override
  String get cascadeExportTooltip => 'Export with captions';

  @override
  String get cascadeExportBeat => 'Export this beat (caption burned in)';

  @override
  String get cascadeExportStripVertical => 'Storyboard strip — vertical';

  @override
  String get cascadeExportStripHorizontal => 'Storyboard strip — horizontal';

  @override
  String get cascadeExportSaved => 'EXPORTED';

  @override
  String get cascadeExportFailed => 'Export failed';

  @override
  String get cascadeStripDownscaled => 'Storyboard shrunk to fit memory limits';

  @override
  String cascadeRegenerateBeat(int n) {
    return 'REGENERATE BEAT $n';
  }

  @override
  String cascadeGenerateBeat(int n) {
    return 'GENERATE BEAT $n';
  }

  @override
  String get cascadeSkipToNext => 'Skip to next';

  @override
  String get cascadeBeatRenderError =>
      'Couldn\'t build this beat. Check character appearances are set.';

  @override
  String get cascadeStartCasting => 'Cast';

  @override
  String get cascadeBackToLibrary => 'Library';

  @override
  String get cascadeUnsavedTitle => 'Unsaved Changes';

  @override
  String get cascadeUnsavedMessage =>
      'You have unsaved changes to this cascade. Discard them?';

  @override
  String get cascadeDiscard => 'Discard';

  @override
  String get cascadeExitCascade => 'Exit Cascade';

  @override
  String get img2imgResult => 'RESULT';

  @override
  String get img2imgSource => 'SOURCE';

  @override
  String get img2imgCanvas => 'CANVAS';

  @override
  String get img2imgUseAsSource => 'USE AS SOURCE';

  @override
  String get img2imgInpainting => 'INPAINTING';

  @override
  String get img2imgTitle => 'IMG2IMG';

  @override
  String get img2imgEditorLabel => 'EDITOR';

  @override
  String get img2imgBackToPicker => 'Back to picker';

  @override
  String get img2imgGenerating => 'GENERATING...';

  @override
  String get img2imgGenerate => 'GENERATE';

  @override
  String img2imgGenerationFailed(String error) {
    return 'Generation failed: $error';
  }

  @override
  String get img2imgSettings => 'IMG2IMG SETTINGS';

  @override
  String get img2imgPrompt => 'PROMPT';

  @override
  String get img2imgPromptHint => 'Describe what to generate...';

  @override
  String get img2imgNegative => 'NEGATIVE';

  @override
  String get img2imgNegativeHint => 'Undesired content...';

  @override
  String get img2imgStrength => 'STRENGTH';

  @override
  String get img2imgNoise => 'NOISE';

  @override
  String get img2imgMaskBlur => 'MASK BLUR';

  @override
  String get img2imgColorCorrect => 'COLOR CORRECT';

  @override
  String get img2imgSourceInfo => 'SOURCE';

  @override
  String img2imgMaskStrokes(int count) {
    return 'MASK: $count strokes';
  }

  @override
  String get img2imgNoMask => 'NO MASK (full img2img)';

  @override
  String get img2imgImportPrompt => 'Import Prompt';

  @override
  String get img2imgImportPromptDesc =>
      'Auto-fill prompt from source image metadata';

  @override
  String get img2imgUploadFromDevice => 'UPLOAD FROM DEVICE';

  @override
  String get img2imgUploadFromDeviceDesc =>
      'Pick an image from your photo library or files';

  @override
  String get img2imgBlankCanvas => 'BLANK CANVAS';

  @override
  String get img2imgBlankCanvasDesc => 'Create a blank image to draw on';

  @override
  String get img2imgBlankCanvasSize => 'CANVAS SIZE';

  @override
  String get slideshowTitle => 'SLIDESHOW';

  @override
  String get slideshowPlayAll => 'PLAY ALL';

  @override
  String get slideshowConfigs => 'CONFIGS';

  @override
  String get slideshowNewConfig => 'NEW CONFIG';

  @override
  String get slideshowNoConfigs =>
      'NO SLIDESHOW CONFIGS YET.\nTAP + TO CREATE ONE.';

  @override
  String get slideshowSelectOrCreate => 'SELECT OR CREATE A SLIDESHOW CONFIG';

  @override
  String get slideshowNameLabel => 'NAME';

  @override
  String get slideshowSourceLabel => 'SOURCE';

  @override
  String get slideshowTransition => 'TRANSITION';

  @override
  String get slideshowTransitionDuration => 'TRANSITION DURATION';

  @override
  String get slideshowTiming => 'TIMING';

  @override
  String get slideshowSlideDuration => 'SLIDE DURATION';

  @override
  String get slideshowKenBurns => 'KEN BURNS EFFECT';

  @override
  String get slideshowEnabled => 'ENABLED';

  @override
  String get slideshowIntensity => 'INTENSITY';

  @override
  String get slideshowManualZoom => 'MANUAL ZOOM';

  @override
  String get slideshowPlayback => 'PLAYBACK';

  @override
  String get slideshowShuffle => 'SHUFFLE';

  @override
  String get slideshowLoop => 'LOOP';

  @override
  String get slideshowDefault => 'DEFAULT';

  @override
  String get slideshowUseAsDefault => 'USE AS DEFAULT SLIDESHOW';

  @override
  String get slideshowPlay => 'PLAY SLIDESHOW';

  @override
  String get slideshowTransFade => 'FADE';

  @override
  String get slideshowTransSlideL => 'SLIDE L';

  @override
  String get slideshowTransSlideR => 'SLIDE R';

  @override
  String get slideshowTransSlideUp => 'SLIDE UP';

  @override
  String get slideshowTransZoom => 'ZOOM';

  @override
  String get slideshowTransXZoom => 'X-ZOOM';

  @override
  String get slideshowSourceAllImages => 'ALL IMAGES';

  @override
  String get slideshowSourceAlbum => 'ALBUM';

  @override
  String get slideshowSourceFavorites => 'FAVORITES';

  @override
  String slideshowSourceCustom(int count) {
    return '$count CUSTOM';
  }

  @override
  String get slideshowDeleteConfig => 'DELETE CONFIG';

  @override
  String slideshowDeleteConfirm(String name) {
    return 'DELETE \'\'$name\'\'?';
  }

  @override
  String get slideshowImageSource => 'IMAGE SOURCE';

  @override
  String get slideshowAllImages => 'ALL IMAGES';

  @override
  String slideshowImageCount(int count) {
    return '$count images';
  }

  @override
  String get slideshowFavoritesLabel => 'FAVORITES';

  @override
  String get slideshowAlbumLabel => 'ALBUM';

  @override
  String get slideshowCustomSelection => 'CUSTOM SELECTION';

  @override
  String slideshowSelectedCount(int count) {
    return '$count selected';
  }

  @override
  String get slideshowNoAlbums => 'NO ALBUMS CREATED';

  @override
  String get slideshowSelectAlbum => 'SELECT ALBUM';

  @override
  String slideshowCustomCount(int selected, int total) {
    return '$selected / $total SELECTED';
  }

  @override
  String get slideshowDeselectAll => 'DESELECT ALL';

  @override
  String get slideshowSelectAll => 'SELECT ALL';

  @override
  String get slideshowNoImages => 'NO IMAGES TO SHOW';

  @override
  String get slideshowGoBack => 'GO BACK';

  @override
  String demoImagesSelected(int count) {
    return '$count IMAGES SELECTED';
  }

  @override
  String get demoAll => 'ALL';

  @override
  String get demoClear => 'CLEAR';

  @override
  String get demoNoImages => 'NO IMAGES IN GALLERY';

  @override
  String get cascadeBeatTimeline => 'BEAT TIMELINE';

  @override
  String cascadeBeatsCount(int count) {
    return '$count BEATS';
  }

  @override
  String cascadeBeatN(int n) {
    return 'BEAT $n';
  }

  @override
  String get cascadeCloneBeat => 'Clone Beat';

  @override
  String get cascadeRemoveBeat => 'Remove Beat';

  @override
  String get settingsCheckForUpdates => 'Check for Updates';

  @override
  String get settingsUpdateAvailable => 'Update Available';

  @override
  String settingsUpdateAvailableDesc(String version) {
    return 'A new version ($version) is available.';
  }

  @override
  String get settingsUpdateDownload => 'Download';

  @override
  String settingsVersion(String version) {
    return 'Version $version';
  }

  @override
  String get settingsCopyVersion => 'Copy version for a bug report';

  @override
  String get settingsVersionCopied => 'Version copied';

  @override
  String get settingsUpToDate => 'You\'re up to date!';

  @override
  String get settingsUpdateCheckFailed => 'Update check failed';

  @override
  String get settingsUpdateDownloading => 'Downloading update…';

  @override
  String settingsUpdateProgress(String received, String total) {
    return '$received / $total';
  }

  @override
  String get settingsUpdateInstalling => 'Starting installer…';

  @override
  String get settingsUpdateRestartPrompt =>
      'NAIWeaver will close to apply the update, then reopen automatically.';

  @override
  String get settingsUpdateDownloadFailed => 'Download failed';

  @override
  String get settingsUpdateInstallFailed => 'Could not start the installer';

  @override
  String get settingsUpdateSkipVersion => 'Skip this version';

  @override
  String get settingsUpdateOpenInBrowser => 'Open in browser';

  @override
  String get settingsUpdateApply => 'Update & Restart';

  @override
  String get mainAnlas => 'Anlas';

  @override
  String get settingsAnlasTracker => 'Anlas Tracker';

  @override
  String get settingsAnlasTrackerDesc =>
      'Show your Anlas balance in the top bar';

  @override
  String get canvasEditorTitle => 'CANVAS EDITOR';

  @override
  String get canvasEditInCanvas => 'CANVAS';

  @override
  String get canvasPaint => 'PAINT';

  @override
  String get canvasErase => 'ERASE';

  @override
  String get canvasSize => 'SIZE';

  @override
  String get canvasOpacity => 'OPACITY';

  @override
  String get canvasUndo => 'Undo';

  @override
  String get canvasRedo => 'Redo';

  @override
  String get canvasClear => 'Clear all strokes';

  @override
  String get canvasFlatten => 'FLATTEN';

  @override
  String get canvasFlattenSend => 'FLATTEN & SEND';

  @override
  String get canvasBack => 'Back to img2img';

  @override
  String get canvasDiscardTitle => 'DISCARD CHANGES?';

  @override
  String get canvasDiscardMessage =>
      'You have unsaved paint strokes. Discard them?';

  @override
  String get canvasDiscard => 'DISCARD';

  @override
  String canvasFlattenFailed(String error) {
    return 'Flatten failed: $error';
  }

  @override
  String get canvasFlattening => 'FLATTENING...';

  @override
  String get canvasRestoreSession =>
      'A previous canvas session was found. Restore it?';

  @override
  String get canvasRestore => 'RESTORE';

  @override
  String get canvasAutoSave => 'Canvas Auto-Save';

  @override
  String get canvasAutoSaveDesc =>
      'Auto-save canvas editing sessions for crash recovery';

  @override
  String get canvasColor => 'COLOR';

  @override
  String get canvasLayers => 'LAYERS';

  @override
  String get canvasLayerAdd => 'Add Layer';

  @override
  String get canvasLayerDelete => 'Delete Layer';

  @override
  String get canvasLayerDuplicate => 'Duplicate Layer';

  @override
  String get canvasLayerRename => 'Rename';

  @override
  String get canvasLayerVisible => 'Visible';

  @override
  String get canvasLayerHidden => 'Hidden';

  @override
  String get canvasLayerOpacity => 'Opacity';

  @override
  String get canvasLayerBlendMode => 'Blend';

  @override
  String get canvasLayerDeleteConfirm =>
      'Delete this layer? Strokes will be lost.';

  @override
  String canvasLayerDefault(int number) {
    return 'Layer $number';
  }

  @override
  String get canvasLayerClear => 'Clear Layer';

  @override
  String get canvasLayerClearConfirm => 'Clear all strokes on this layer?';

  @override
  String get canvasLine => 'LINE';

  @override
  String get canvasRectangle => 'RECT';

  @override
  String get canvasCircle => 'CIRCLE';

  @override
  String get canvasEyedropper => 'PICK';

  @override
  String get canvasTransform => 'MOVE';

  @override
  String get canvasImportImage => 'Import Image';

  @override
  String get canvasHelp => 'CANVAS HELP';

  @override
  String get canvasSmooth => 'SMOOTH';

  @override
  String get canvasFill => 'FILL';

  @override
  String get canvasText => 'TEXT';

  @override
  String get canvasTextHint => 'Enter text...';

  @override
  String get canvasTextSize => 'SIZE';

  @override
  String get canvasTextPlace => 'PLACE';

  @override
  String get canvasTextFont => 'FONT';

  @override
  String get canvasTextSpacing => 'SPACING';

  @override
  String get canvasTextDefault => 'Default';

  @override
  String get canvasBlendNormal => 'Normal';

  @override
  String get canvasBlendMultiply => 'Multiply';

  @override
  String get canvasBlendScreen => 'Screen';

  @override
  String get canvasBlendOverlay => 'Overlay';

  @override
  String get settingsOutputFolder => 'Output Folder';

  @override
  String get settingsOutputFolderDesc =>
      'Choose where generated images are saved';

  @override
  String get settingsFilenamePattern => 'Filename Pattern';

  @override
  String get settingsFilenamePatternDesc =>
      'Custom name for saved images. Tokens: <prompt>, <seed>, <album:fallback>, <year>, <month>, <day>, <hours>, <minutes>, <seconds>, <date>, <time>, <digits:0000>. Leave empty for the NAI-style default.';

  @override
  String get settingsSavePathPattern => 'Save Subfolder Pattern';

  @override
  String get settingsSavePathPatternDesc =>
      'Auto-create subfolders under the output folder (and under a custom export folder, including an SD card), e.g. <year>/<month>/<day>. Same tokens. Leave empty for none. The device-gallery album export stays flat.';

  @override
  String get settingsPatternPreview => 'Preview';

  @override
  String get settingsOutputFolderDefault => 'Default (App Storage)';

  @override
  String get settingsOutputFolderBrowse => 'Browse';

  @override
  String get settingsOutputFolderClear => 'Clear';

  @override
  String get settingsUseSdCard => 'Use SD Card';

  @override
  String get settingsSdDialogTitle => 'Move output to SD card';

  @override
  String get settingsSdUninstallWarning =>
      'Images on the SD card live in the app\'s own folder (Android/data). Android DELETES that folder when the app is uninstalled — on this device and on the card. Export anything precious somewhere else first.';

  @override
  String settingsSdExistingInfo(int count, String size) {
    return '$count existing files ($size) can be moved to the SD card.';
  }

  @override
  String get settingsSdMoveButton => 'Move existing files';

  @override
  String get settingsSdFreshButton => 'Start fresh';

  @override
  String get settingsSdAlready => 'The output folder is already on the SD card';

  @override
  String settingsSdNotEnoughSpace(String needed, String available) {
    return 'Not enough space on the SD card: needs $needed, $available available';
  }

  @override
  String get settingsSdMoving =>
      'Moving files to the SD card… keep the app open.';

  @override
  String settingsSdMoveDone(int count) {
    return '$count files moved to the SD card';
  }

  @override
  String settingsSdMoveRenamed(int count) {
    return '$count of them were renamed because different files with the same names were already there. Favorites and albums do not follow renamed images.';
  }

  @override
  String settingsSdMoveFailed(int count) {
    return '$count files could not be moved — tap USE SD CARD to retry';
  }

  @override
  String settingsSdMovePaused(int count) {
    return 'Move paused — $count files remain. Tap USE SD CARD to resume.';
  }

  @override
  String get settingsSdResumeTitle => 'Resume moving to SD card';

  @override
  String settingsSdResumeBody(int count) {
    return '$count files from a previous move are still waiting. Resume now?';
  }

  @override
  String get settingsSdResume => 'Resume';

  @override
  String get resCustomEntry => 'Custom...';

  @override
  String get resCustomDialogTitle => 'Custom Resolution';

  @override
  String get resCustomWidth => 'Width';

  @override
  String get resCustomHeight => 'Height';

  @override
  String get resCustomName => 'Name (optional)';

  @override
  String get resCustomUseOnce => 'Use Once';

  @override
  String get resCustomSaveAndUse => 'Save & Use';

  @override
  String get resCustomMustBeMultiple => 'Must be a multiple of 64';

  @override
  String get resCustomOutOfRange => 'Must be between 64 and 2048';

  @override
  String get themeSectionCharacters => 'CHARACTERS';

  @override
  String get charEditorTitle => 'Characters';

  @override
  String get charEditorExpanded => 'EXPANDED';

  @override
  String get charEditorCompact => 'COMPACT';

  @override
  String get charEditorAutoPosition => 'AUTO';

  @override
  String get charEditorUsingCompactShelf => 'Using compact shelf below prompt';

  @override
  String get charEditorCharacterName => 'CHARACTER NAME';

  @override
  String get charEditorPromptHint => 'Character tags, appearance...';

  @override
  String get charEditorUcHint => 'Undesired tags...';

  @override
  String get charEditorShowUc => 'UC';

  @override
  String get charEditorShowPosition => 'POS';

  @override
  String get charEditorShowPresets => 'PRESET';

  @override
  String get charEditorAiDecidesPosition => 'AI decides position';

  @override
  String get charEditorAddCharacter => 'ADD CHARACTER';

  @override
  String charEditorCharacterLimitReached(int n) {
    return 'Character limit reached ($n)';
  }

  @override
  String get charEditorOn => 'ON';

  @override
  String get charEditorOff => 'OFF';

  @override
  String get charEditorTurnOff =>
      'Turn off: keep this character but don\'t send it';

  @override
  String get charEditorTurnOn => 'Turn on: send this character again';

  @override
  String get charEditorOffNote => 'Off: kept here, not sent.';

  @override
  String charEditorNameOff(String name) {
    return '$name (off)';
  }

  @override
  String get charEditorInteractionOff => 'Not sent while a character is off';

  @override
  String charEditorOnlyFirstSent(int n) {
    return 'Only the first $n characters that are on are sent on this model';
  }

  @override
  String charEditorDeleteConfirm(String name) {
    return 'Delete \"$name\"?';
  }

  @override
  String get charEditorDeleteCharacter => 'DELETE CHARACTER';

  @override
  String get charEditorInteractions => 'INTERACTIONS';

  @override
  String get charEditorAddInteraction => 'ADD INTERACTION';

  @override
  String charEditorInteractionDisplay(
    String source,
    String target,
    String action,
  ) {
    return '$source → $target: $action';
  }

  @override
  String charEditorMutualDisplay(String source, String target, String action) {
    return '$source ↔ $target: $action';
  }

  @override
  String get charEditorSavePreset => 'SAVE PRESET';

  @override
  String get charEditorLoadPreset => 'LOAD PRESET';

  @override
  String get charEditorPresetName => 'Preset Name';

  @override
  String get charEditorNoPresets => 'No character presets saved';

  @override
  String get charEditorSelectSource => 'Source Character';

  @override
  String get charEditorSelectTarget => 'Target Character';

  @override
  String charEditorCharacterN(int n) {
    return 'Character $n';
  }

  @override
  String get charEditorContinue => 'CONTINUE';

  @override
  String get charEditorParticipants => 'PARTICIPANTS';

  @override
  String get charEditorSourceTarget => 'SOURCE → TARGET';

  @override
  String get charEditorMutual => 'MUTUAL';

  @override
  String get jukeboxTitle => 'JUKEBOX';

  @override
  String get jukeboxShuffleAll => 'SHUFFLE ALL';

  @override
  String get jukeboxPlayAll => 'PLAY ALL';

  @override
  String get jukeboxNoSongPlaying => 'NO SONG PLAYING';

  @override
  String get jukeboxNowPlaying => 'NOW PLAYING';

  @override
  String get jukeboxSoundFont => 'SOUNDFONT';

  @override
  String get jukeboxSettings => 'SETTINGS';

  @override
  String get jukeboxQueue => 'QUEUE';

  @override
  String get jukeboxQueueEmpty => 'QUEUE IS EMPTY';

  @override
  String get jukeboxRepeat => 'REPEAT';

  @override
  String get jukeboxShuffle => 'SHUFFLE';

  @override
  String get jukeboxOn => 'ON';

  @override
  String get jukeboxOff => 'OFF';

  @override
  String get jukeboxAddToQueue => 'Add to queue';

  @override
  String get jukeboxMusicUnavailable => 'MUSIC PLAYBACK UNAVAILABLE';

  @override
  String get jukeboxDllMissing => 'FluidSynth DLL not found';

  @override
  String get jukeboxCategoryAll => 'ALL';

  @override
  String get jukeboxCategoryClassical => 'CLASSICAL';

  @override
  String get jukeboxCategoryAnime => 'ANIME';

  @override
  String get jukeboxCategoryGame => 'GAME';

  @override
  String get jukeboxCategoryJazz => 'JAZZ';

  @override
  String get jukeboxCategoryAmbient => 'AMBIENT';

  @override
  String get jukeboxCategoryHoliday => 'HOLIDAY';

  @override
  String get jukeboxCategoryMeme => 'MEME';

  @override
  String get jukeboxCategoryRock => 'ROCK';

  @override
  String get jukeboxEnableMusic => 'ENABLE MUSIC';

  @override
  String get jukeboxMusicVolume => 'MUSIC VOLUME';

  @override
  String get jukeboxKaraokeLyrics => 'KARAOKE LYRICS';

  @override
  String get mlModels => 'ML MODELS';

  @override
  String get mlBgRemoval => 'BACKGROUND REMOVAL';

  @override
  String get mlUpscaling => 'UPSCALING';

  @override
  String get mlSegmentation => 'SEGMENTATION';

  @override
  String get mlDownload => 'DOWNLOAD';

  @override
  String get mlDownloaded => 'DOWNLOADED';

  @override
  String get mlRetry => 'RETRY';

  @override
  String get mlCancel => 'CANCEL';

  @override
  String get mlDelete => 'DELETE';

  @override
  String get mlRemoveBg => 'REMOVE BG';

  @override
  String get mlUpscale => 'UPSCALE';

  @override
  String get mlSegment => 'SEGMENT';

  @override
  String get mlCanvas => 'CANVAS';

  @override
  String get mlSave => 'SAVE';

  @override
  String get mlDiscard => 'DISCARD';

  @override
  String get mlAddPoint => 'ADD';

  @override
  String get mlRemovePoint => 'REMOVE';

  @override
  String get mlTierFast => 'FAST';

  @override
  String get mlTierBalanced => 'BALANCED';

  @override
  String get mlTierBalancedShort => 'BAL';

  @override
  String get mlTierQuality => 'QUALITY';

  @override
  String get mlRemovingBg => 'REMOVING BACKGROUNDS';

  @override
  String get mlUpscalingImages => 'UPSCALING IMAGES';

  @override
  String get mlBgRemovalFailed => 'BG REMOVAL FAILED';

  @override
  String get mlUpscaleFailed => 'UPSCALE FAILED';

  @override
  String get mlRecommended => 'RECOMMENDED';

  @override
  String get mlMayBeSlow => 'MAY BE SLOW';

  @override
  String get mlNotRecommended => 'NOT RECOMMENDED';

  @override
  String get mlNotAvailableOnPlatform => 'NOT AVAILABLE ON THIS PLATFORM';

  @override
  String get mlLowRamWarning => 'LOW RAM — MAY CRASH';

  @override
  String get mlBgRemovedAndSaved => 'BG REMOVED & SAVED';

  @override
  String mlBgRemovedCount(int completed, int total) {
    return 'BG REMOVED: $completed/$total IMAGES';
  }

  @override
  String mlUpscaledCount(int completed, int total) {
    return 'UPSCALED: $completed/$total IMAGES';
  }

  @override
  String mlBgRemovedSavedAs(String name) {
    return 'BG REMOVED: SAVED AS $name';
  }

  @override
  String get toolsDirectorTools => 'Director Tools';

  @override
  String get toolsEnhance => 'Enhance';

  @override
  String get directorToolsTitle => 'DIRECTOR TOOLS';

  @override
  String get directorToolsDesc =>
      'Server-side image manipulation: remove backgrounds, extract line art, colorize, and more';

  @override
  String get directorToolsUseCurrent => 'USE CURRENT GENERATION';

  @override
  String get directorToolsUseCurrentDesc =>
      'Use the last generated image as source';

  @override
  String get directorToolsSelectTool => 'SELECT TOOL';

  @override
  String get directorToolsProcess => 'PROCESS';

  @override
  String get directorToolsProcessing => 'PROCESSING...';

  @override
  String get directorToolsDefry => 'DEFRY (TOOL STRENGTH)';

  @override
  String get directorToolsMood => 'MOOD';

  @override
  String get directorToolsPrompt => 'PROMPT';

  @override
  String get directorToolsPromptHint =>
      'Optional prompt for colorize/emotion...';

  @override
  String get directorToolsSaved => 'RESULT SAVED TO GALLERY';

  @override
  String get enhanceTitle => 'ENHANCE';

  @override
  String get enhanceDesc => 'Re-process an image with img2img enhancement';

  @override
  String get enhanceUseCurrent => 'USE CURRENT GENERATION';

  @override
  String get enhanceUseCurrentDesc => 'Use the last generated image as source';

  @override
  String get enhanceProcess => 'ENHANCE';

  @override
  String get enhanceProcessing => 'ENHANCING...';

  @override
  String get enhancePrompt => 'PROMPT';

  @override
  String get enhanceNegative => 'NEGATIVE';

  @override
  String get enhanceStrength => 'STRENGTH';

  @override
  String get enhanceNoise => 'NOISE';

  @override
  String get enhanceMaxChip => 'MAX ✨';

  @override
  String get enhanceMaxTooltip =>
      'NovelAI Enhance Max: keeps the source size in the request and returns the image scaled to ~3.1 MP';

  @override
  String enhanceEstimatedCost(int anlas) {
    return '~$anlas ANLAS (EST.)';
  }

  @override
  String get enhanceSaved => 'ENHANCED IMAGE SAVED TO GALLERY';

  @override
  String get settingsSeedControl => 'Show Seed Control';

  @override
  String get settingsSeedControlDesc =>
      'Display seed value and randomize toggle on the generation screen';

  @override
  String get settingsShowTooltips => 'Show Tooltips';

  @override
  String get settingsShowTooltipsDesc =>
      'Display helpful tooltips when hovering or long-pressing buttons';

  @override
  String get commonMenu => 'Menu';

  @override
  String get presetDuplicate => 'Duplicate';

  @override
  String get presetLoad => 'Load Preset';

  @override
  String get settingsStylesToggle => 'Toggle Styles';

  @override
  String get canvasLayerToggleVisibility => 'Toggle Visibility';

  @override
  String opusUsageRegular(
    String percent,
    int images,
    String perDay,
    int imagesPerDay,
  ) {
    return 'Opus V5 allowance: $percent% (~$images images). Refills ~$perDay%/day (~$imagesPerDay images).';
  }

  @override
  String opusUsagePurchased(String percent, int images) {
    return 'Purchased extra: $percent% (~$images images). Used once the allowance is empty; does not refill.';
  }

  @override
  String get opusUsageEmptyNote =>
      'When empty, V5 renders cost Anlas; V4.5 stays free.';

  @override
  String get opusUsageBothEmptyNote =>
      'When both are empty, V5 renders cost Anlas; V4.5 stays free.';

  @override
  String costV5Allowance(String percent, int images) {
    return 'V5 ALLOWANCE · $percent (~$images LEFT)';
  }

  @override
  String get modelHintV5 =>
      'V5: Precise Reference · no Vibe Transfer yet · free positioning · 32 characters · alpha · counts against the Opus usage limit';

  @override
  String get modelHintV45 =>
      'V4.5: Vibe Transfer + Character Reference · 5×5 grid · 6 characters · free on Opus';

  @override
  String get effortLabel => 'Effort';

  @override
  String get effortMedium => 'Medium';

  @override
  String get effortHigh => 'High';

  @override
  String get effortHighTooltip =>
      'V5 Full as it has always been: your own steps, sampler and negatives';

  @override
  String get effortMediumTooltip =>
      'A faster V5 Full. Steps, sampler and negative are fixed by NovelAI; your own come back on High';

  @override
  String get effortHighHint =>
      'Medium uses about 42% less than High at 23 steps, by NovelAI\'s figures, with fixed steps, sampler and negative.';

  @override
  String get effortMediumHint =>
      'Steps, sampler and negative are fixed by NovelAI. Scale is still yours, and everything else comes back on High.';

  @override
  String get effortRefsNotSent =>
      'Precise References are kept but not sent on Medium. Set Effort to High to use them.';

  @override
  String effortLockedSetting(String value) {
    return 'Fixed on Medium. High uses your $value.';
  }

  @override
  String get effortRescaleOff => 'Off';

  @override
  String get effortNegativeNotSent =>
      'Not sent on Medium: NovelAI uses its own Heavy list. Your negatives, including style and character ones, are kept for High. To avoid something now, add negative emphasis to the prompt, like -3::hat::';

  @override
  String get effortCharacterNegativeNotSent =>
      'Not sent on Medium. Kept for High.';

  @override
  String effortDemoNotSent(String prefix) {
    return 'Guest Mode: your safety negative ($prefix) is not sent on Medium.';
  }

  @override
  String costV5AllowancePercent(String percent) {
    return 'V5 ALLOWANCE · $percent';
  }

  @override
  String opusUsageRegularPercent(String percent, String perDay) {
    return 'Opus V5 allowance: $percent%. Refills ~$perDay%/day.';
  }

  @override
  String opusUsagePurchasedPercent(String percent) {
    return 'Purchased extra: $percent%. Used once the allowance is empty; does not refill.';
  }

  @override
  String defaultsScaleTooltip(String scale) {
    return 'Reset scale to NovelAI\'s default ($scale). Medium fixes steps and sampler.';
  }

  @override
  String get maskLoadFailed => 'Could not read that mask image';

  @override
  String get mainRefreshAnlas => 'Refresh Anlas';

  @override
  String get enhanceSettingsTooltip => 'Settings';

  @override
  String get directorToolsSettingsTooltip => 'Settings';

  @override
  String get sidebarCollapse => 'Collapse';

  @override
  String get sidebarExpand => 'Expand';

  @override
  String get naiUpscale => 'NAI UPSCALE';

  @override
  String get naiUpscaling => 'UPSCALING VIA API...';

  @override
  String get naiUpscaleFailed => 'API upscale failed';

  @override
  String naiUpscaledCount(int completed, int total) {
    return 'API UPSCALED: $completed/$total IMAGES';
  }

  @override
  String get naiApiKeyRequired => 'API key required';

  @override
  String get comparisonBefore => 'Before';

  @override
  String get comparisonAfter => 'After';

  @override
  String get comparisonSideBySide => 'Side by side';

  @override
  String get comparisonSliderMode => 'Slider mode';

  @override
  String get settingsBgRemovalButton => 'BG Removal Button';

  @override
  String get settingsBgRemovalButtonDesc =>
      'Show the background removal button on the image viewer';

  @override
  String get settingsUpscaleButton => 'Upscale Button';

  @override
  String get settingsUpscaleButtonDesc =>
      'Show the upscale button on the image viewer';

  @override
  String get settingsEnhanceButton => 'Enhance Button';

  @override
  String get settingsEnhanceButtonDesc =>
      'Show the enhance button on the image viewer';

  @override
  String get settingsDirectorToolsButton => 'Director Tools Button';

  @override
  String get settingsDirectorToolsButtonDesc =>
      'Show the director tools button on the image viewer';

  @override
  String get settingsExportButton => 'Export to Device Button';

  @override
  String get settingsExportButtonDesc =>
      'Show an export button to save images directly to your photo gallery';

  @override
  String get settingsAutoExport => 'Auto-Export to Device';

  @override
  String get settingsAutoExportDesc =>
      'Automatically save generated images to your device photo gallery';

  @override
  String get settingsExportAlbum => 'Export Album Name';

  @override
  String get settingsExportAlbumDesc =>
      'Device folder/album where exported images are saved';

  @override
  String get settingsExportFolder => 'Export Folder';

  @override
  String get settingsExportFolderDesc =>
      'Choose a custom folder for exports (SD card, etc). Overrides album name when set.';

  @override
  String get settingsExportFolderDefault => 'Default (device gallery)';

  @override
  String get settingsUpscaleBackend => 'Upscale Backend';

  @override
  String get settingsUpscaleBackendDesc =>
      'Choose between local ML model or NovelAI API for upscaling';

  @override
  String get settingsUpscaleBackendMl => 'ML (Local)';

  @override
  String get settingsUpscaleBackendNovelai => 'NovelAI (API)';

  @override
  String get quickActionEnhance => 'Enhance';

  @override
  String get quickActionDirectorTools => 'Director Tools';

  @override
  String get themeColorBgRemoval => 'BG Removal';

  @override
  String get themeColorUpscale => 'Upscale';

  @override
  String get jukeboxSynthUnavailable => 'Synthesizer unavailable';

  @override
  String get jukeboxImport => 'IMPORT';

  @override
  String get jukeboxKeyboard => 'KEYBOARD';

  @override
  String get jukeboxGame => 'GAME';

  @override
  String get jukeboxEnd => 'END';

  @override
  String get jukeboxTempo => 'TEMPO';

  @override
  String get jukeboxKeyboardHint =>
      'KEYS: A-L  SHARPS: W,E,T,Y,U,O,P  OCTAVE: Z/X';

  @override
  String get jukeboxGameResults => 'RESULTS';

  @override
  String get jukeboxGameScore => 'SCORE';

  @override
  String get jukeboxGameMaxCombo => 'MAX COMBO';

  @override
  String get jukeboxGameAccuracy => 'ACCURACY';

  @override
  String get jukeboxGamePerfect => 'PERFECT';

  @override
  String get jukeboxGameGreat => 'GREAT';

  @override
  String get jukeboxGameGood => 'GOOD';

  @override
  String get jukeboxGameMiss => 'MISS';

  @override
  String get jukeboxHighScores => 'HIGH SCORES';

  @override
  String jukeboxQueueCount(int count) {
    return 'QUEUE ($count)';
  }

  @override
  String get jukeboxStyle => 'STYLE';

  @override
  String get jukeboxGameModeTooltip => 'Game Mode';

  @override
  String get jukeboxEndGameTooltip => 'End Game';

  @override
  String get jukeboxImportTooltip => 'Import';

  @override
  String get jukeboxShuffleAllTooltip => 'Shuffle All';

  @override
  String get jukeboxPlayAllTooltip => 'Play All';

  @override
  String get jukeboxKeyboardTooltip => 'Keyboard';

  @override
  String get jukeboxGameMode => 'GAME MODE';

  @override
  String get jukeboxNoSongs => 'NO SONGS';

  @override
  String get jukeboxRecommendedBadge => 'REC';

  @override
  String get jukeboxAnalyzing => 'ANALYZING...';

  @override
  String get jukeboxNoScoresYet => 'No scores yet';

  @override
  String get jukeboxSelectInstrument => 'SELECT INSTRUMENT';

  @override
  String get jukeboxWatch => 'WATCH';

  @override
  String get jukeboxPlayGame => 'PLAY GAME';

  @override
  String jukeboxChannelLabel(int channel) {
    return 'CH $channel';
  }

  @override
  String jukeboxCombo(int count) {
    return '$count COMBO';
  }

  @override
  String get jukeboxPressOnTheLine => 'PRESS ON THE LINE';

  @override
  String get jukeboxGradePerfect => 'PERFECT';

  @override
  String get jukeboxGradeGreat => 'GREAT';

  @override
  String get jukeboxGradeGood => 'GOOD';

  @override
  String get jukeboxGradeMiss => 'MISS';

  @override
  String get jukeboxDifficultyEasy => 'EASY';

  @override
  String get jukeboxDifficultyMedium => 'MEDIUM';

  @override
  String get jukeboxDifficultyHard => 'HARD';

  @override
  String get jukeboxDifficultyExtreme => 'EXTREME';

  @override
  String get jukeboxInstrumentAcousticGrandPiano => 'Acoustic Grand Piano';

  @override
  String get jukeboxInstrumentElectricPiano => 'Electric Piano';

  @override
  String get jukeboxInstrumentHarpsichord => 'Harpsichord';

  @override
  String get jukeboxInstrumentVibraphone => 'Vibraphone';

  @override
  String get jukeboxInstrumentXylophone => 'Xylophone';

  @override
  String get jukeboxInstrumentChurchOrgan => 'Church Organ';

  @override
  String get jukeboxInstrumentNylonGuitar => 'Nylon Guitar';

  @override
  String get jukeboxInstrumentSteelGuitar => 'Steel Guitar';

  @override
  String get jukeboxInstrumentCleanElectricGuitar => 'Clean Electric Guitar';

  @override
  String get jukeboxInstrumentDistortionGuitar => 'Distortion Guitar';

  @override
  String get jukeboxInstrumentAcousticBass => 'Acoustic Bass';

  @override
  String get jukeboxInstrumentElectricBassFinger => 'Electric Bass (Finger)';

  @override
  String get jukeboxInstrumentViolin => 'Violin';

  @override
  String get jukeboxInstrumentCello => 'Cello';

  @override
  String get jukeboxInstrumentOrchestralHarp => 'Orchestral Harp';

  @override
  String get jukeboxInstrumentStringEnsemble => 'String Ensemble';

  @override
  String get jukeboxInstrumentTrumpet => 'Trumpet';

  @override
  String get jukeboxInstrumentFrenchHorn => 'French Horn';

  @override
  String get jukeboxInstrumentAltoSax => 'Alto Sax';

  @override
  String get jukeboxInstrumentFlute => 'Flute';

  @override
  String get jukeboxInstrumentSquareLeadSynth => 'Square Lead (Synth)';

  @override
  String get jukeboxInstrumentLeadVoice => 'Lead 6 (Voice)';

  @override
  String get jukeboxKaraokeBadge => 'KAR';

  @override
  String get jukeboxDeleteCustomSongTooltip => 'Delete custom song';

  @override
  String get jukeboxDeleteSong => 'DELETE SONG';

  @override
  String jukeboxDeleteSongConfirm(String title) {
    return 'Delete $title? This will remove the file from disk.';
  }

  @override
  String get jukeboxStyleHighlight => 'HIGHLIGHT';

  @override
  String get jukeboxStyleUpcoming => 'UPCOMING';

  @override
  String get jukeboxStyleNextLine => 'NEXT LINE';

  @override
  String get jukeboxStyleGlow => 'GLOW';

  @override
  String get jukeboxVisualizer => 'VISUALIZER';

  @override
  String get jukeboxVizIntensity => 'INTENSITY';

  @override
  String get jukeboxVizSpeed => 'SPEED';

  @override
  String get jukeboxVizDensity => 'DENSITY';

  @override
  String get jukeboxFontSize => 'SIZE';

  @override
  String get jukeboxResetToDefaults => 'RESET TO DEFAULTS';

  @override
  String jukeboxRepeatMode(String mode) {
    return 'REPEAT: $mode';
  }

  @override
  String jukeboxShuffleStatus(String status) {
    return 'SHUFFLE: $status';
  }

  @override
  String get galleryBadgeNaiUpscale => 'NAI UPSCALE';

  @override
  String galleryBadgeDirectorTool(String tool) {
    return 'DIRECTOR: $tool';
  }

  @override
  String get galleryBadgeEnhanced => 'ENHANCED';

  @override
  String get galleryBadgeBgRemoved => 'BG REMOVED';

  @override
  String get galleryBadgeUpscaled => 'UPSCALED';

  @override
  String get galleryBgRemovalFailed => 'BG REMOVAL FAILED';

  @override
  String naiUpscaleTooLarge(int width, int height) {
    return 'Image too large for NAI upscale (${width}x$height exceeds 2048px limit per side)';
  }

  @override
  String get naiRemovingBackground => 'REMOVING BACKGROUND...';

  @override
  String get naiBgRemovalFailed => 'NAI BG REMOVAL FAILED';

  @override
  String get directorToolsFromGallery => 'FROM GALLERY';

  @override
  String get settingsBgRemovalBackend => 'BG Removal Backend';

  @override
  String get settingsBgRemovalBackendDesc =>
      'Choose between local ML model or NovelAI API for background removal';

  @override
  String get importDialogTitle => 'IMPORT METADATA';

  @override
  String get importCategoryPrompt => 'Prompt';

  @override
  String get importCategoryNegative => 'Negative Prompt';

  @override
  String get importCategoryCharacters => 'Characters';

  @override
  String get importCategorySeed => 'Seed';

  @override
  String get importCategoryStyles => 'Styles';

  @override
  String get importCategorySettings => 'Settings (Resolution, Sampler, Scale)';

  @override
  String get importActionImport => 'IMPORT';

  @override
  String get importNothingAvailable => 'No importable metadata found';

  @override
  String get importStylesAutoDetected => 'auto-detected from prompt';

  @override
  String get img2imgOutputRes => 'OUTPUT RESOLUTION';

  @override
  String get img2imgResetRes => 'Reset to source';

  @override
  String get img2imgChangeRes => 'CHANGE';

  @override
  String get img2imgLeaveTitle => 'Leave this image?';

  @override
  String get img2imgLeaveMessage =>
      'Your painted mask and generated result will be discarded.';

  @override
  String get img2imgLeaveConfirm => 'Discard';

  @override
  String get img2imgCharacters => 'CHARACTERS';

  @override
  String get img2imgCharactersShared =>
      'Shared with the main page: changes here apply there too, and the ones that are on are sent with every img2img and inpaint request.';

  @override
  String get img2imgShowSource =>
      'Show source — tap to toggle, hold to peek (desktop: hold Space)';

  @override
  String get img2imgCompareSlider => 'Compare slider';

  @override
  String get img2imgExitCompareSlider => 'Exit compare slider';

  @override
  String get img2imgResetZoom => 'Reset zoom (or double-tap)';

  @override
  String get img2imgFocusedInpaint => 'FOCUSED INPAINT';

  @override
  String get img2imgFocusedInpaintDesc =>
      'Inpaints a crop around the mask at about 1 MP for more detail, then pastes it back. Nothing outside the mask changes.';

  @override
  String get img2imgFocusContext => 'CONTEXT AREA';

  @override
  String get duplicateImageWarning =>
      'Image identical to last generation — try a different seed or check your vibes/references';

  @override
  String get duplicateImageRandomize => 'Randomize';

  @override
  String get settingsCredits => 'Credits';

  @override
  String get settingsSpecialThanks => 'Special Thanks';

  @override
  String get settingsAnonTesters => '...and all anonymous bug testers';

  @override
  String get settingsLayoutMode => 'Layout Mode';

  @override
  String get settingsLayoutModeDesc =>
      'Control how settings are displayed on wide screens';

  @override
  String get settingsLayoutAuto => 'Auto';

  @override
  String get settingsLayoutSidebar => 'Sidebar';

  @override
  String get settingsLayoutClassic => 'Classic';

  @override
  String get settingsPromptPosition => 'Prompt Position';

  @override
  String get settingsPromptPositionDesc =>
      'Where the prompt input appears in sidebar mode';

  @override
  String get settingsPromptLeft => 'Left';

  @override
  String get settingsPromptRight => 'Right';

  @override
  String get settingsSidebarWidth => 'Sidebar Width';

  @override
  String get settingsSidebarWidthDesc =>
      'Choose a preset, or drag the sidebar\'s edge. Double-click the edge to reset it';

  @override
  String get settingsSidebarCompact => 'Compact';

  @override
  String get settingsSidebarNormal => 'Normal';

  @override
  String get toolsTextGen => 'Text Gen';

  @override
  String get textGenTitle => 'Text Generation';

  @override
  String get textGenInput => 'Input';

  @override
  String get textGenInputHint => 'The text to continue from…';

  @override
  String get textGenInputNote =>
      'NovelAI text models continue your text — they don\'t follow chat turns.';

  @override
  String get textGenModel => 'Model';

  @override
  String get textGenModelCustom => 'Custom…';

  @override
  String get textGenParameters => 'Parameters';

  @override
  String get textGenPreset => 'Preset';

  @override
  String get textGenTemperature => 'Temperature';

  @override
  String get textGenMaxLength => 'Max length';

  @override
  String get textGenTopP => 'Top P';

  @override
  String get textGenTopK => 'Top K';

  @override
  String get textGenRepetitionPenalty => 'Repetition penalty';

  @override
  String get textGenPhraseRepPen => 'Phrase rep. pen.';

  @override
  String get textGenGenerateUntilSentence => 'Generate until sentence end';

  @override
  String get textGenStopStrings => 'Stop strings';

  @override
  String get textGenStopStringsNote =>
      'One per line. Output is truncated at the first match (client-side).';

  @override
  String get textGenStopStringsHint => 'e.g. an ending line of dialogue';

  @override
  String get textGenGenerate => 'Generate';

  @override
  String get textGenCancel => 'Cancel';

  @override
  String get textGenContinue => 'Continue';

  @override
  String get textGenCopy => 'Copy';

  @override
  String get textGenClear => 'Clear';

  @override
  String get textGenCopied => 'Copied to clipboard';

  @override
  String get textGenOutput => 'Output';

  @override
  String get textGenOutputEmpty => 'Generated text will appear here.';

  @override
  String get textGenHistory => 'History';

  @override
  String get textGenEnableThinking => 'Enable thinking';

  @override
  String get textGenEnableThinkingNote =>
      'GLM emits a private reasoning block before its answer. Forces non-streaming.';

  @override
  String get textGenReasoning => 'Reasoning';

  @override
  String get tagSourcesOpen => 'Tag lists';

  @override
  String get tagSourcesTitle => 'TAG LISTS';

  @override
  String get tagSourcesDesc =>
      'Import Danbooru / e621-style .csv or .json tag lists. Each list is kept separately, can be switched off, and is merged into autocomplete in the order shown (drag to reorder). The bundled list always wins name collisions.';

  @override
  String get tagSourcesImport => 'IMPORT LIST';

  @override
  String get tagSourcesEmpty => 'No imported tag lists yet.';

  @override
  String get tagSourcesBundled => 'Bundled Danbooru list (always on)';

  @override
  String tagSourcesTagCount(int count) {
    return '$count tags';
  }

  @override
  String get tagSourcesUpdate => 'Update from file';

  @override
  String get tagSourcesRename => 'Rename';

  @override
  String get tagSourcesRenameTitle => 'Rename list';

  @override
  String get tagSourcesExport => 'Export';

  @override
  String tagSourcesExported(String name) {
    return 'Exported $name';
  }

  @override
  String get tagSourcesDelete => 'Delete';

  @override
  String tagSourcesDeleteConfirm(String name, int count) {
    return 'Remove \"$name\" ($count tags) from autocomplete? Favourites you set on its tags are kept in case you import it again.';
  }

  @override
  String get tagImportTitle => 'IMPORT TAG LIST';

  @override
  String get tagImportName => 'List name';

  @override
  String tagImportRows(int count) {
    return '$count rows';
  }

  @override
  String get tagImportFormatCsv => 'CSV';

  @override
  String get tagImportFormatCsvHeader => 'CSV with header row';

  @override
  String get tagImportFormatJsonObjects => 'JSON objects';

  @override
  String get tagImportFormatJsonStrings => 'JSON list of names';

  @override
  String get tagImportFormatJsonMap => 'JSON name → count map';

  @override
  String get tagImportFormatText => 'Plain text, one tag per line';

  @override
  String get tagImportFormatUnknown => 'Unrecognised file';

  @override
  String get tagImportColumns => 'Columns';

  @override
  String get tagImportColName => 'Tag name';

  @override
  String get tagImportColCategory => 'Category';

  @override
  String get tagImportColCount => 'Count';

  @override
  String get tagImportColAliases => 'Aliases';

  @override
  String get tagImportColNone => '— none —';

  @override
  String get tagImportProfile => 'Category numbering';

  @override
  String get tagImportProfileDanbooru =>
      'Danbooru (0 general · 1 artist · 3 copyright · 4 character · 5 meta)';

  @override
  String get tagImportProfileE621 => 'e621 (5 species · 7 meta · 8 lore)';

  @override
  String get tagImportProfileE621Merged =>
      'Merged Danbooru + e621 (e621 block at 7–15)';

  @override
  String get tagImportProfileCustom => 'Custom mapping';

  @override
  String get tagImportCustomMapHint =>
      'Map each category value found in the file:';

  @override
  String get tagImportSkipValue => 'Skip rows';

  @override
  String get tagImportMinCount => 'Minimum post count';

  @override
  String tagImportWillImport(int selected, int total) {
    return '$selected of $total tags pass the threshold';
  }

  @override
  String get tagImportCategories => 'Include categories';

  @override
  String get tagImportSpaces => 'Underscores → spaces (NovelAI style)';

  @override
  String get tagImportAliases => 'Import aliases';

  @override
  String get tagImportPreview => 'Preview';

  @override
  String tagImportReplaceExisting(String name) {
    return 'A list named \"$name\" already exists and will be replaced.';
  }

  @override
  String get tagImportButton => 'IMPORT';

  @override
  String tagImportDone(int imported, String name) {
    return 'Imported $imported tags into \"$name\"';
  }

  @override
  String tagImportSkippedSummary(
    int below,
    int category,
    int invalid,
    int duplicate,
  ) {
    return 'skipped $below below count, $category by category, $invalid invalid, $duplicate duplicates';
  }

  @override
  String tagImportFailed(String error) {
    return 'Could not read tag list: $error';
  }

  @override
  String get tagImportEmpty => 'No tags found in this file.';

  @override
  String packTagSourcesSection(int selected, int total) {
    return 'TAG LISTS ($selected/$total)';
  }

  @override
  String get dropOverlay => 'Drop to choose what to do';

  @override
  String get dropTitle => 'What do you want to do with this image?';

  @override
  String dropTitleMany(int count) {
    return 'What do you want to do with these $count images?';
  }

  @override
  String get dropHasMetadata =>
      'This image has metadata! Did you want to import that instead?';

  @override
  String get dropImportSettings => 'Import settings from this image';

  @override
  String get dropImportSettingsDesc =>
      'You choose which parts next. Nothing changes until then.';

  @override
  String get dropImg2img => 'Image to image';

  @override
  String get dropImg2imgDesc => 'Open it in the img2img and inpaint editor';

  @override
  String get dropReference => 'Precise Reference';

  @override
  String get dropReferenceDesc =>
      'Pick what to take from it. Each reference costs 5 Anlas per generated image.';

  @override
  String get dropVibe => 'Vibe Transfer';

  @override
  String get dropVibeDesc =>
      'Sends it to NovelAI to be encoded right away, which may cost Anlas';

  @override
  String dropVibeManyDesc(int count) {
    return 'Sends all $count to NovelAI to be encoded right away, which may cost Anlas for each';
  }

  @override
  String get dropDirectorTools => 'Director Tools';

  @override
  String get dropDirectorToolsDesc =>
      'Open it for background removal, line art, sketch, emotion and more';

  @override
  String dropNotOnModel(String model) {
    return 'Not available on $model yet. Switch to V4.5 to use it.';
  }

  @override
  String get dropVibeConflict =>
      'Off while a Precise Reference is active: NovelAI doesn\'t accept both. Remove or disable the reference first.';

  @override
  String get dropManyHint =>
      'To import settings or open an image in a tool, drop one at a time.';

  @override
  String get dropPastedNoSettings =>
      'A copied picture carries no settings. To import them, copy or drop the image file itself.';

  @override
  String get dropPastedName => 'Pasted image';

  @override
  String dropSkipped(String names) {
    return 'Left out, could not be opened: $names';
  }

  @override
  String dropNotImage(String name) {
    return '$name is not an image the app can read. Use PNG, JPEG, WebP, GIF or BMP.';
  }

  @override
  String dropDamaged(String name) {
    return '$name is damaged or incomplete and can\'t be opened.';
  }

  @override
  String dropTooLarge(String name, int mb, int mp) {
    return '$name is too large. The limit is $mb MB and $mp megapixels.';
  }

  @override
  String dropUnreadable(String name) {
    return '$name could not be read.';
  }

  @override
  String get dropNoneUsable =>
      'None of these files is an image the app can open.';

  @override
  String dropTooMany(int max) {
    return 'Too many files at once. The limit is $max.';
  }

  @override
  String get dropReading => 'Reading image...';

  @override
  String get dropReplaceTitle => 'Replace the image in img2img?';

  @override
  String get dropReplaceConfirm => 'Replace';

  @override
  String get dropReplaceToolsTitle => 'Replace the image in Director Tools?';

  @override
  String get dropReplaceToolsMessage =>
      'Its result will be lost if you haven\'t saved it.';

  @override
  String get dropSettingsImported => 'Settings imported';

  @override
  String dropReferenceAdded(String type) {
    return 'Added as Precise Reference: $type';
  }

  @override
  String dropReferencesAdded(int count, String type) {
    return 'Added $count Precise References: $type';
  }

  @override
  String dropReferenceFailed(String name) {
    return 'Could not use $name as a reference';
  }

  @override
  String get dropVibeEncoding => 'Encoding with NovelAI...';

  @override
  String dropVibesAdded(int count) {
    return 'Added $count vibes';
  }

  @override
  String dropVibesPartial(int done, int count, String error) {
    return 'Added $done of $count vibes, then stopped: $error';
  }

  @override
  String get dropNothingToPaste => 'The clipboard has no text or image';

  @override
  String get guestTurnOnTitle => 'Turn on Guest Mode?';

  @override
  String get guestTurnOnBody =>
      'Your prompts, images and open tools are put away, and come back when you turn it off. What is typed while it\'s on is cleared then, and so are images that were not saved.';

  @override
  String get guestTurnOnPin => 'You\'ll need your PIN to turn it off.';

  @override
  String get guestTurnOnNoPin =>
      'Without a PIN, anyone can turn it off. A PIN also locks the app when it opens.';

  @override
  String get guestTurnOn => 'Turn on';

  @override
  String get guestListWarning =>
      'This shows every image in your gallery, not only the Guest List.';

  @override
  String get guestShowAll => 'Show all';

  @override
  String get guestToolHidden =>
      'Hidden while Guest Mode is on. Nothing in it was changed.';

  @override
  String get guestSettingLocked => 'Turn off Guest Mode to change this';

  @override
  String get guestListAdd => 'Add to Guest List';

  @override
  String get guestListRemove => 'Remove from Guest List';

  @override
  String guestListAdded(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count images added to the Guest List',
      one: '1 image added to the Guest List',
    );
    return '$_temp0';
  }

  @override
  String guestListRemoved(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: '$count images removed from the Guest List',
      one: '1 image removed from the Guest List',
    );
    return '$_temp0';
  }

  @override
  String guestListAddAllConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          'Add $count images to the Guest List? Guests will see all of them.',
      one: 'Add 1 image to the Guest List? Guests will see it.',
    );
    return '$_temp0';
  }

  @override
  String guestListClearConfirm(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other: 'Remove all $count images from the Guest List?',
      one: 'Remove 1 image from the Guest List?',
    );
    return '$_temp0 The images themselves are kept.';
  }

  @override
  String get naiMayBeCharged =>
      'NovelAI\'s answer never arrived. It may have charged for this anyway: check your Anlas before trying again.';

  @override
  String imageSaveFailed(String error) {
    return 'Could not save the image: $error';
  }

  @override
  String guestListReapprove(int count) {
    String _temp0 = intl.Intl.pluralLogic(
      count,
      locale: localeName,
      other:
          '$count images on your Guest List could not be identified after the update and are hidden from guests. Please add them again.',
      one:
          '1 image on your Guest List could not be identified after the update and is hidden from guests. Please add it again.',
    );
    return '$_temp0';
  }
}
