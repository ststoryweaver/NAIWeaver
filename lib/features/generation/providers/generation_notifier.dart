import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:file_picker/file_picker.dart';
import 'package:gal/gal.dart';
import 'package:path/path.dart' as p;
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';
import 'package:super_clipboard/super_clipboard.dart';
import 'package:wakelock_plus/wakelock_plus.dart';
import '../../../core/l10n/l10n_extensions.dart';
import '../../../core/utils/app_snackbar.dart';
import '../../../core/utils/filename_pattern.dart';
import '../../../core/utils/nai_filename.dart';
import '../../../core/utils/unique_file_path.dart';
import '../../../core/utils/web_download.dart';
import '../../../core/services/image_exporter.dart';
import '../../../core/services/saf_export_service.dart';
import '../../../core/services/save_target_resolver.dart';
import '../../../core/models/nai_model.dart';
import '../../../core/services/preferences_service.dart';
import '../../../core/services/novel_ai_service.dart';
import '../../../core/services/nai_text_service.dart';
import '../../../core/services/wildcard_processor.dart';
import '../../../core/services/presets.dart';
import '../../../core/guest/guest_prompt_tags.dart';
import '../../../core/services/tag_service.dart';
import '../../../core/utils/fixed_settings_metadata.dart';
import '../../../core/utils/image_utils.dart';
import '../../../core/services/wildcard_service.dart';
import '../../../core/utils/tag_suggestion_helper.dart';
import '../../../core/widgets/syntax_highlight_controller.dart';
import '../../../core/services/styles.dart';
import '../../gallery/providers/gallery_notifier.dart';
import '../../tools/providers/tag_library_notifier.dart';
import '../models/nai_character.dart';
import '../models/cascade_generation_result.dart';
import '../models/character_preset.dart';
import '../../tools/cascade/services/cascade_stitching_service.dart';
import '../../tools/img2img/services/focused_inpaint_service.dart';
import '../../tools/img2img/services/img2img_request_builder.dart';
import '../../director_ref/providers/director_ref_notifier.dart';
import '../../vibe_transfer/providers/vibe_transfer_notifier.dart';
import '../../tools/director_tools/providers/director_tools_notifier.dart';
import '../../tools/enhance/providers/enhance_notifier.dart';
import '../../text_gen/providers/text_gen_notifier.dart';
import '../../characters/providers/character_library_notifier.dart';
import 'package:dio/dio.dart';
import '../services/metadata_import_service.dart';
import '../services/session_snapshot_service.dart';
import '../services/model_settings_memory.dart';
import '../services/active_characters.dart';
import '../services/character_manager.dart';
import '../services/preset_service.dart';

/// Outcome of applying a tag suggestion, so the UI can react (e.g. show a
/// "character limit reached" toast). Only [characterLimitReached] needs UI
/// feedback; the others are silent successes.
enum ApplyTagResult {
  /// Inserted into the active text field (ordinary tag, or a saved character
  /// while the insert-target preference is 'main').
  insertedIntoPrompt,

  /// A saved character was added as a new character card.
  addedCharacterCard,

  /// A saved character could not be added because the editor is already at the
  /// model's character maximum. Nothing was inserted.
  characterLimitReached,
}

class GenerationState {
  final Uint8List? generatedImage;
  final bool isLoading;
  final bool isDragging;
  final bool isSettingsExpanded;
  final List<GenerationPreset> presets;
  final List<PromptStyle> styles;
  final List<DanbooruTag> tagSuggestions;
  final String currentTagQuery;

  // Generation Settings
  final double width;
  final double height;
  final double scale;
  final double steps;
  final String sampler;
  final bool smea;
  final bool smeaDyn;
  final bool decrisper;
  /// Noise schedule; only offered on models whose caps allow a picker (V4.5).
  final String noiseSchedule;
  /// Prompt Guidance Rescale (`cfg_rescale`). 0 = off, NovelAI's default.
  final double cfgRescale;
  /// Variety+ (`skip_cfg_above_sigma`). Null = off.
  final double? varietyBoostSigma;
  final bool randomizeSeed;
  final List<String> activeStyleNames;
  final bool isStyleEnabled;
  final String apiKey;
  final bool autoSaveImages;
  final bool hasAuthError;
  final List<NaiCharacter> characters;
  final List<NaiInteraction> interactions;
  final bool showDirectorRefShelf;
  final bool showVibeTransferShelf;
  final bool brightTheme;
  final bool autoPositioning;
  final bool showEditButton;
  final bool showBgRemovalButton;
  final bool showUpscaleButton;
  final bool showEnhanceButton;
  final bool showDirectorToolsButton;
  final bool furryMode;

  /// Active NovelAI image model (replaces the old `useCurated` bool).
  final NaiModel model;

  /// V5 "Transparent BG" toggle (native RGBA output). Ignored on models
  /// without `caps.transparency`.
  final bool transparentBackground;

  /// Last `/user/subscription` read (tier, Anlas, V5 usage battery).
  final NaiSubscription? subscription;
  final String? errorMessage;

  /// The failed request may have been run and charged (see
  /// [mayHaveBeenCharged]), which must be said along with [errorMessage].
  final bool errorMayBeCharged;
  final int? anlas;
  final String characterEditorMode;
  final List<CharacterPreset> characterPresets;
  final bool duplicateImageDetected;

  GenerationState({
    this.generatedImage,
    this.isLoading = false,
    this.isDragging = false,
    this.isSettingsExpanded = false,
    this.presets = const [],
    this.styles = const [],
    this.tagSuggestions = const [],
    this.currentTagQuery = "",
    this.width = 832,
    this.height = 1216,
    this.scale = 5.0,
    this.steps = 28,
    this.sampler = "k_euler_ancestral",
    this.smea = false,
    this.smeaDyn = false,
    this.decrisper = false,
    this.noiseSchedule = 'karras',
    this.cfgRescale = 0,
    this.varietyBoostSigma,
    this.randomizeSeed = true,
    this.activeStyleNames = const [],
    this.isStyleEnabled = true,
    this.apiKey = '',
    this.autoSaveImages = true,
    this.hasAuthError = false,
    this.characters = const [],
    this.interactions = const [],
    this.showDirectorRefShelf = true,
    this.showVibeTransferShelf = true,
    this.brightTheme = true,
    this.autoPositioning = false,
    this.showEditButton = true,
    this.showBgRemovalButton = true,
    this.showUpscaleButton = true,
    this.showEnhanceButton = false,
    this.showDirectorToolsButton = false,
    this.furryMode = false,
    this.model = NaiModel.fallback,
    this.transparentBackground = false,
    this.subscription,
    this.errorMessage,
    this.errorMayBeCharged = false,
    this.anlas,
    this.characterEditorMode = 'expanded',
    this.characterPresets = const [],
    this.duplicateImageDetected = false,
  });

  GenerationState copyWith({
    Uint8List? generatedImage,
    bool? isLoading,
    bool? isDragging,
    bool? isSettingsExpanded,
    List<GenerationPreset>? presets,
    List<PromptStyle>? styles,
    List<DanbooruTag>? tagSuggestions,
    String? currentTagQuery,
    double? width,
    double? height,
    double? scale,
    double? steps,
    String? sampler,
    bool? smea,
    bool? smeaDyn,
    bool? decrisper,
    String? noiseSchedule,
    double? cfgRescale,
    double? varietyBoostSigma,
    bool clearVarietyBoost = false,
    bool? randomizeSeed,
    List<String>? activeStyleNames,
    bool? isStyleEnabled,
    String? apiKey,
    bool? autoSaveImages,
    bool? hasAuthError,
    List<NaiCharacter>? characters,
    List<NaiInteraction>? interactions,
    bool? showDirectorRefShelf,
    bool? showVibeTransferShelf,
    bool? brightTheme,
    bool? autoPositioning,
    bool? showEditButton,
    bool? showBgRemovalButton,
    bool? showUpscaleButton,
    bool? showEnhanceButton,
    bool? showDirectorToolsButton,
    bool? furryMode,
    NaiModel? model,
    bool? transparentBackground,
    NaiSubscription? subscription,
    bool clearSubscription = false,
    String? errorMessage,
    bool errorMayBeCharged = false,
    bool clearErrorMessage = false,
    int? anlas,
    bool clearAnlas = false,
    String? characterEditorMode,
    List<CharacterPreset>? characterPresets,
    bool? duplicateImageDetected,
  }) {
    return GenerationState(
      generatedImage: generatedImage ?? this.generatedImage,
      isLoading: isLoading ?? this.isLoading,
      isDragging: isDragging ?? this.isDragging,
      isSettingsExpanded: isSettingsExpanded ?? this.isSettingsExpanded,
      presets: presets ?? this.presets,
      styles: styles ?? this.styles,
      tagSuggestions: tagSuggestions ?? this.tagSuggestions,
      currentTagQuery: currentTagQuery ?? this.currentTagQuery,
      width: width ?? this.width,
      height: height ?? this.height,
      scale: scale ?? this.scale,
      steps: steps ?? this.steps,
      sampler: sampler ?? this.sampler,
      smea: smea ?? this.smea,
      smeaDyn: smeaDyn ?? this.smeaDyn,
      decrisper: decrisper ?? this.decrisper,
      noiseSchedule: noiseSchedule ?? this.noiseSchedule,
      cfgRescale: cfgRescale ?? this.cfgRescale,
      varietyBoostSigma: clearVarietyBoost
          ? null
          : (varietyBoostSigma ?? this.varietyBoostSigma),
      randomizeSeed: randomizeSeed ?? this.randomizeSeed,
      activeStyleNames: activeStyleNames ?? this.activeStyleNames,
      isStyleEnabled: isStyleEnabled ?? this.isStyleEnabled,
      apiKey: apiKey ?? this.apiKey,
      autoSaveImages: autoSaveImages ?? this.autoSaveImages,
      hasAuthError: hasAuthError ?? this.hasAuthError,
      characters: characters ?? this.characters,
      interactions: interactions ?? this.interactions,
      showDirectorRefShelf: showDirectorRefShelf ?? this.showDirectorRefShelf,
      showVibeTransferShelf: showVibeTransferShelf ?? this.showVibeTransferShelf,
      brightTheme: brightTheme ?? this.brightTheme,
      autoPositioning: autoPositioning ?? this.autoPositioning,
      showEditButton: showEditButton ?? this.showEditButton,
      showBgRemovalButton: showBgRemovalButton ?? this.showBgRemovalButton,
      showUpscaleButton: showUpscaleButton ?? this.showUpscaleButton,
      showEnhanceButton: showEnhanceButton ?? this.showEnhanceButton,
      showDirectorToolsButton: showDirectorToolsButton ?? this.showDirectorToolsButton,
      furryMode: furryMode ?? this.furryMode,
      model: model ?? this.model,
      transparentBackground: transparentBackground ?? this.transparentBackground,
      subscription: clearSubscription ? null : (subscription ?? this.subscription),
      errorMessage: clearErrorMessage ? null : (errorMessage ?? this.errorMessage),
      errorMayBeCharged: !clearErrorMessage &&
          (errorMessage != null ? errorMayBeCharged : this.errorMayBeCharged),
      anlas: clearAnlas ? null : (anlas ?? this.anlas),
      characterEditorMode: characterEditorMode ?? this.characterEditorMode,
      characterPresets: characterPresets ?? this.characterPresets,
      duplicateImageDetected: duplicateImageDetected ?? this.duplicateImageDetected,
    );
  }
}

class GenerationNotifier extends ChangeNotifier {
  GenerationState _state = GenerationState();
  GenerationState get state => _state;

  late NovelAIService _service;
  final NovelAIService Function(String) _serviceFactory;
  NovelAIService get service => _service;
  late final WildcardProcessor _wildcardProcessor;
  final TagService _tagService;
  final WildcardService _wildcardService;
  final PreferencesService _prefs;
  String _outputDir;
  GalleryNotifier? _galleryNotifier;
  DirectorRefNotifier? _directorRefNotifier;
  VibeTransferNotifier? _vibeTransferNotifier;
  DirectorToolsNotifier? _directorToolsNotifier;
  EnhanceNotifier? _enhanceNotifier;
  TextGenNotifier? _textGenNotifier;
  CharacterLibraryNotifier? _characterLibrary;
  NaiTextService _textService = NaiTextService('');

  // Extracted services
  final MetadataImportService _metadataImportService = MetadataImportService();
  late final SessionSnapshotService _sessionService;
  late final CharacterManager _characterManager;
  late final PresetFileService _presetService;

  /// Per-model steps / guidance memory + per-style override (item 5).
  final RenderSettingsCoordinator _render = RenderSettingsCoordinator();

  TagService get tagService => _tagService;
  WildcardService get wildcardService => _wildcardService;
  String get presetsFilePath => _presetService.presetsFilePath;
  String get stylesFilePath => _presetService.stylesFilePath;

  Map<String, dynamic>? _lastMetadata;

  /// Metadata of the image currently on screen (null when unknown, in which
  /// case SAVE / album actions are disabled rather than writing a wrong record).
  Map<String, dynamic>? get lastMetadata => _lastMetadata;

  /// Whether [saveCurrentImage] has what it needs; it does nothing otherwise.
  bool get canSaveCurrentImage =>
      _state.generatedImage != null && _lastMetadata != null;
  bool _imageSaved = false;
  bool get imageSaved => _imageSaved;
  String? _lastSavedBasename;
  String? get lastSavedBasename => _lastSavedBasename;
  Uint8List? _previousImageBytes;

  /// Filenames already triggered as web downloads this session. Web has no
  /// filesystem to probe for collisions like [uniqueFilePath] does, so we track
  /// emitted names here and apply the same `_(2)`, `_(3)`, … suffix convention
  /// when [_buildFileName] yields a name we've handed out before.
  final Set<String> _webDownloadedNames = {};

  /// The user's own notifier when this one is the blank workspace of Guest
  /// Mode, null otherwise. A guest workspace keeps prompts, presets and render
  /// settings in memory: it never writes the session, a preset file or a
  /// remembered setting, so none of the user's can be replaced by its own.
  final GenerationNotifier? _guestOf;
  bool get isGuestWorkspace => _guestOf != null;

  /// Guest Mode was turned off while a job of this workspace may be running:
  /// its image can no longer be seen here, so it is saved whatever the
  /// auto-save setting says.
  bool _retired = false;
  bool get _savesResults => _state.autoSaveImages || _retired;

  /// Completes when presets, settings and the saved session have been loaded.
  late final Future<void> ready;

  Timer? _tagDebounce;
  Timer? _sessionSaveDebounce;
  bool _sessionReady = false;
  final SyntaxHighlightController promptController = SyntaxHighlightController();
  final SyntaxHighlightController negativePromptController = SyntaxHighlightController(
    text: ""
  );

  static const String defaultNegativePrompt = "lowres, {bad}, error, fewer, extra, missing, worst quality, jpeg artifacts, bad quality, watermark, unfinished, displeasing, chromatic aberration, signature, extra digits, artistic error, username, scan, [abstract]";
  final TextEditingController seedController = TextEditingController();

  GenerationNotifier({
    required PreferencesService preferences,
    required TagService tagService,
    required WildcardService wildcardService,
    required String outputDir,
    required String presetsFilePath,
    required String stylesFilePath,
    NovelAIService Function(String) serviceFactory = NovelAIService.new,
    GalleryNotifier? galleryNotifier,
    CharacterLibraryNotifier? characterLibrary,
  }) : this._(
          preferences: preferences,
          tagService: tagService,
          wildcardService: wildcardService,
          outputDir: outputDir,
          presetsFilePath: presetsFilePath,
          stylesFilePath: stylesFilePath,
          serviceFactory: serviceFactory,
          galleryNotifier: galleryNotifier,
          characterLibrary: characterLibrary,
        );

  /// A blank workspace for Guest Mode with [owner]'s settings, but none of
  /// their prompts, images, characters or presets.
  GenerationNotifier.guest(GenerationNotifier owner)
      : this._(
          preferences: owner._prefs,
          tagService: owner._tagService,
          wildcardService: owner._wildcardService,
          outputDir: owner._outputDir,
          presetsFilePath: owner.presetsFilePath,
          stylesFilePath: owner.stylesFilePath,
          serviceFactory: owner._serviceFactory,
          galleryNotifier: owner._galleryNotifier,
          characterLibrary: owner._characterLibrary,
          guestOf: owner,
        );

  GenerationNotifier._({
    required PreferencesService preferences,
    required TagService tagService,
    required WildcardService wildcardService,
    required String outputDir,
    required String presetsFilePath,
    required String stylesFilePath,
    required NovelAIService Function(String) serviceFactory,
    GalleryNotifier? galleryNotifier,
    CharacterLibraryNotifier? characterLibrary,
    GenerationNotifier? guestOf,
  }) : _guestOf = guestOf,
       _serviceFactory = serviceFactory,
       _prefs = preferences,
       _tagService = tagService,
       _wildcardService = wildcardService,
       _outputDir = outputDir,
       _galleryNotifier = galleryNotifier,
       _characterLibrary = characterLibrary {
    _service = _serviceFactory('');
    _wildcardProcessor = WildcardProcessor(wildcardDir: wildcardService.wildcardDir, wildcardService: _wildcardService);
    _presetService = PresetFileService(presetsFilePath: presetsFilePath, stylesFilePath: stylesFilePath);
    _sessionService = SessionSnapshotService(
      sessionFilePath: p.join(p.dirname(presetsFilePath), 'session_snapshot.json'),
    );
    _characterManager = CharacterManager(prefs: _prefs);
    negativePromptController.text = "";
    if (guestOf == null) {
      ready = _loadInitialData();
    } else {
      _adoptSettings(guestOf);
      ready = _adoptWhenLoaded(guestOf);
    }
  }

  Future<void> _adoptWhenLoaded(GenerationNotifier owner) async {
    try {
      await owner.ready;
    } catch (e) {
      debugPrint('Guest workspace: settings not loaded: $e');
    }
    if (_retired) return;
    _adoptSettings(owner);
    if (_state.anlas == null && _state.apiKey.isNotEmpty) unawaited(fetchAnlas());
  }

  /// Takes over what is not private: account, model, render settings, styles
  /// and which buttons show. Text boxes, seed, image, characters and presets
  /// stay as they are.
  void _adoptSettings(GenerationNotifier owner) {
    _service = owner._service;
    _textService = owner._textService;
    _vibeTransferNotifier?.updateService(_service);
    _directorToolsNotifier?.updateService(_service);
    _enhanceNotifier?.updateService(_service);
    _textGenNotifier?.updateService(_textService);
    _render.memory = ModelSettingsMemory.decode(owner._render.memory.encode());
    final o = owner._state;
    _state = _state.copyWith(
      styles: o.styles,
      activeStyleNames: o.activeStyleNames,
      isStyleEnabled: o.isStyleEnabled,
      width: o.width,
      height: o.height,
      scale: o.scale,
      steps: o.steps,
      sampler: o.sampler,
      smea: o.smea,
      smeaDyn: o.smeaDyn,
      decrisper: o.decrisper,
      noiseSchedule: o.noiseSchedule,
      cfgRescale: o.cfgRescale,
      varietyBoostSigma: o.varietyBoostSigma,
      clearVarietyBoost: o.varietyBoostSigma == null,
      furryMode: o.furryMode,
      model: o.model,
      transparentBackground: o.transparentBackground,
      autoPositioning: o.autoPositioning,
      subscription: o.subscription,
      anlas: o.anlas,
      apiKey: o.apiKey,
    );
    _adoptAppSettings(o);
    _propagateModel();
    _syncStyleOverride();
    notifyListeners();
  }

  void _adoptAppSettings(GenerationState from) {
    _state = _state.copyWith(
      autoSaveImages: from.autoSaveImages,
      showDirectorRefShelf: from.showDirectorRefShelf,
      showVibeTransferShelf: from.showVibeTransferShelf,
      brightTheme: from.brightTheme,
      showEditButton: from.showEditButton,
      showBgRemovalButton: from.showBgRemovalButton,
      showUpscaleButton: from.showUpscaleButton,
      showEnhanceButton: from.showEnhanceButton,
      showDirectorToolsButton: from.showDirectorToolsButton,
      characterEditorMode: from.characterEditorMode,
    );
  }

  /// Guest Mode was turned off. App settings changed on the Settings page
  /// meanwhile are already saved and reach the user's own notifier here;
  /// nothing else of this workspace does.
  void retireGuestWorkspace() {
    final owner = _guestOf;
    if (owner == null || _retired) return;
    _retired = true;
    _tagDebounce?.cancel();
    _textGenNotifier?.cancel();
    unawaited(owner.ready.catchError((_) {}).then((_) {
      if (_appSettingsTouched) owner._adoptAppSettings(_state);
      owner.notifyListeners();
    }));
  }

  /// Whether an app setting was changed here (they start as the owner's).
  bool _appSettingsTouched = false;

  void updateGalleryNotifier(GalleryNotifier galleryNotifier) {
    _galleryNotifier = galleryNotifier;
  }

  void updateCharacterLibraryNotifier(CharacterLibraryNotifier notifier) {
    _characterLibrary = notifier;
  }

  void updateDirectorRefNotifier(DirectorRefNotifier notifier) {
    _directorRefNotifier = notifier;
  }

  void updateVibeTransferNotifier(VibeTransferNotifier notifier) {
    _vibeTransferNotifier = notifier;
    notifier.updateService(_service);
    notifier.updateModel(_state.model);
  }

  void updateDirectorToolsNotifier(DirectorToolsNotifier notifier) {
    _directorToolsNotifier = notifier;
    notifier.updateService(_service);
  }

  void updateEnhanceNotifier(EnhanceNotifier notifier) {
    _enhanceNotifier = notifier;
    notifier.updateService(_service);
    notifier.updateModel(_state.model);
    // Live getter, so Enhance always renders with the current session
    // settings (issue #35) — no re-push needed when a slider moves.
    notifier.updateRenderSettingsSource(() => (
          noiseSchedule: _state.noiseSchedule,
          cfgRescale: _state.cfgRescale,
          varietyBoostSigma: _state.varietyBoostSigma,
          transparentBackground: _state.transparentBackground,
        ));
    notifier.updateGuestTagsSource(() => _guestTags);
  }

  void updateTextGenNotifier(TextGenNotifier notifier) {
    _textGenNotifier = notifier;
    notifier.updateService(_textService);
  }

  void setOutputDir(String dir) {
    _outputDir = dir;
    _guestOf?.setOutputDir(dir);
  }

  Future<void> _loadInitialData() async {
    await _tagService.loadTags();
    await _wildcardService.refresh();
    final presets = await _presetService.loadPresets();
    final styles = await _presetService.loadStyles();

    // Default style selection: the bundled V4.5 light UC ("Light V4.5 - NAI",
    // or its pre-0.9.3 name), or those marked as default, or first available
    List<String> initialActiveStyles = [];
    final bundledLight = styles
        .where((s) => s.name == "Light V4.5 - NAI" || s.name == "Light - NAI")
        .map((s) => s.name)
        .toList();
    if (bundledLight.isNotEmpty) {
      initialActiveStyles = [bundledLight.first];
    } else {
      final defaultStyleNames = styles.where((s) => s.isDefault).map((s) => s.name).toList();
      initialActiveStyles = defaultStyleNames.isNotEmpty
          ? defaultStyleNames
          : (styles.isNotEmpty ? [styles.first.name] : <String>[]);
    }
    // The bundled default is a V4.5 style; a V5 user gets that family's
    // default instead (or nothing) rather than a style made for the other one.
    initialActiveStyles = reconcileActiveStylesForModel(
      activeStyleNames: initialActiveStyles,
      styles: styles,
      model: _prefs.naiModel,
    );

    final apiKey = await _prefs.getApiKey();
    // Per-model steps / guidance: prefs keep it alive with rememberSession
    // off; the session snapshot (restored below) refreshes it when on.
    _render.memory = ModelSettingsMemory.decode(_prefs.modelRenderSettings);
    final remembered = _render.memory.entryFor(_prefs.naiModel.family);
    _service = _serviceFactory(apiKey);
    _textService = NaiTextService(apiKey);
    _vibeTransferNotifier?.updateService(_service);
    _directorToolsNotifier?.updateService(_service);
    _enhanceNotifier?.updateService(_service);
    _textGenNotifier?.updateService(_textService);

    _state = _state.copyWith(
      presets: presets,
      styles: styles,
      activeStyleNames: initialActiveStyles,
      steps: remembered?.steps,
      scale: remembered?.scale,
      apiKey: apiKey,
      autoSaveImages: _prefs.autoSaveImages,
      showDirectorRefShelf: _prefs.showDirectorRefShelf,
      showVibeTransferShelf: _prefs.showVibeTransferShelf,
      brightTheme: _prefs.brightTheme,
      showEditButton: _prefs.showEditButton,
      showBgRemovalButton: _prefs.showBgRemovalButton,
      showUpscaleButton: _prefs.showUpscaleButton,
      showEnhanceButton: _prefs.showEnhanceButton,
      showDirectorToolsButton: _prefs.showDirectorToolsButton,
      furryMode: _prefs.furryMode,
      model: _prefs.naiModel,
      characterEditorMode: _prefs.characterEditorMode,
    );
    _propagateModel();
    _syncStyleOverride();
    loadCharacterPresets();
    notifyListeners();

    await _restoreSessionSnapshot();
    _sessionReady = true;

    fetchAnlas();
  }

  /// Refreshes Anlas + the V5 usage battery from `/user/subscription`.
  Future<void> fetchAnlas() async {
    final sub = await _service.getSubscription();
    _state = _state.copyWith(
      anlas: sub?.anlas,
      clearAnlas: sub == null,
      subscription: sub,
      clearSubscription: sub == null,
    );
    notifyListeners();
  }

  /// Pre-flight cost classification for the next txt2img render
  /// (free / V5 allowance / costs Anlas / unknown). Counts only what
  /// [generate] would send: Precise References the model takes, and vibes
  /// only when the model takes them and no reference is sent.
  NaiCostKind get costKind {
    final caps = _state.model.caps;
    final refs = caps.characterReference
        ? (_directorRefNotifier?.references
                .where((r) => r.enabled && r.isSendable(v5: caps.preciseReferenceV5))
                .length ??
            0)
        : 0;
    final vibes = caps.vibeTransfer && refs == 0
        ? (_vibeTransferNotifier?.vibes.where((v) => v.enabled).length ?? 0)
        : 0;
    return estimateCostKind(
      model: _state.model,
      width: _state.width.toInt(),
      height: _state.height.toInt(),
      steps: _state.steps.toInt(),
      subscription: _state.subscription,
      preciseReferences: refs,
      vibes: vibes,
    );
  }

  /// Styles the user may pick for the active model (see [stylesForModel]).
  List<PromptStyle> get stylesForCurrentModel =>
      stylesForModel(_state.styles, _state.model);

  /// Styles [stylesForCurrentModel] leaves out because they target the other
  /// family only.
  int get hiddenStyleCountForCurrentModel =>
      hiddenStyleCount(_state.styles, _state.model);

  RenderValues get _currentRender => (steps: _state.steps, scale: _state.scale);

  /// Active styles resolved in selection order (unknown names skipped).
  List<PromptStyle> _activeStyles() => _state.activeStyleNames
      .map((n) => _state.styles.where((s) => s.name == n).firstOrNull)
      .whereType<PromptStyle>()
      .toList();

  /// Applies the first active style's steps / guidance override, or lifts it
  /// (restoring the per-model values) once no active style has one.
  void _syncStyleOverride() {
    final v = _render.syncStyleOverride(
      activeStyles: _activeStyles(),
      stylesEnabled: _state.isStyleEnabled,
      family: _state.model.family,
      current: _currentRender,
    );
    if (v != _currentRender) _state = _state.copyWith(steps: v.steps, scale: v.scale);
  }

  /// Name of the style whose steps / guidance are currently applied, if any.
  String? get renderOverrideStyleName => _render.overrideStyleName;

  /// Steps / guidance remembered per model family (read-only view).
  ModelSettingsMemory get modelSettingsMemory => _render.memory;

  void _persistModelMemory() {
    if (isGuestWorkspace) return;
    _prefs.setModelRenderSettings(_render.memory.encode());
  }

  /// Pushes the active model to the helpers that issue their own requests.
  void _propagateModel() {
    _vibeTransferNotifier?.updateModel(_state.model);
    _enhanceNotifier?.updateModel(_state.model);
  }

  Future<void> reloadPresetsAndStyles() async {
    final presets =
        isGuestWorkspace ? null : await _presetService.loadPresets();
    final styles = await _presetService.loadStyles();
    _state = _state.copyWith(presets: presets, styles: styles);
    _syncStyleOverride();
    notifyListeners();
  }

  Future<void> updateApiKey(String key) async {
    final owner = _guestOf;
    // The user's own workspace gets the key at once, for when it is back.
    if (owner != null) {
      await owner.updateApiKey(key);
    } else {
      await _prefs.setApiKey(key);
    }
    _service = _serviceFactory(key);
    _textService = NaiTextService(key);
    _vibeTransferNotifier?.updateService(_service);
    _directorToolsNotifier?.updateService(_service);
    _enhanceNotifier?.updateService(_service);
    _textGenNotifier?.updateService(_textService);
    _state = _state.copyWith(apiKey: key, hasAuthError: false);
    notifyListeners();
  }

  Future<void> toggleAutoSave(bool value) async {
    _appSettingsTouched = true;
    await _prefs.setAutoSaveImages(value);
    _state = _state.copyWith(autoSaveImages: value);
    notifyListeners();
  }

  Future<void> toggleBrightTheme() async {
    _appSettingsTouched = true;
    final newVal = !_state.brightTheme;
    await _prefs.setBrightTheme(newVal);
    _state = _state.copyWith(brightTheme: newVal);
    notifyListeners();
  }

  Future<void> toggleDirectorRefShelf() async {
    _appSettingsTouched = true;
    final newVal = !_state.showDirectorRefShelf;
    await _prefs.setShowDirectorRefShelf(newVal);
    _state = _state.copyWith(showDirectorRefShelf: newVal);
    notifyListeners();
  }

  Future<void> toggleVibeTransferShelf() async {
    _appSettingsTouched = true;
    final newVal = !_state.showVibeTransferShelf;
    await _prefs.setShowVibeTransferShelf(newVal);
    _state = _state.copyWith(showVibeTransferShelf: newVal);
    notifyListeners();
  }

  Future<void> toggleShowEditButton() async {
    _appSettingsTouched = true;
    final newVal = !_state.showEditButton;
    await _prefs.setShowEditButton(newVal);
    _state = _state.copyWith(showEditButton: newVal);
    notifyListeners();
  }

  Future<void> toggleShowBgRemovalButton() async {
    _appSettingsTouched = true;
    final newVal = !_state.showBgRemovalButton;
    await _prefs.setShowBgRemovalButton(newVal);
    _state = _state.copyWith(showBgRemovalButton: newVal);
    notifyListeners();
  }

  Future<void> toggleShowUpscaleButton() async {
    _appSettingsTouched = true;
    final newVal = !_state.showUpscaleButton;
    await _prefs.setShowUpscaleButton(newVal);
    _state = _state.copyWith(showUpscaleButton: newVal);
    notifyListeners();
  }

  Future<void> toggleShowEnhanceButton() async {
    _appSettingsTouched = true;
    final newVal = !_state.showEnhanceButton;
    await _prefs.setShowEnhanceButton(newVal);
    _state = _state.copyWith(showEnhanceButton: newVal);
    notifyListeners();
  }

  Future<void> toggleShowDirectorToolsButton() async {
    _appSettingsTouched = true;
    final newVal = !_state.showDirectorToolsButton;
    await _prefs.setShowDirectorToolsButton(newVal);
    _state = _state.copyWith(showDirectorToolsButton: newVal);
    notifyListeners();
  }

  void setLoading(bool value) {
    _state = _state.copyWith(isLoading: value);
    notifyListeners();
  }

  void setAutoPositioning(bool value) {
    _state = _state.copyWith(autoPositioning: value);
    notifyListeners();
  }

  void clearError() {
    _state = _state.copyWith(clearErrorMessage: true);
    notifyListeners();
  }

  void clearAuthError() {
    _state = _state.copyWith(hasAuthError: false);
    notifyListeners();
  }

  void clearDuplicateWarning() {
    _state = _state.copyWith(duplicateImageDetected: false);
    notifyListeners();
  }

  void toggleSettings() {
    _state = _state.copyWith(isSettingsExpanded: !_state.isSettingsExpanded);
    notifyListeners();
  }

  void setDragging(bool dragging) {
    _state = _state.copyWith(isDragging: dragging);
    notifyListeners();
  }

  void updateSettings({
    double? width,
    double? height,
    double? steps,
    double? scale,
    String? sampler,
    bool? smea,
    bool? smeaDyn,
    bool? decrisper,
    String? noiseSchedule,
    double? cfgRescale,
    double? varietyBoostSigma,
    bool clearVarietyBoost = false,
    bool? randomizeSeed,
    List<String>? activeStyleNames,
    bool? isStyleEnabled,
    List<NaiCharacter>? characters,
    bool? furryMode,
    NaiModel? model,
    bool? transparentBackground,
  }) {
    if (!isGuestWorkspace) {
      if (furryMode != null) _prefs.setFurryMode(furryMode);
      if (model != null) _prefs.setNaiModel(model);
    }
    final userEditedRender = steps != null || scale != null;
    final oldFamily = _state.model.family;
    if (model != null && model.family != oldFamily) {
      // A style made only for the previous family is swapped for the new
      // family's default (or dropped); styles that target both are untouched.
      activeStyleNames = reconcileActiveStylesForModel(
        activeStyleNames: activeStyleNames ?? _state.activeStyleNames,
        styles: _state.styles,
        model: model,
      );
      // Steps / guidance: park the current values under the old family and
      // bring back what the user last used on the new one. Explicit
      // arguments win; a never-used family keeps the current values — model
      // defaults are never applied implicitly (that is the DEFAULTS button).
      final remembered = _render.switchFamily(
        from: oldFamily,
        to: model.family,
        current: _currentRender,
      );
      steps ??= remembered.steps;
      scale ??= remembered.scale;
      _persistModelMemory();
    }
    _state = _state.copyWith(
      width: width,
      height: height,
      steps: steps,
      scale: scale,
      sampler: sampler,
      smea: smea,
      smeaDyn: smeaDyn,
      decrisper: decrisper,
      noiseSchedule: noiseSchedule,
      cfgRescale: cfgRescale,
      varietyBoostSigma: varietyBoostSigma,
      clearVarietyBoost: clearVarietyBoost,
      randomizeSeed: randomizeSeed,
      activeStyleNames: activeStyleNames,
      isStyleEnabled: isStyleEnabled,
      characters: characters,
      furryMode: furryMode,
      model: model,
      transparentBackground: transparentBackground,
    );
    if (userEditedRender) {
      _render.rememberEdit(_state.model.family, _currentRender);
      _persistModelMemory();
    }
    if (model != null || activeStyleNames != null || isStyleEnabled != null) {
      _syncStyleOverride();
    }
    if (model != null) _propagateModel();
    notifyListeners();
  }

  /// "Reset to model defaults": NovelAI's own steps / scale / sampler for the
  /// active model (V5: 23 / 7.0, V4.5: 23 / 5.0). Never applied implicitly on
  /// a model switch — a user's tuned values are theirs. On a model with fixed
  /// steps and sampler only the scale is reset: the user's own are not shown
  /// there, so they must not change unseen.
  void applyModelDefaults() {
    final d = _state.model.defaults;
    final fixed = _state.model.caps.fixedSettings != null;
    _state = _state.copyWith(
      steps: fixed ? null : d.steps.toDouble(),
      scale: d.scale,
      sampler: fixed ? null : d.sampler,
    );
    _render.rememberEdit(_state.model.family, _currentRender);
    _persistModelMemory();
    notifyListeners();
  }

  void addCharacter({String name = '', String prompt = '', String uc = ''}) {
    final result = _characterManager.addCharacter(_state.characters,
        name: name,
        prompt: prompt,
        uc: uc,
        maxCharacters: _state.model.maxCharacters);
    if (result == null) return;
    _state = _state.copyWith(characters: result);
    notifyListeners();
  }

  void updateCharacter(int index, NaiCharacter character) {
    final result = _characterManager.updateCharacter(_state.characters, index, character);
    if (result == null) return;
    _state = _state.copyWith(characters: result);
    notifyListeners();
  }

  /// Turns a character on or off. Its text, position and interactions are kept.
  void setCharacterEnabled(int index, bool enabled) {
    if (index < 0 || index >= _state.characters.length) return;
    updateCharacter(
        index, _state.characters[index].copyWith(enabled: enabled));
  }

  void removeCharacter(int index) {
    final result = _characterManager.removeCharacter(
      _state.characters, _state.interactions, index);
    if (result == null) return;
    _state = _state.copyWith(
      characters: result.characters,
      interactions: result.interactions,
    );
    notifyListeners();
  }

  void updateInteraction(NaiInteraction interaction, {NaiInteraction? replacing}) {
    final updated = _characterManager.updateInteraction(
      _state.interactions, interaction, replacing: replacing);
    _state = _state.copyWith(interactions: updated);
    notifyListeners();
  }

  /// Shows [image] (e.g. a cascade beat preview) in the main viewer. When the
  /// bytes differ from what is on screen, save/album tracking resets and
  /// [metadata] becomes the record used for saving it; leaving it null means
  /// the image cannot be saved from here, which beats embedding the previous
  /// generation's prompt and seed into it.
  void setGeneratedImage(Uint8List? image, {Map<String, dynamic>? metadata}) {
    if (!identical(_state.generatedImage, image)) {
      _lastSavedBasename = null;
      _imageSaved = false;
      _lastMetadata = metadata;
    }
    _state = _state.copyWith(generatedImage: image);
    notifyListeners();
  }

  /// Point album/save tracking at a file already on disk for the image now
  /// on screen (e.g. switching cascade beats). Null means this image is unsaved.
  void adoptSavedBasename(String? basename) {
    _lastSavedBasename = basename;
    _imageSaved = basename != null;
    notifyListeners();
  }

  Future<void> saveCurrentImage() async {
    final image = _state.generatedImage;
    final metadata = _lastMetadata;
    if (image == null || metadata == null) return;

    // Web has no filesystem; trigger a browser download of the image (with
    // metadata injected) instead so the SAVE button isn't a silent no-op.
    if (kIsWeb) {
      final name = await _downloadInBrowser(image, metadata);
      if (name != null) _recordSaved(image, name);
      notifyListeners();
      return;
    }

    final savedFile = await _saveToDisk(image, metadata);
    if (savedFile != null) {
      _galleryNotifier?.addFile(savedFile, DateTime.now());
      _recordSaved(image, p.basename(savedFile.path));
      notifyListeners();

      await _autoExportIfEnabled(image, metadata: metadata);
    }
  }

  /// Downloads [image] with its record on web and returns the file name, or
  /// null after putting the reason in the state.
  Future<String?> _downloadInBrowser(
      Uint8List image, Map<String, dynamic> metadata) async {
    try {
      final name = '${_uniqueWebName(_buildFileName(metadata))}.png';
      final bytes = await compute(
          injectMetadata, {'bytes': image, 'metadata': metadata});
      if (!downloadBytes(bytes, name)) {
        throw StateError('the download did not start');
      }
      _webDownloadedNames.add(name);
      return name;
    } catch (e) {
      debugPrint('Save error: $e');
      _state = _state.copyWith(errorMessage: 'SAVE FAILED: $e');
      return null;
    }
  }

  /// Notes that [image] was saved as [basename], unless another image took its
  /// place in the viewer while it was being written.
  void _recordSaved(Uint8List image, String basename) {
    if (!identical(_state.generatedImage, image)) return;
    _imageSaved = true;
    _lastSavedBasename = basename;
  }

  /// Ensures image is saved and returns its basename for album assignment.
  Future<String?> ensureSavedAndGetBasename() async {
    if (_lastSavedBasename != null) return _lastSavedBasename;
    final image = _state.generatedImage;
    final metadata = _lastMetadata;
    if (image == null || metadata == null) return null;
    final savedFile = await _saveToDisk(image, metadata);
    if (savedFile != null) {
      _galleryNotifier?.addFile(savedFile, DateTime.now());
      final basename = p.basename(savedFile.path);
      _recordSaved(image, basename);
      notifyListeners();
      return basename;
    }
    return null;
  }

  /// Copies the current generated image to the system clipboard.
  /// On desktop, uses super_clipboard for native image copy.
  /// On mobile, uses share_plus to share the image (native clipboard is unreliable).
  Future<void> copyToClipboard(BuildContext context) async {
    if (_state.generatedImage == null) return;

    // Mobile: use share sheet (super_clipboard's native lib is missing on Android)
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      try {
        final timestamp = DateFormat('yyyyMMdd_HHmmssSSS').format(DateTime.now());
        await Share.shareXFiles(
          [XFile.fromData(_state.generatedImage!, mimeType: 'image/png', name: 'Gen_$timestamp.png')],
        );
      } catch (e) {
        if (context.mounted) {
          showAppSnackBar(context, 'Share failed: $e', color: const Color(0xFFF44336));
        }
      }
      return;
    }

    // Desktop: use super_clipboard for native image clipboard
    try {
      final item = DataWriterItem();
      item.add(Formats.png(_state.generatedImage!));
      final clipboard = SystemClipboard.instance;
      if (clipboard != null) {
        await clipboard.write([item]);
        if (context.mounted) {
          showAppSnackBar(context, 'COPIED TO CLIPBOARD', color: const Color(0xFF4CAF50));
        }
        return;
      }
    } catch (_) {}
    if (context.mounted) {
      showAppSnackBar(context, 'CLIPBOARD NOT AVAILABLE', color: const Color(0xFFF44336));
    }
  }

  /// Exports the current generated image to the custom folder, device gallery, or file dialog.
  Future<void> exportToDevice(BuildContext context) async {
    final image = _state.generatedImage;
    if (image == null) return;
    final savedBasename = _lastSavedBasename;
    final strip = _prefs.stripMetadataOnExport;
    try {
      final fallbackName = _lastMetadata != null
          ? _buildFileName(_lastMetadata!)
          : 'Gen_${DateFormat('yyyyMMdd_HHmmssSSS').format(DateTime.now())}';
      // Custom filename pattern (issue #27) for the device-gallery target,
      // which is flat and can't be counted, so `<digits>` stays at 1 there.
      // Folder targets (plain or SAF) resolve their own patterned target below.
      final exportName = _patternedName(_lastMetadata, fallbackName);

      // If a custom export folder is set, write directly there (any platform)
      final customFolder = _prefs.exportFolderPath;
      if (customFolder.isNotEmpty && !kIsWeb) {
        // For a SAF (SD-card) target, verify we still hold the write grant —
        // the card may have been removed or permission revoked. For a legacy
        // plain filesystem path on Android, scoped storage makes it unreachable.
        // Either way a clear message beats the cryptic PathAccessException
        // users used to see (issue #13).
        final unreachable = SafExportService.isStalePlainPath(customFolder) ||
            (SafExportService.isSafUri(customFolder) &&
                !await SafExportService.instance.hasWriteAccess(customFolder));
        if (unreachable) {
          if (context.mounted) {
            showAppSnackBar(context,
                'EXPORT FOLDER UNAVAILABLE — RE-PICK IT IN SETTINGS',
                color: const Color(0xFFF44336));
          }
          return;
        }
        final bytes = await prepareExportBytes(image, strip: strip);
        // Both plain folders and SAF trees honor the path pattern's
        // auto-subfolders and per-folder <digits> counting (issue #27).
        final target = await _patternedTarget(
            customFolder, _lastMetadata ?? const {}, fallbackName);
        await writePngExport(target.dir, target.base, bytes);
        if (context.mounted) {
          final label = SafExportService.isSafUri(customFolder)
              ? 'SD CARD'
              : p.basename(customFolder).toUpperCase();
          showAppSnackBar(context, 'SAVED TO $label', color: const Color(0xFF4CAF50));
        }
        return;
      }

      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        await _exportBytesToMobileGallery(
            await prepareExportBytes(image, strip: strip), exportName);
        if (context.mounted) {
          showAppSnackBar(context, context.l.gallerySavedToDevice, color: const Color(0xFF4CAF50));
        }
      } else {
        // Desktop: show save file dialog
        final result = await FilePicker.platform.saveFile(
          dialogTitle: 'Export Image',
          fileName: '$exportName.png',
          type: FileType.image,
        );
        if (result == null) return;
        final written = await writePickedExport(
          result,
          await prepareExportBytes(image, strip: strip),
          isOriginal: await _isLibraryFile(result, savedBasename),
        );
        if (context.mounted) {
          showAppSnackBar(context, 'SAVED TO ${p.basename(written).toUpperCase()}', color: const Color(0xFF4CAF50));
        }
      }
    } catch (e) {
      if (context.mounted) {
        showAppSnackBar(context, 'Export failed: $e', color: const Color(0xFFF44336));
      }
    }
  }

  Future<void> _exportBytesToMobileGallery(Uint8List bytes, String exportName) async {
    await requireGalleryAccess();
    final album = _prefs.exportAlbumName;
    await Gal.putImageBytes(bytes, name: exportName, album: album);
  }

  /// Whether [path] is the library's own copy, saved as [savedBasename]. Only
  /// the basename is tracked, so any library subfolder counts.
  Future<bool> _isLibraryFile(String path, String? savedBasename) async {
    if (savedBasename == null) return false;
    try {
      final file = await File(path).resolveSymbolicLinks();
      final library = await Directory(_outputDir).resolveSymbolicLinks();
      return p.isWithin(library, file) && p.basename(file) == savedBasename;
    } on FileSystemException {
      return false; // nothing there yet
    }
  }

  /// Copies a just-saved render to the export folder or, on a phone, the device
  /// gallery. Does nothing on desktop without an export folder, or when that
  /// folder is the library: the image is already saved there.
  Future<void> _autoExportIfEnabled(
    Uint8List image, {
    Map<String, dynamic>? metadata,
  }) async {
    if (!_prefs.autoExportToDevice) return;
    final exportMetadata = metadata ?? _lastMetadata;
    final strip = _prefs.stripMetadataOnExport;
    try {
      final fallbackName = exportMetadata != null
          ? _buildFileName(exportMetadata)
          : 'Gen_${DateFormat('yyyyMMdd_HHmmssSSS').format(DateTime.now())}';

      // Custom folder takes priority on all platforms — but a legacy plain
      // filesystem path is unreachable under Android scoped storage (issue
      // #13), so skip it and fall through to the device gallery rather than
      // throwing a PathAccessException into the catch below (which would
      // silently drop the auto-export).
      final customFolder = _prefs.exportFolderPath;
      if (customFolder.isNotEmpty &&
          !kIsWeb &&
          !SafExportService.isStalePlainPath(customFolder)) {
        if (await isSamePath(customFolder, _outputDir)) return;
        final target = await _patternedTarget(
            customFolder, exportMetadata ?? const {}, fallbackName);
        // A subfolder pattern can lead back into the library.
        if (await isSamePath(target.dir, _outputDir)) return;
        await writePngExport(target.dir, target.base,
            await prepareExportBytes(image, strip: strip));
        return;
      }

      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        await _exportBytesToMobileGallery(
            await prepareExportBytes(image, strip: strip),
            _patternedName(exportMetadata, fallbackName));
      }
    } on MetadataStripException catch (e) {
      _state = _state.copyWith(errorMessage: 'AUTO-EXPORT FAILED: $e');
      notifyListeners();
    } catch (e) {
      debugPrint('Auto-export failed: $e');
    }
  }

  void removeInteraction(NaiInteraction interaction) {
    final updated = _characterManager.removeInteraction(_state.interactions, interaction);
    _state = _state.copyWith(interactions: updated);
    notifyListeners();
  }

  // — Character Editor Mode —

  Future<void> setCharacterEditorMode(String mode) async {
    _appSettingsTouched = true;
    await _prefs.setCharacterEditorMode(mode);
    _state = _state.copyWith(characterEditorMode: mode);
    notifyListeners();
  }

  // — Character Presets —

  void loadCharacterPresets() {
    if (isGuestWorkspace) return;
    final presets = _characterManager.loadPresets();
    if (presets.isEmpty) return;
    _state = _state.copyWith(characterPresets: presets);
  }

  Future<void> saveCharacterPreset(CharacterPreset preset) async {
    final updated = List<CharacterPreset>.from(_state.characterPresets)
      ..add(preset);
    _state = _state.copyWith(characterPresets: updated);
    notifyListeners();
    if (isGuestWorkspace) return;
    await _characterManager.persistPresets(updated);
  }

  Future<void> deleteCharacterPreset(String id) async {
    final updated = List<CharacterPreset>.from(_state.characterPresets)
      ..removeWhere((p) => p.id == id);
    _state = _state.copyWith(characterPresets: updated);
    notifyListeners();
    if (isGuestWorkspace) return;
    await _characterManager.persistPresets(updated);
  }

  /// Merges imported character presets (from a backup pack) into the current
  /// set, keyed by id, and persists. Used by the pack importer. False when they
  /// could not be stored.
  Future<bool> importCharacterPresets(List<CharacterPreset> incoming) async {
    final merged = List<CharacterPreset>.from(_state.characterPresets);
    for (final preset in incoming) {
      final idx = merged.indexWhere((p) => p.id == preset.id);
      if (idx >= 0) {
        merged[idx] = preset;
      } else {
        merged.add(preset);
      }
    }
    _state = _state.copyWith(characterPresets: merged);
    notifyListeners();
    if (isGuestWorkspace) return true;
    return _characterManager.persistPresets(merged);
  }

  void applyCharacterPreset(int charIndex, CharacterPreset preset) {
    final result = _characterManager.applyCharacterPreset(
      _state.characters, charIndex, preset);
    if (result == null) return;
    _state = _state.copyWith(characters: result);
    notifyListeners();
  }

  static ({String? prefix, String? suffix, String? negative}) resolveStyles({
    required bool isStyleEnabled,
    required List<String> activeStyleNames,
    required List<PromptStyle> styles,
    bool furryMode = false,
  }) {
    String? combinedPrefix;
    String? combinedSuffix;
    String? styleNegativeContent;

    if (isStyleEnabled && activeStyleNames.isNotEmpty) {
      final List<String> prefixes = [];
      final List<String> suffixes = [];
      final List<String> negatives = [];

      for (final styleName in activeStyleNames) {
        try {
          final style = styles.firstWhere((s) => s.name == styleName);
          if (style.prefix.isNotEmpty) prefixes.add(style.prefix);
          if (style.suffix.isNotEmpty) suffixes.add(style.suffix);
          if (style.negativeContent.isNotEmpty) negatives.add(style.negativeContent);
        } catch (e) {
          debugPrint('resolveStyles: style "$styleName" not found');
        }
      }

      if (prefixes.isNotEmpty) combinedPrefix = prefixes.join("");
      if (suffixes.isNotEmpty) combinedSuffix = suffixes.join("");
      if (negatives.isNotEmpty) styleNegativeContent = negatives.join("");
    }

    if (furryMode) {
      combinedPrefix = "fur dataset, ${combinedPrefix ?? ''}";
    }

    return (prefix: combinedPrefix, suffix: combinedSuffix, negative: styleNegativeContent);
  }

  void toggleStyle(String name) {
    final current = List<String>.from(_state.activeStyleNames);
    if (current.contains(name)) {
      current.remove(name);
    } else {
      current.add(name);
    }
    _state = _state.copyWith(activeStyleNames: current);
    _syncStyleOverride();
    notifyListeners();
  }

  /// A style was renamed in the editor: keep it selected under its new name
  /// (the active list is by name), including its steps / guidance override.
  /// The editor reloads the style list right after, which re-syncs the
  /// override against the renamed entry.
  void renameActiveStyle(String oldName, String newName) {
    if (oldName == newName) return;
    final current = List<String>.from(_state.activeStyleNames);
    final i = current.indexOf(oldName);
    if (i < 0) return;
    if (current.contains(newName)) {
      current.removeAt(i);
    } else {
      current[i] = newName;
    }
    _state = _state.copyWith(activeStyleNames: current);
    _render.renameOverrideStyle(oldName, newName);
    notifyListeners();
  }

  /// Expands wildcards, then resolves tag aliases: the processing every
  /// user-typed prompt gets before it is sent (txt2img and img2img alike).
  Future<String> _processPromptText(String text) async =>
      _tagService.resolveAliases(await _wildcardProcessor.process(text));

  Future<List<NaiCharacter>> _processCharacterPrompts(
          List<NaiCharacter> characters) =>
      Future.wait(characters.map((c) async => c.copyWith(
            prompt: await _processPromptText(c.prompt),
            uc: await _processPromptText(c.uc),
          )));

  /// The Guest Prompt Tags a request starting now gets. Read once when a job
  /// starts, so turning Guest Mode on or off meanwhile changes nothing.
  GuestPromptTags get _guestTags => _galleryNotifier?.demoMode == true
      ? GuestPromptTags(
          positive: _prefs.demoPositivePrefix,
          negative: _prefs.demoNegativePrefix,
        )
      : GuestPromptTags.none;

  /// Notes the prompts without [tags] in [metadata], so that using or
  /// importing the image does not put them in the user's prompt boxes.
  void _recordUserPrompts(
    Map<String, dynamic> metadata,
    GuestPromptTags tags, {
    required String prompt,
    required String negative,
    String? styleNegative,
  }) {
    metadata[guestTagsKey] = true;
    metadata[guestTaggedPromptKey] = tags.applyToPrompt(prompt);
    metadata[guestTaggedNegativeKey] = tags.applyToNegative(negative);
    metadata['original_prompt'] = prompt;
    metadata['original_negative_prompt'] = negative;
    if (metadata.containsKey(unsentNegativeKey)) {
      metadata[unsentNegativeKey] = sanitizePromptForNai(
          styleNegative == null || styleNegative.isEmpty
              ? negative
              : '$negative, $styleNegative');
    }
  }

  Future<void> generate() async {
    final guestTags = _guestTags;
    clearTagSuggestions();

    _state = _state.copyWith(isLoading: true, hasAuthError: false);
    notifyListeners();

    // Keep screen/CPU awake during generation to prevent network drops
    if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
      try { WakelockPlus.enable(); } catch (_) {}
    }

    try {
      final resolvedPrompt = await _processPromptText(promptController.text);

      final finalPrompt = guestTags.applyToPrompt(resolvedPrompt);

      int seed;
      if (_state.randomizeSeed) {
        seed = math.Random().nextInt(4294967295);
        seedController.text = seed.toString();
      } else {
        seed = int.tryParse(seedController.text) ?? 0;
      }

      final styleResult = resolveStyles(
        isStyleEnabled: _state.isStyleEnabled,
        activeStyleNames: _state.activeStyleNames,
        styles: _state.styles,
        furryMode: _state.furryMode,
      );
      String? combinedPrefix = styleResult.prefix;
      String? combinedSuffix = styleResult.suffix;
      String? styleNegativeContent = styleResult.negative;

      final userNegative =
          await _processPromptText(negativePromptController.text);
      final baseNegative = guestTags.applyToNegative(userNegative);
      final fullNegativePrompt = styleNegativeContent != null ? "$baseNegative, $styleNegativeContent" : baseNegative;

      // V5 has Precise Reference (V5-shaped) but no Vibe Transfer; data a
      // model cannot take is kept but not sent (the builder drops it too).
      final caps = _state.model.caps;
      final dirPayload = caps.characterReference
          ? _directorRefNotifier?.buildPayload(caps)
          : null;
      final vibePayload =
          caps.vibeTransfer ? _vibeTransferNotifier?.buildPayload() : null;

      // Process wildcards in character prompts. Characters that are off are
      // dropped first so they don't advance sequential wildcards.
      final active =
          ActiveCharacters.of(_state.characters, _state.interactions);
      final processedCharacters =
          await _processCharacterPrompts(active.characters);

      final result = await _service.generateImage(
        prompt: finalPrompt,
        negativePrompt: fullNegativePrompt,
        width: _state.width.toInt(),
        height: _state.height.toInt(),
        scale: _state.scale,
        steps: _state.steps.toInt(),
        sampler: _state.sampler,
        smea: _state.smea,
        smeaDyn: _state.smeaDyn,
        decrisper: _state.decrisper,
        noiseSchedule: _state.noiseSchedule,
        cfgRescale: _state.cfgRescale,
        varietyBoostSigma: _state.varietyBoostSigma,
        seed: seed,
        promptPrefix: combinedPrefix,
        promptSuffix: combinedSuffix,
        characters: processedCharacters,
        interactions: active.interactions,
        useCoords: active.characters.isNotEmpty ? !_state.autoPositioning : false,
        directorRefImages: dirPayload?.images,
        directorRefDescriptions: dirPayload?.descriptions,
        directorRefStrengths: dirPayload?.strengths,
        directorRefSecondaryStrengths: dirPayload?.secondaryStrengths,
        directorRefInfoExtracted: dirPayload?.infoExtracted,
        vibeTransferImages: vibePayload?.vibeVectors,
        vibeTransferStrengths: vibePayload?.strengths,
        vibeTransferInfoExtracted: vibePayload?.infoExtracted,
        model: _state.model,
        transparentBackground: _state.transparentBackground,
      );

      // Save active style info in metadata for round-trip restore
      result.metadata['active_style_names'] =
          (_state.isStyleEnabled && _state.activeStyleNames.isNotEmpty)
              ? _state.activeStyleNames
              : <String>[];
      result.metadata['is_style_enabled'] = _state.isStyleEnabled;
      // What the user typed, without Guest Prompt Tags: importing the image
      // must not put them in the prompt boxes.
      result.metadata['original_negative_prompt'] = userNegative;
      if (!guestTags.isEmpty) {
        _recordUserPrompts(result.metadata, guestTags,
            prompt: resolvedPrompt,
            negative: userNegative,
            styleNegative: styleNegativeContent);
      }

      final isDuplicate = _previousImageBytes != null &&
          listEquals(result.imageBytes, _previousImageBytes);
      _previousImageBytes = Uint8List.fromList(result.imageBytes);

      _lastMetadata = result.metadata;
      _imageSaved = false;
      _lastSavedBasename = null;
      _state = _state.copyWith(
        generatedImage: result.imageBytes,
        duplicateImageDetected: isDuplicate,
      );
      if (_savesResults) {
        final savedFile = await _saveToDisk(result.imageBytes, result.metadata);
        if (savedFile != null) {
          _galleryNotifier?.addFile(savedFile, DateTime.now());
          _recordSaved(result.imageBytes, p.basename(savedFile.path));
          await _autoExportIfEnabled(result.imageBytes, metadata: result.metadata);
        }
      }
    } on UnauthorizedException {
      _state = _state.copyWith(hasAuthError: true);
    } catch (e) {
      debugPrint("Generation error: $e");
      _state = _state.copyWith(errorMessage: _formatError(e), errorMayBeCharged: mayHaveBeenCharged(e));
    } finally {
      _state = _state.copyWith(isLoading: false);
      notifyListeners();
      fetchAnlas();
      if (!kIsWeb && (Platform.isAndroid || Platform.isIOS)) {
        try { WakelockPlus.disable(); } catch (_) {}
      }
    }
  }

  /// Generates a NovelAI-style filename from the prompt and seed.
  /// Format: `<prompt> s-<seed>.png`, matching NAI's own convention (issue #28).
  String _buildFileName(Map<String, dynamic> metadata, {String prefix = 'Gen'}) {
    try {
      final prompt = (metadata['prompt'] as String? ?? '').trim();
      final seed = metadata['seed']?.toString() ?? '';
      if (prompt.isNotEmpty && seed.isNotEmpty) {
        return naiFilenameBase(prompt, seed);
      }
    } catch (_) {}
    // Fallback to timestamp
    return '${prefix}_${DateFormat('yyyyMMdd_HHmmssSSS').format(DateTime.now())}';
  }

  /// Name of the default-save album — the album a fresh save lands in — for
  /// the `<album>` pattern token, or '' when none is configured.
  String _defaultSaveAlbumName() {
    final id = _prefs.defaultSaveAlbumId;
    if (id == null || id.isEmpty) return '';
    final albums = _galleryNotifier?.albums;
    if (albums == null) return '';
    for (final album in albums) {
      if (album.id == id) return album.name;
    }
    return '';
  }

  /// Applies the custom filename pattern (issue #27) with [sequence] for
  /// `<digits>` tokens. Returns [fallback] when no pattern is set, when
  /// prompt/seed are unavailable (the same condition under which the
  /// NAI-style default itself applies), or when the pattern expands to
  /// nothing. Used directly for the device-gallery target, whose album is
  /// flat and can't be counted — there `<digits>` stays at 1.
  String _patternedName(Map<String, dynamic>? metadata, String fallback,
      {int sequence = 1}) {
    final pattern = _prefs.filenamePattern;
    if (pattern.isEmpty || metadata == null) return fallback;
    final prompt = (metadata['prompt'] as String? ?? '').trim();
    final seed = metadata['seed']?.toString() ?? '';
    if (prompt.isEmpty || seed.isEmpty) return fallback;
    final expanded = expandFilenamePattern(
        pattern,
        FilenamePatternContext(
          prompt: prompt,
          seed: seed,
          savedAt: DateTime.now(),
          albumName: _defaultSaveAlbumName(),
          sequence: sequence,
        ));
    return expanded.isEmpty ? fallback : expanded;
  }

  /// Resolves the destination folder and filename base for a save under
  /// [baseDir] — a plain directory or a SAF tree URI (SD card / picked
  /// folder on Android) — from the pattern settings (issue #27). The path
  /// pattern can add auto-subfolders; `<digits>` counts the images already in
  /// the final folder, so counters reset per subfolder on either target.
  Future<SaveTarget> _patternedTarget(String baseDir,
      Map<String, dynamic> metadata, String fallbackBase) {
    return resolvePatternedSaveTarget(
      baseDir: baseDir,
      savePathPattern: _prefs.savePathPattern,
      filenamePattern: _prefs.filenamePattern,
      prompt: metadata['prompt'] as String? ?? '',
      seed: metadata['seed']?.toString() ?? '',
      fallbackBase: fallbackBase,
      albumName: _defaultSaveAlbumName(),
    );
  }

  /// Returns [baseName] if it hasn't been downloaded this session, otherwise
  /// appends `_(2)`, `_(3)`, … — the same convention as [uniqueFilePath], but
  /// tracked in memory since web has no filesystem to probe. The returned name
  /// is the bare base (no extension); the caller adds `.png`.
  String _uniqueWebName(String baseName) {
    if (!_webDownloadedNames.contains('$baseName.png')) return baseName;
    var i = 2;
    while (_webDownloadedNames.contains('${baseName}_($i).png')) {
      i++;
    }
    return '${baseName}_($i)';
  }

  Future<File?> _saveToDisk(Uint8List bytes, Map<String, dynamic> metadata, {String prefix = 'Gen', String? timestamp}) async {
    // No filesystem on web. Bytes remain in memory for the SAVE button, except
    // that a retired guest workspace has none any more: a download is the only
    // way left to keep that image.
    if (kIsWeb) {
      if (_retired) await _downloadInBrowser(bytes, metadata);
      return null;
    }
    try {
      // Explicit-timestamp saves (img2img Src/Gen pairs) keep their fixed
      // names and flat location; the pattern settings apply to standard
      // generation saves (issue #27).
      final target = timestamp != null
          ? SaveTarget(_outputDir, '${prefix}_$timestamp')
          : await _patternedTarget(
              _outputDir, metadata, _buildFileName(metadata, prefix: prefix));
      final directory = Directory(target.dir);
      if (!await directory.exists()) {
        await directory.create(recursive: true);
      }

      final filePath = await uniqueFilePath(directory.path, target.base, 'png');

      // Losing the app's extra metadata is better than losing the image:
      // NovelAI's bytes already carry its own Comment record.
      Uint8List bytesWithMetadata;
      try {
        bytesWithMetadata = await compute(injectMetadata, {
          'bytes': bytes,
          'metadata': metadata,
        });
      } catch (e) {
        debugPrint('Metadata injection failed, saving raw image: $e');
        bytesWithMetadata = bytes;
      }

      final file = File(filePath);
      await file.writeAsBytes(bytesWithMetadata);
      return file;
    } catch (e) {
      // Used to be debugPrint only, so a failed auto-save was invisible.
      debugPrint("Save error: $e");
      _state = _state.copyWith(errorMessage: 'SAVE FAILED: $e');
      notifyListeners();
      return null;
    }
  }

  void handleTagSuggestions(String text, TextSelection selection) {
    if (_galleryNotifier?.demoMode == true) {
      clearTagSuggestions();
      return;
    }
    _tagDebounce?.cancel();
    _tagDebounce = Timer(const Duration(milliseconds: 150), () {
      if (_galleryNotifier?.demoMode == true) return;
      final result = TagSuggestionHelper.getSuggestions(
        text: text,
        selection: selection,
        tagService: _tagService,
        supportFavorites: true,
        wildcardService: _wildcardService,
        characterSuggestionsFor: _characterLibrary == null
            ? null
            : (q) => _characterLibrary!.suggestionTags(q),
      );
      _state = _state.copyWith(
        tagSuggestions: result.suggestions,
        currentTagQuery: result.query,
      );
      notifyListeners();
    });
  }

  void clearTagSuggestions() {
    if (_state.tagSuggestions.isEmpty) return;
    _state = _state.copyWith(tagSuggestions: [], currentTagQuery: "");
    notifyListeners();
  }

  ApplyTagResult applyTagSuggestion(DanbooruTag tag) {
    // A saved character picked from the main prompt box can either be added as
    // its own character card (default) or inserted as plain expanded tags into
    // the main prompt, controlled by the insert-target preference.
    if (tag.typeName == 'saved_character' && _prefs.charInsertTarget == 'editor') {
      final result = _addSavedCharacterAsCard(tag);
      // Clear the just-typed query from the prompt regardless of outcome, so the
      // partial name the user typed doesn't linger.
      _clearCurrentQueryWord();
      _state = _state.copyWith(tagSuggestions: [], currentTagQuery: "");
      notifyListeners();
      return result;
    }

    TagSuggestionHelper.applyTag(promptController, tag);
    // A saved character inserted into the GLOBAL prompt routes its negative
    // tags to the GLOBAL negative prompt.
    if (tag.typeName == 'saved_character') {
      TagSuggestionHelper.appendNegatives(negativePromptController, tag.negativeExpansion);
    }
    _state = _state.copyWith(tagSuggestions: [], currentTagQuery: "");
    notifyListeners();
    return ApplyTagResult.insertedIntoPrompt;
  }

  /// Adds [tag] (a `saved_character` suggestion) as a new character card, with
  /// its expansion as the card prompt and negative expansion as the card UC.
  /// Returns [ApplyTagResult.characterLimitReached] without mutating state when
  /// the editor is already at the model's character maximum.
  ApplyTagResult _addSavedCharacterAsCard(DanbooruTag tag) {
    if (_state.characters.length >= _state.model.maxCharacters) {
      return ApplyTagResult.characterLimitReached;
    }
    final prompt = (tag.expansion != null && tag.expansion!.trim().isNotEmpty)
        ? tag.expansion!.trim()
        : tag.tag;
    addCharacter(
      name: tag.tag,
      prompt: prompt,
      uc: (tag.negativeExpansion ?? '').trim(),
    );
    // Ensure the editor is expanded so the new card is visible.
    if (_state.characterEditorMode != 'expanded') {
      setCharacterEditorMode('expanded');
    }
    return ApplyTagResult.addedCharacterCard;
  }

  /// Removes the partial word the user was typing at the cursor in the main
  /// prompt (the text after the last `,`/`|` delimiter), trimming any trailing
  /// separator left behind. Used when a saved character is routed to the editor
  /// rather than inserted inline.
  void _clearCurrentQueryWord() {
    final text = promptController.text;
    final sel = promptController.selection;
    final cursor = sel.isValid ? sel.baseOffset : text.length;
    final beforeCursor = text.substring(0, cursor);
    final afterCursor = text.substring(cursor);
    final lastDelimiter = beforeCursor.lastIndexOf(RegExp(r'[,|]'));
    final prefix = beforeCursor.substring(0, lastDelimiter + 1).trimRight();
    final newText = (prefix.isEmpty ? '' : '$prefix ') + afterCursor.trimLeft();
    promptController.value = TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(
        offset: prefix.isEmpty ? 0 : prefix.length + 1,
      ),
    );
  }

  /// Parse metadata from a PNG file without applying it to state.
  Future<MetadataImportResult> parseImageMetadata(File file) async {
    return _metadataImportService.parseImageMetadata(
      file,
      smartStyleImport: _prefs.smartStyleImport,
      availableStyles: _state.styles,
    );
  }

  /// What could be imported from an image whose [metadata] was already
  /// extracted, or null when there is nothing usable in it.
  MetadataImportResult? importableMetadata(Uint8List bytes, Map<String, String>? metadata) {
    try {
      final result = _metadataImportService.resultFrom(
        metadata,
        bytes,
        smartStyleImport: _prefs.smartStyleImport,
        availableStyles: _state.styles,
      );
      return result.availableCategories.isEmpty ? null : result;
    } catch (_) {
      return null;
    }
  }

  /// Apply a parsed metadata result, importing only the selected categories.
  ///
  /// The viewer shows the imported file afterwards, which has no record to be
  /// saved with. [libraryBasename] is its name when it is a file of the
  /// library, so that it counts as saved and can be put in an album.
  void applyImportedMetadata(MetadataImportResult result, Set<ImportCategory> categories,
      {String? libraryBasename}) {
    if (categories.contains(ImportCategory.prompt)) {
      promptController.value = TextEditingValue(
        text: result.prompt,
        selection: TextSelection.collapsed(offset: result.prompt.length),
      );
    }
    // A Medium image that does not record the user's own negative has none to
    // offer: keep what is in the box.
    if (categories.contains(ImportCategory.negativePrompt) &&
        !(result.negativePrompt.isEmpty &&
            NaiModel.tryParse(result.model)?.caps.fixedSettings != null)) {
      negativePromptController.value = TextEditingValue(
        text: result.negativePrompt,
        selection: TextSelection.collapsed(offset: result.negativePrompt.length),
      );
    }
    if (categories.contains(ImportCategory.seed) && result.seed != null) {
      seedController.text = result.seed!;
    }

    // Parsed once: both the state update and the persist guard below must act
    // on the same value — checking the raw string while applying the parse
    // meant an unrecognized id still persisted (and re-propagated) the
    // current model.
    final importedModel = categories.contains(ImportCategory.settings)
        ? NaiModel.tryParse(result.model)
        : null;

    final imageChanged = !listEquals(result.imageBytes, _state.generatedImage);
    // Imported steps / guidance are explicit: park the current values first.
    if (!_render.overrideActive) _render.rememberEdit(_state.model.family, _currentRender);
    _state = _state.copyWith(
      width: categories.contains(ImportCategory.settings) ? result.width : null,
      height: categories.contains(ImportCategory.settings) ? result.height : null,
      scale: categories.contains(ImportCategory.settings) ? result.scale : null,
      steps: categories.contains(ImportCategory.settings) ? result.steps : null,
      sampler: categories.contains(ImportCategory.settings) ? result.sampler : null,
      smea: categories.contains(ImportCategory.settings) ? result.smea : null,
      smeaDyn: categories.contains(ImportCategory.settings) ? result.smeaDyn : null,
      decrisper: categories.contains(ImportCategory.settings) ? result.decrisper : null,
      noiseSchedule: categories.contains(ImportCategory.settings) ? result.noiseSchedule : null,
      cfgRescale: categories.contains(ImportCategory.settings) ? result.cfgRescale : null,
      varietyBoostSigma: categories.contains(ImportCategory.settings) ? result.varietyBoostSigma : null,
      // NovelAI writes `skip_cfg_above_sigma: null` when Variety+ is off, so
      // an explicit null in the image switches it off here too; an image that
      // predates the key leaves the current setting alone.
      clearVarietyBoost: categories.contains(ImportCategory.settings) &&
          result.hasVarietyBoostKey &&
          result.varietyBoostSigma == null,
      // Unknown / absent model id keeps the current model.
      model: importedModel,
      randomizeSeed: categories.contains(ImportCategory.seed) ? false : null,
      generatedImage: imageChanged ? result.imageBytes : null,
      activeStyleNames: categories.contains(ImportCategory.styles) ? result.activeStyleNames : null,
      isStyleEnabled: categories.contains(ImportCategory.styles) ? result.isStyleEnabled : null,
      characters: categories.contains(ImportCategory.characters) ? result.characters : null,
      interactions: categories.contains(ImportCategory.characters) ? result.interactions : null,
      autoPositioning: categories.contains(ImportCategory.characters) ? result.autoPositioning : null,
    );
    if (importedModel != null) {
      if (!isGuestWorkspace) _prefs.setNaiModel(importedModel);
      _propagateModel();
    }
    if (categories.contains(ImportCategory.settings)) {
      _render.rememberEdit(_state.model.family, _currentRender);
      _persistModelMemory();
    }
    _syncStyleOverride();
    // The preview is now the imported file, which must not be saved or put in
    // an album with the previous image's record.
    if (imageChanged) {
      _lastMetadata = null;
      _lastSavedBasename = null;
      _imageSaved = false;
    }
    if (libraryBasename != null) {
      _lastSavedBasename = libraryBasename;
      _imageSaved = true;
    }
    notifyListeners();
  }

  Future<void> savePreset(String name) async {
    final newPreset = GenerationPreset(
      name: name,
      prompt: promptController.text,
      negativePrompt: negativePromptController.text,
      width: _state.width,
      height: _state.height,
      scale: _state.scale,
      steps: _state.steps,
      sampler: _state.sampler,
      smea: _state.smea,
      smeaDyn: _state.smeaDyn,
      decrisper: _state.decrisper,
      noiseSchedule: _state.noiseSchedule,
      cfgRescale: _state.cfgRescale,
      varietyBoostSigma: _state.varietyBoostSigma,
      model: _state.model.id,
      characters: List<NaiCharacter>.from(_state.characters),
      interactions: List<NaiInteraction>.from(_state.interactions),
      directorReferences: _directorRefNotifier?.references.toList() ?? const [],
      vibeTransfers: _vibeTransferNotifier?.vibes.toList() ?? const [],
    );

    final updatedPresets = List<GenerationPreset>.from(_state.presets)..add(newPreset);
    _state = _state.copyWith(presets: updatedPresets);
    notifyListeners();
    if (isGuestWorkspace) return;
    await _presetService.savePresets(updatedPresets);
  }

  void applyPreset(GenerationPreset preset) {
    promptController.text = preset.prompt;
    negativePromptController.text = preset.negativePrompt;
    // Parsed once — see applyImportedMetadata: the persist guard must act on
    // the parsed model, not the raw string.
    final pinnedModel = NaiModel.tryParse(preset.model);
    final reconciledStyles = pinnedModel == null || pinnedModel.family == _state.model.family
        ? null
        : reconcileActiveStylesForModel(
            activeStyleNames: _state.activeStyleNames,
            styles: _state.styles,
            model: pinnedModel,
          );
    // The preset's steps / guidance are explicit: park the current values
    // under the current family first, then remember the preset's under its.
    if (!_render.overrideActive) _render.rememberEdit(_state.model.family, _currentRender);
    _state = _state.copyWith(
      activeStyleNames: reconciledStyles,
      width: preset.width,
      height: preset.height,
      scale: preset.scale,
      steps: preset.steps,
      sampler: preset.sampler,
      smea: preset.smea,
      smeaDyn: preset.smeaDyn,
      decrisper: preset.decrisper,
      noiseSchedule: preset.noiseSchedule,
      cfgRescale: preset.cfgRescale,
      varietyBoostSigma: preset.varietyBoostSigma,
      clearVarietyBoost: preset.varietyBoostSigma == null,
      // Null = preset pre-dates model pinning; keep the current model.
      model: pinnedModel,
      characters: List<NaiCharacter>.from(preset.characters),
      interactions: List<NaiInteraction>.from(preset.interactions),
    );
    if (preset.directorReferences.isNotEmpty) {
      _directorRefNotifier?.setReferences(preset.directorReferences);
    } else {
      _directorRefNotifier?.clearAll();
    }
    if (preset.vibeTransfers.isNotEmpty) {
      _vibeTransferNotifier?.setVibes(preset.vibeTransfers);
    } else {
      _vibeTransferNotifier?.clearAll();
    }
    if (pinnedModel != null) {
      if (!isGuestWorkspace) _prefs.setNaiModel(pinnedModel);
      _propagateModel();
    }
    _render.rememberEdit(_state.model.family, _currentRender);
    _persistModelMemory();
    _syncStyleOverride();
    notifyListeners();
  }

  Future<void> refreshPresets() async {
    if (isGuestWorkspace) return;
    final presets = await _presetService.loadPresets();
    _state = _state.copyWith(presets: presets);
    notifyListeners();
  }

  Future<void> refreshStyles() async {
    final styles = await _presetService.loadStyles();
    _state = _state.copyWith(styles: styles);
    // A style's override may have been added, edited or removed.
    _syncStyleOverride();
    notifyListeners();
  }

  Future<void> deletePreset(int index) async {
    final updatedPresets =
        List<GenerationPreset>.from(_state.presets)..removeAt(index);
    _state = _state.copyWith(presets: updatedPresets);
    notifyListeners();
    if (isGuestWorkspace) return;
    await _presetService.savePresets(updatedPresets);
  }

  /// [onError] is told why when nothing was made.
  Future<Uint8List?> generateQuickPreview(String tag,
      {TagPreviewSettings? previewSettings,
      void Function(Object error)? onError}) async {
    final settings = previewSettings ?? TagPreviewSettings();
    final guestTags = _guestTags;

    try {
      final seed = settings.seed ?? math.Random().nextInt(4294967295);
      final result = await _service.generateImage(
        prompt: guestTags.applyToPrompt("${settings.positivePrompt}, $tag"),
        negativePrompt: guestTags.applyToNegative(settings.negativePrompt),
        width: settings.width.toInt(),
        height: settings.height.toInt(),
        scale: settings.scale,
        steps: settings.steps,
        sampler: settings.sampler,
        seed: seed,
        model: _state.model,
        // Session-wide render settings (issue #35) apply to previews too, so
        // a preview looks like the render it predicts.
        noiseSchedule: _state.noiseSchedule,
        cfgRescale: _state.cfgRescale,
        varietyBoostSigma: _state.varietyBoostSigma,
        transparentBackground: _state.transparentBackground,
      );

      // Auto-save the preview as well, so it's in the gallery
      if (_savesResults) {
        final savedFile = await _saveToDisk(result.imageBytes, result.metadata);
        if (savedFile != null) {
          _galleryNotifier?.addFile(savedFile, DateTime.now());
          await _autoExportIfEnabled(result.imageBytes);
        }
      }

      return result.imageBytes;
    } catch (e) {
      debugPrint("Quick preview error: $e");
      onError?.call(e);
      return null;
    }
  }

  Future<CascadeGenerationResult?> generateCascadeBeat(CascadeStitchedRequest request) async {
    final guestTags = _guestTags;
    _state = _state.copyWith(isLoading: true, hasAuthError: false);
    notifyListeners();

    try {
      final seed = math.Random().nextInt(4294967295);

      // Process wildcards in cascade prompts
      final processedCaption = await _wildcardProcessor.process(request.baseCaption);
      final processedNeg = await _wildcardProcessor.process(request.negativePrompt);
      final processedChars = await Future.wait(
        request.characters.map((c) async => c.copyWith(
          prompt: await _wildcardProcessor.process(c.prompt),
          uc: await _wildcardProcessor.process(c.uc),
        )),
      );

      final userNegative = [defaultNegativePrompt, processedNeg]
          .where((s) => s.isNotEmpty).join(', ');
      final combinedNegative = guestTags.applyToNegative(userNegative);

      final cascadePrompt = _state.furryMode
          ? "fur dataset, ${guestTags.applyToPrompt(processedCaption)}"
          : guestTags.applyToPrompt(processedCaption);

      final result = await _service.generateImage(
        prompt: cascadePrompt,
        negativePrompt: combinedNegative,
        width: request.width,
        height: request.height,
        scale: request.scale,
        steps: request.steps,
        sampler: request.sampler,
        seed: seed,
        characters: processedChars,
        useCoords: request.useCoords,
        model: _state.model,
        // Session-wide render settings (issue #35): cascade beats must match
        // what the main renders look like, and record the truth in metadata.
        noiseSchedule: _state.noiseSchedule,
        cfgRescale: _state.cfgRescale,
        varietyBoostSigma: _state.varietyBoostSigma,
        transparentBackground: _state.transparentBackground,
      );
      if (!guestTags.isEmpty) {
        _recordUserPrompts(result.metadata, guestTags,
            prompt: processedCaption, negative: userNegative);
      }

      _lastMetadata = result.metadata;
      _imageSaved = false;
      _lastSavedBasename = null;
      _state = _state.copyWith(generatedImage: result.imageBytes);

      // Navigation can replace the viewer's metadata while save/export awaits.
      // Keep this render's record local throughout both operations.
      String? savedBasename;
      if (_savesResults) {
        final savedFile = await _saveToDisk(result.imageBytes, result.metadata);
        if (savedFile != null) {
          savedBasename = p.basename(savedFile.path);
          _galleryNotifier?.addFile(savedFile, DateTime.now());
          _recordSaved(result.imageBytes, savedBasename);
          await _autoExportIfEnabled(result.imageBytes, metadata: result.metadata);
        }
      }

      return CascadeGenerationResult(
        imageBytes: result.imageBytes,
        metadata: result.metadata,
        savedBasename: savedBasename,
      );
    } on UnauthorizedException {
      _state = _state.copyWith(hasAuthError: true);
      return null;
    } catch (e) {
      debugPrint("Cascade generation error: $e");
      _state = _state.copyWith(errorMessage: _formatError(e), errorMayBeCharged: mayHaveBeenCharged(e));
      return null;
    } finally {
      _state = _state.copyWith(isLoading: false);
      notifyListeners();
      fetchAnlas();
    }
  }

  Future<Uint8List?> generateImg2Img(Img2ImgRequest request, {Uint8List? sourceImageBytes}) async {
    final guestTags = _guestTags;
    _state = _state.copyWith(isLoading: true, hasAuthError: false);
    notifyListeners();

    try {
      final seed = _state.randomizeSeed
          ? math.Random().nextInt(4294967295)
          : (int.tryParse(seedController.text) ?? math.Random().nextInt(4294967295));
      if (_state.randomizeSeed) seedController.text = seed.toString();

      // Shape references for the model that actually receives the body: V5
      // Curated inpainting is routed to V4.5 Curated, and V5 Full inpainting
      // does not take Precise Reference at all.
      final action = request.maskBase64 != null ? 'infill' : 'img2img';
      final caps = _state.model.bodyModelFor(action).caps;
      final dirPayload = caps.characterReference &&
              (action != 'infill' || caps.characterReferenceInfill)
          ? _directorRefNotifier?.buildPayload(caps)
          : null;
      // Vibes follow the model the user selected as well as the body model:
      // a V5 Curated inpaint runs on V4.5 Curated, which would accept them,
      // but V5 tells the user vibes are kept and not sent (and >4 cost Anlas).
      final vibePayload = _state.model.caps.vibeTransfer && caps.vibeTransfer
          ? _vibeTransferNotifier?.buildPayload()
          : null;

      // Same wildcard + alias processing as txt2img, so `__name__` and
      // aliases behave identically on the i2i / inpaint page.
      final userPrompt = await _processPromptText(request.prompt);
      final prompt = guestTags.applyToPrompt(userPrompt);
      final userNegative = await _processPromptText(request.negativePrompt);
      final baseNegative = guestTags.applyToNegative(userNegative);
      final styleNegative = request.styleNegative;
      final negativePrompt = styleNegative != null && styleNegative.isNotEmpty
          ? '$baseNegative, $styleNegative'
          : baseNegative;
      final active =
          ActiveCharacters.of(request.characters, request.interactions);
      final characters = await _processCharacterPrompts(active.characters);

      final result = await _service.generateImage(
        prompt: prompt,
        negativePrompt: negativePrompt,
        width: request.width,
        height: request.height,
        scale: request.scale,
        steps: request.steps,
        sampler: request.sampler,
        seed: seed,
        action: action,
        sourceImageBase64: request.sourceImageBase64,
        maskBase64: request.maskBase64,
        img2imgStrength: request.strength,
        img2imgNoise: request.noise,
        img2imgColorCorrect: request.colorCorrect,
        maskBlur: request.maskBase64 != null ? request.maskBlur : null,
        // Schedule / rescale / Variety+ are session-wide sampler settings, so
        // img2img and inpaint honour them the same as txt2img (issue #35).
        noiseSchedule: _state.noiseSchedule,
        cfgRescale: _state.cfgRescale,
        varietyBoostSigma: _state.varietyBoostSigma,
        promptPrefix: request.promptPrefix,
        promptSuffix: request.promptSuffix,
        characters: characters,
        interactions: active.interactions,
        useCoords: active.useCoords(request.useCoords),
        directorRefImages: dirPayload?.images,
        directorRefDescriptions: dirPayload?.descriptions,
        directorRefStrengths: dirPayload?.strengths,
        directorRefSecondaryStrengths: dirPayload?.secondaryStrengths,
        directorRefInfoExtracted: dirPayload?.infoExtracted,
        vibeTransferImages: vibePayload?.vibeVectors,
        vibeTransferStrengths: vibePayload?.strengths,
        vibeTransferInfoExtracted: vibePayload?.infoExtracted,
        model: _state.model,
        transparentBackground: _state.transparentBackground,
      );

      Uint8List finalBytes = result.imageBytes;
      var metadata = result.metadata;
      if (!guestTags.isEmpty) {
        _recordUserPrompts(metadata, guestTags,
            prompt: userPrompt,
            negative: userNegative,
            styleNegative: styleNegative);
      }

      // An infill body's `model` is the inpainting wire id, and V5 Curated
      // inpaints through V4.5 Curated's — so re-importing the image would
      // switch a V5 Curated user to V4.5 Curated. Keep the wire id as the
      // record of what ran, and note the model the user had selected;
      // metadata import prefers it. App record only: NovelAI's Comment chunk
      // is left as NovelAI wrote it.
      if (action == 'infill') {
        metadata = {...metadata, 'base_model': _state.model.id};
      }

      // Focused inpaint generated a crop: paste its masked area back into
      // the full image before anything is shown or saved.
      final focus = request.focusedInpaint;
      if (focus != null) {
        finalBytes = await FocusedInpaint.composite(focus, finalBytes);
        metadata = focus.applyToMetadata(metadata);
      }

      _lastMetadata = metadata;
      _imageSaved = false;
      _lastSavedBasename = null;
      _state = _state.copyWith(generatedImage: finalBytes);

      if (_savesResults) {
        final timestamp = DateFormat('yyyyMMdd_HHmmssSSS').format(DateTime.now());
        String? srcPath;
        if (sourceImageBytes != null && !kIsWeb) {
          try {
            final directory = Directory(_outputDir);
            if (!await directory.exists()) {
              await directory.create(recursive: true);
            }
            srcPath = p.join(directory.path, 'Src_$timestamp.png');
            await File(srcPath).writeAsBytes(sourceImageBytes);
          } catch (e) {
            debugPrint("Source image save error: $e");
          }
        }
        final savedFile = await _saveToDisk(finalBytes, metadata, timestamp: timestamp);
        if (savedFile != null) {
          _galleryNotifier?.addFile(savedFile, DateTime.now());
          _recordSaved(finalBytes, p.basename(savedFile.path));
          await _autoExportIfEnabled(finalBytes, metadata: metadata);
          if (srcPath != null) {
            try { await File(srcPath).delete(); } catch (_) {}
          }
        }
      }

      return finalBytes;
    } on UnauthorizedException {
      _state = _state.copyWith(hasAuthError: true);
      return null;
    } catch (e) {
      debugPrint("Img2Img generation error: $e");
      _state = _state.copyWith(errorMessage: _formatError(e), errorMayBeCharged: mayHaveBeenCharged(e));
      return null;
    } finally {
      _state = _state.copyWith(isLoading: false);
      notifyListeners();
      fetchAnlas();
    }
  }

  String _formatError(Object e) {
    if (e is DioException) {
      final status = e.response?.statusCode;
      if (status != null) return 'API ERROR $status';
      if (e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout) {
        return 'CONNECTION TIMEOUT';
      }
      if (e.type == DioExceptionType.connectionError) {
        return 'CONNECTION ERROR';
      }
      return 'NETWORK ERROR';
    }
    return 'GENERATION FAILED';
  }

  // — Session snapshot (remember session) —

  @override
  void notifyListeners() {
    super.notifyListeners();
    _scheduleSessionSave();
  }

  void _scheduleSessionSave() {
    if (!_sessionReady || !_prefs.rememberSession) return;
    _sessionSaveDebounce?.cancel();
    _sessionSaveDebounce = Timer(const Duration(seconds: 5), () {
      // May have been turned off since the save was scheduled.
      if (_prefs.rememberSession) _saveSessionSnapshot();
    });
  }

  /// Writes a session that is waiting to be saved now.
  void flushSession() {
    if (!(_sessionSaveDebounce?.isActive ?? false)) return;
    _sessionSaveDebounce!.cancel();
    if (_prefs.rememberSession) unawaited(_saveSessionSnapshot());
  }

  Future<void> _saveSessionSnapshot() async {
    final snapshot = SessionSnapshot(
      prompt: promptController.text,
      negativePrompt: negativePromptController.text,
      seed: seedController.text,
      width: _state.width,
      height: _state.height,
      scale: _state.scale,
      steps: _state.steps,
      sampler: _state.sampler,
      smea: _state.smea,
      smeaDyn: _state.smeaDyn,
      decrisper: _state.decrisper,
      noiseSchedule: _state.noiseSchedule,
      cfgRescale: _state.cfgRescale,
      varietyBoostSigma: _state.varietyBoostSigma,
      randomizeSeed: _state.randomizeSeed,
      autoPositioning: _state.autoPositioning,
      activeStyleNames: _state.activeStyleNames,
      isStyleEnabled: _state.isStyleEnabled,
      furryMode: _state.furryMode,
      model: _state.model,
      transparentBackground: _state.transparentBackground,
      characters: _state.characters,
      interactions: _state.interactions,
      directorReferences: _directorRefNotifier?.references.toList() ?? [],
      vibeTransfers: _vibeTransferNotifier?.vibes.toList() ?? [],
      modelSettingsMemory: _render.memory.toJson(),
    );
    await _sessionService.save(snapshot);
  }

  Future<void> _restoreSessionSnapshot() async {
    if (!_prefs.rememberSession) {
      // A leftover file must not be restored if the option is turned on again.
      await _sessionService.delete();
      return;
    }
    final snapshot = await _sessionService.restore();
    if (snapshot == null) return;

    // The snapshot is newer than prefs; an old snapshot without the key
    // leaves the prefs copy in place.
    final memory = ModelSettingsMemory.fromJson(snapshot.modelSettingsMemory);
    if (!memory.isEmpty) _render.memory = memory;

    promptController.text = snapshot.prompt;
    negativePromptController.text = snapshot.negativePrompt;
    seedController.text = snapshot.seed;

    _state = _state.copyWith(
      width: snapshot.width,
      height: snapshot.height,
      scale: snapshot.scale,
      steps: snapshot.steps,
      sampler: snapshot.sampler,
      smea: snapshot.smea,
      smeaDyn: snapshot.smeaDyn,
      decrisper: snapshot.decrisper,
      noiseSchedule: snapshot.noiseSchedule,
      cfgRescale: snapshot.cfgRescale,
      varietyBoostSigma: snapshot.varietyBoostSigma,
      clearVarietyBoost: snapshot.varietyBoostSigma == null,
      randomizeSeed: snapshot.randomizeSeed,
      autoPositioning: snapshot.autoPositioning,
      activeStyleNames: snapshot.activeStyleNames,
      isStyleEnabled: snapshot.isStyleEnabled,
      furryMode: snapshot.furryMode,
      model: snapshot.model,
      transparentBackground: snapshot.transparentBackground,
      characters: snapshot.characters,
      interactions: snapshot.interactions,
    );
    _propagateModel();
    _syncStyleOverride();

    // Restore director references
    if (snapshot.directorReferences.isNotEmpty) {
      _directorRefNotifier?.setReferences(snapshot.directorReferences);
    }

    // Restore vibe transfers
    if (snapshot.vibeTransfers.isNotEmpty) {
      _vibeTransferNotifier?.setVibes(snapshot.vibeTransfers);
    }

    notifyListeners();
  }

  /// Deletes the saved session, including one still being written.
  Future<void> deleteSessionSnapshot() async {
    final owner = _guestOf;
    if (owner != null) return owner.deleteSessionSnapshot();
    _sessionSaveDebounce?.cancel();
    await _sessionService.delete();
    // Does nothing unless the option was turned back on in the meantime.
    _scheduleSessionSave();
  }

  @override
  void dispose() {
    _tagDebounce?.cancel();
    _sessionSaveDebounce?.cancel();
    promptController.dispose();
    negativePromptController.dispose();
    seedController.dispose();
    super.dispose();
  }
}
