# NAIWeaver Architecture

## Directory Structure

```text
lib/
├── main.dart                              # Entry point, MultiProvider setup, root layout
├── core/
│   ├── ml/
│   │   ├── ml_inference_service.dart      # ONNX Runtime inference engine
│   │   ├── ml_model_registry.dart         # Model catalog (8 models across 3 categories)
│   │   ├── ml_model_entry.dart            # Model entry data class
│   │   ├── ml_notifier.dart               # ML state management (ChangeNotifier)
│   │   ├── ml_device_capabilities.dart    # GPU/RAM detection and model recommendations
│   │   ├── ml_upscale_service.dart        # Tiled upscaling pipeline
│   │   ├── ml_segmentation_service.dart   # SAM 2.1-Tiny interactive segmentation
│   │   ├── ml_batch_service.dart          # Batch BG removal and upscaling
│   │   ├── ml_sprite_sheet_service.dart   # Sprite sheet generation from processed images
│   │   ├── ml_download_manager.dart       # Model download with SHA-256 verification
│   │   ├── ml_download_service.dart       # Download progress tracking
│   │   ├── ml_storage_service.dart        # Model file storage management
│   │   └── widgets/
│   │       ├── bg_removal_overlay.dart    # BG removal result overlay
│   │       ├── ml_processing_overlay.dart # ML processing progress overlay
│   │       └── upscale_comparison_view.dart # Before/after comparison for upscale results
│   ├── jukebox/                           # Easter egg: hidden media player
│   │   ├── jukebox_registry.dart          # Song catalog and registration
│   │   ├── midi_sequencer.dart            # MIDI file playback sequencer
│   │   ├── models/
│   │   │   ├── jukebox_song.dart          # Song model (title, artist, file path)
│   │   │   ├── jukebox_soundfont.dart     # Soundfont model
│   │   │   ├── karaoke_style_config.dart  # Karaoke display styling config
│   │   │   └── visualizer_config.dart     # Audio visualizer configuration
│   │   ├── native/
│   │   │   └── fluidsynth_bindings.dart   # FFI bindings for FluidSynth library
│   │   ├── providers/
│   │   │   └── jukebox_notifier.dart      # Jukebox state management (ChangeNotifier)
│   │   ├── services/
│   │   │   ├── custom_song_service.dart   # User-added song management
│   │   │   ├── jukebox_audio_handler.dart # Audio session and media controls
│   │   │   ├── soundfont_download_service.dart # Soundfont download with progress
│   │   │   ├── soundfont_manager.dart     # Soundfont lifecycle management
│   │   │   └── soundfont_storage_service.dart # Soundfont file storage
│   │   ├── synth/
│   │   │   ├── fluidsynth_synthesizer.dart # Desktop synthesizer via FluidSynth FFI
│   │   │   ├── midi_synthesizer.dart      # Synthesizer interface
│   │   │   └── mobile_synthesizer.dart    # Mobile synthesizer via flutter_midi_pro
│   │   └── widgets/
│   │       ├── fullscreen_visualizer.dart # Full-screen audio visualizer
│   │       ├── karaoke_overlay.dart       # Karaoke lyrics overlay
│   │       └── karaoke_visualizer.dart    # Combined karaoke + visualizer widget
│   ├── theme/
│   │   ├── app_theme_config.dart          # Theme config model (17 colors, font, scale, bright mode, JSON serialization)
│   │   ├── vision_tokens.dart             # Semantic design tokens derived from config
│   │   ├── theme_notifier.dart            # Theme state management (ChangeNotifier) with persistence
│   │   ├── theme_extensions.dart          # BuildContext extension: `context.t` for token access
│   │   └── built_in_themes.dart           # 8 built-in theme presets
│   ├── l10n/
│   │   ├── locale_notifier.dart           # Locale state management (ChangeNotifier) with persistence
│   │   └── l10n_extensions.dart           # BuildContext extension: `context.l` for localized strings
│   ├── services/
│   │   ├── novel_ai_service.dart          # NovelAI API client (Dio, ZIP decompression)
│   │   ├── text_gen_service.dart          # NovelAI text-model client (model-aware transport, SSE streaming)
│   │   ├── saf_export_service.dart        # Android Storage Access Framework export (SD-card writes, stale-path detection, ensureSubfolder / nextImageSequence so the save-subfolder pattern and per-subfolder <digits> apply to picked-folder exports)
│   │   ├── save_target_resolver.dart      # resolvePatternedSaveTarget: folder + filename from the pattern settings for a plain dir or SAF tree (shared by generation saves/exports and gallery exports)
│   │   ├── preferences_service.dart       # SharedPreferences wrapper (core preferences)
│   │   ├── preferences/
│   │   │   ├── gallery_preferences.dart   # Gallery-specific preferences
│   │   │   ├── security_preferences.dart  # Security/PIN preferences
│   │   │   ├── ml_preferences.dart        # ML model and processing preferences
│   │   │   └── jukebox_preferences.dart   # Easter egg preferences
│   │   ├── path_service.dart              # Platform-aware directory resolution
│   │   ├── pack_service.dart              # ZIP-based .vpack export/import for presets, styles, wildcards, director refs, saved refs, vibes
│   │   ├── wildcard_service.dart          # Wildcard file I/O and indexing
│   │   ├── wildcard_processor.dart        # __wildcard__ pattern replacement (recursive, 5 levels)
│   │   ├── presets.dart                   # GenerationPreset model + JSON persistence
│   │   ├── styles.dart                    # PromptStyle model (+ `models` = "Works with" V4.5/V5 set, optional steps/CFG override; legacy files load as both) + JSON persistence
│   │   ├── tag_service.dart               # Tag auto-complete: bundled Danbooru list + imported sources merged; sorted-name prefix index
│   │   ├── tag_source_service.dart        # Imported tag lists: manifest + one JSON per source under Tags/sources, favourites sidecar
│   │   ├── tag_list_parser.dart           # Sniff/parse user tag lists (a1111 CSV, header CSV, e621 db_export, JSON, text, gzip)
│   │   ├── reference_library_service.dart # Reference library operations
│   │   └── download_manager.dart          # Generic download manager shared across features
│   ├── utils/
│   │   ├── fixed_settings_metadata.dart   # Import rules for models with fixed settings (V5 Full Medium)
│   │   ├── image_utils.dart               # PNG metadata inject/extract (runs in Isolate)
│   │   ├── nai_coordinate_utils.dart      # Character positioning math
│   │   ├── responsive.dart                # Shared utilities: isMobile(), isDesktopPlatform(), responsiveFont(), touchTarget()
│   │   ├── tag_suggestion_helper.dart     # Tag auto-complete logic shared across features
│   │   ├── tag_suggestion_keyboard.dart   # Tab / Shift+Tab / Enter bindings for a suggestion overlay
│   │   ├── app_snackbar.dart              # Reusable snackbar helper + top-centre overlay toast (used by the gallery viewer)
│   │   ├── file_picker_helper.dart        # Centralized cross-platform file picker (pickImageFiles, pickCustomFiles)
│   │   └── timestamp_utils.dart           # EXIF date extraction and timestamp utilities
│   └── widgets/
│       ├── tag_suggestion_overlay.dart    # Reusable tag suggestion dropdown
│       ├── color_picker_dialog.dart       # Hex color picker with palette grid
│       ├── custom_resolution_dialog.dart  # Custom resolution input with 64-snap validation and save-for-reuse
│       ├── quick_action_overlay.dart      # Floating action buttons on image viewer
│       ├── comparison_slider.dart         # Reusable before/after comparison with zoom/pan
│       ├── confirm_dialog.dart            # Reusable confirmation dialog
│       ├── progress_dialog.dart           # Reusable progress dialog with cancel support
│       ├── value_text_field.dart          # Text field for a value kept elsewhere; keeps cursor, undo and IME input
│       ├── vision_slider.dart             # Themed slider widget
│       ├── section_title.dart             # Reusable section title widget
│       ├── color_swatch_row.dart          # Color swatch row for theme editing
│       └── help_dialog.dart               # Help/info dialog
├── l10n/
│   ├── app_en.arb                         # English translation strings
│   ├── app_ja.arb                         # Japanese translation strings
│   ├── app_zh.arb                         # Simplified Chinese translation strings
│   ├── app_localizations.dart             # Generated localization base class
│   ├── app_localizations_en.dart          # Generated English localizations
│   ├── app_localizations_ja.dart          # Generated Japanese localizations
│   └── app_localizations_zh.dart          # Generated Chinese localizations
└── features/
    ├── generation/                        # Main generation feature
    │   ├── models/
    │   │   ├── nai_character.dart          # NaiCharacter, NaiInteraction (multi-participant), NaiCoordinate models
    │   │   └── character_preset.dart       # CharacterPreset model for save/load character configurations
    │   ├── providers/
    │   │   └── generation_notifier.dart    # Central business logic (~1400 lines)
    │   ├── services/
    │   │   ├── session_snapshot_service.dart   # Generation session state snapshots
    │   │   ├── character_manager.dart         # Character lifecycle management
    │   │   ├── active_characters.dart         # Leaves out characters that are off and re-points interactions (index-based) before a request
    │   │   ├── preset_service.dart            # Preset apply/save logic extracted from notifier
    │   │   ├── metadata_import_service.dart   # PNG metadata import and field restoration
    │   │   ├── incoming_image_service.dart    # Reads dropped/pasted files: type by content, limits, thumbnail, metadata (Isolate)
    │   │   ├── image_clipboard.dart           # Files and pictures on the system clipboard, behind an interface
    │   │   └── model_settings_memory.dart     # RenderSettingsCoordinator: per-model steps/CFG memory + per-style override
    │   └── widgets/
    │       ├── effort_controls.dart           # V5 Full Effort selector, locked fields and "not sent" notes
    │       ├── settings_panel.dart         # Collapsible advanced settings panel with custom resolutions
    │       ├── image_viewer.dart           # Interactive image display with zoom
    │       ├── incoming_image_handler.dart # Drop target, and carrying out what was picked for a dropped/pasted image
    │       ├── incoming_image_menu.dart    # The "what do you want to do with this image?" menu
    │       ├── image_paste_region.dart     # Image paste (shortcut + right-click) for the prompt field
    │       ├── character_shelf.dart        # Horizontal character chip shelf (compact mode)
    │       ├── character_toggle.dart       # On/off eye button shared by cards, chips, editor sheet and preset editor
    │       ├── inline_character_editor.dart # Expanded inline character editor with presets, tag suggestions, position grid
    │       ├── character_editor_sheet.dart # Character editing bottom sheet
    │       ├── action_interaction_sheet.dart # Multi-participant interaction editor
    │       ├── sidebar_ref_vibe_rail.dart  # Compact director/vibe reference rail for sidebar layout
    │       └── vibe_transfer_shelf.dart    # Horizontal vibe transfer chip shelf
    ├── gallery/                           # Image vault / gallery
    │   ├── models/
    │   │   └── gallery_album.dart          # GalleryAlbum model (virtual folders in SharedPreferences)
    │   ├── providers/
    │   │   └── gallery_notifier.dart       # Gallery state, file management, sort modes
    │   ├── services/
    │   │   ├── album_service.dart          # Album CRUD operations
    │   │   ├── gallery_export_target.dart  # Save-subfolder pattern for gallery exports (viewer + bulk), plain or SAF; file keeps its name
    │   │   └── gallery_import_service.dart # File import with EXIF date preservation and OriginalDate chunk injection
    │   └── ui/
    │       ├── gallery_screen.dart         # Full gallery view with search
    │       ├── comparison_view.dart        # Side-by-side image comparison with synced zoom
    │       └── image_detail_view.dart      # Full-screen detail view with swipe, zoom, metadata, and action bar
    ├── director_ref/                      # Director Reference (Precise Reference)
    │   ├── models/
    │   │   └── director_reference.dart     # DirectorReference model, DirectorRefPayload DTO
    │   ├── providers/
    │   │   └── director_ref_notifier.dart  # Reference state, image processing, payload assembly
    │   ├── services/
    │   │   └── reference_image_processor.dart  # Resize/pad to target dimensions (Isolate)
    │   └── widgets/
    │       ├── director_ref_shelf.dart     # Main-screen horizontal reference shelf
    │       ├── director_ref_chip.dart      # Type-colored reference thumbnail chip
    │       ├── director_ref_editor_sheet.dart  # Modal editor (type, strength, fidelity)
    │       └── director_ref_manager.dart   # Tools Hub full management interface
    ├── vibe_transfer/                     # Vibe Transfer (Reference Image)
    │   ├── models/
    │   │   └── vibe_transfer.dart          # VibeTransfer model, VibeTransferPayload DTO
    │   ├── providers/
    │   │   └── vibe_transfer_notifier.dart # Vibe state, strength/info controls, payload assembly
    │   └── widgets/
    │       ├── vibe_transfer_chip.dart     # Green-accented vibe thumbnail chip
    │       ├── vibe_transfer_editor_sheet.dart  # Modal editor (strength, info extracted)
    │       └── vibe_transfer_manager.dart  # Tools Hub management interface
    ├── characters/                        # Saved-character library, AI generation, outfits, photoshoot
    │   ├── models/
    │   │   ├── saved_character.dart        # SavedCharacter: split appearance buckets, NSFW sub-buckets, negatives, artistTag
    │   │   └── closet_outfit.dart          # ClosetOutfit: outfit slots, per-slot dressing state, negatives
    │   ├── providers/
    │   │   └── character_library_notifier.dart # Library + closet state; negative-tag expansion for insertion
    │   ├── services/
    │   │   ├── character_library_service.dart  # One-JSON-file-per-character persistence
    │   │   ├── closet_service.dart             # Per-character closet persistence (separate from the character)
    │   │   └── wardrobe_generator_service.dart # AI outfit gen with gender/era-aware undergarment rules
    │   ├── outfit/
    │   │   ├── outfit_slots.dart           # Garment slot taxonomy
    │   │   ├── outfit_slots_data.dart      # Slot/layer concealment data
    │   │   ├── outfit_classifier.dart      # Classify free tags into garment slots
    │   │   ├── outfit_renderer.dart        # Render an outfit at its dressing state (concealment, nsfw)
    │   │   ├── outfit_delta.dart           # Diff working vs saved outfit state
    │   │   └── widgets/
    │   │       └── outfit_state_panel.dart # Mobile-first per-slot dressing-state editor
    │   ├── gen/
    │   │   ├── character_gen_data.dart     # Era presets, vibe data (free-text custom vibe), image styles
    │   │   ├── character_gen_prompts.dart  # Lean appearance-only prompt template
    │   │   ├── character_gen_service.dart  # Single bounded text-gen call → SavedCharacter + starter wardrobe
    │   │   ├── providers/
    │   │   │   └── character_gen_notifier.dart  # Generation orchestration (depends on library + text gen)
    │   │   └── widgets/
    │   │       ├── character_gen_dialog.dart        # Free-text vibe + era + artist-tag style form
    │   │       └── character_gen_progress_dialog.dart # Generation progress UI
    │   ├── photoshoot/
    │   │   └── photoshoot_screen.dart      # Pull-up Dress/Scene/Prompt drawer, in-place dressing, preview + generate
    │   └── widgets/
    │       ├── characters_page.dart        # Library browser + per-character wardrobe section
    │       ├── outfit_editor_sheet.dart    # Outfit create/edit sheet
    │       ├── tag_text_field.dart         # Danbooru-tag autosuggest text field (reused by the gen dialog)
    │       └── wardrobe_generate_dialog.dart # Per-character outfit-count/era/vibe gen dialog
    ├── text_gen/                          # NovelAI text-model generation (Tools Hub: Text Gen)
    │   ├── providers/
    │   │   └── text_gen_notifier.dart      # Model/params/streaming state, history, reasoning capture
    │   └── widgets/
    │       └── text_gen_panel.dart         # Continue-style input, model picker, params, streaming output
    └── tools/                             # Tools Hub
        ├── tools_hub_screen.dart           # Sidebar navigation + content routing (16 tools; Characters & Text Gen route to features/characters, features/text_gen)
        ├── providers/
        │   ├── preset_notifier.dart        # Preset editing state
        │   ├── style_notifier.dart         # Style editing state
        │   ├── wildcard_notifier.dart      # Wildcard file management state
        │   └── tag_library_notifier.dart   # Tag library browsing state
        ├── widgets/
        │   ├── preset_manager.dart         # Full preset editor with all sections
        │   ├── style_editor.dart           # Prompt style creation/editing
        │   ├── wildcard_manager.dart       # Wildcard file browser/editor
        │   ├── tag_library_manager.dart    # Tag browser with preview generation
        │   ├── tag_sources_sheet.dart      # Imported tag lists: enable / reorder / rename / update / export / delete
        │   ├── tag_import_wizard.dart      # Tag-list import: shape sniff, column mapping, category-numbering profile, filters
        │   ├── tag_detail_sheet.dart       # Per-tag detail (source badge, favourites, examples)
        │   ├── theme_builder.dart          # Theme customization UI (colors, font, scale, preview)
        │   ├── pack_manager.dart           # Pack export/import management UI
        │   └── app_settings.dart           # API key, auto-save, shelf visibility, quick actions, upscale backend, tooltips, locale
        ├── cascade/                       # Cascade sequential generation
        │   ├── models/
        │   │   ├── prompt_cascade.dart     # PromptCascade, CascadeBeat models
        │   │   └── cascade_character.dart  # Character slot definitions
        │   ├── providers/
        │   │   └── cascade_notifier.dart   # Cascade state machine with unsaved-changes detection and optional beat-preview persistence
        │   ├── services/
        │   │   ├── cascade_stitching_service.dart  # Beat prompt assembly
        │   │   ├── cascade_preview_store.dart      # Beat-preview persistence interface
        │   │   └── file_cascade_preview_store.dart # Atomic image + metadata records under cascade_previews/.v2/<hashed name>/
        │   └── widgets/
        │       ├── cascade_editor.dart     # Timeline editor UI with unsaved-changes guard and Cast button
        │       ├── cascade_playback_view.dart  # Main-screen playback overlay with responsive controls
        │       └── ...                     # Director (custom resolutions), beat editor, library, etc.
        ├── canvas/                        # Multi-layer canvas editor
        │   ├── models/
        │   │   ├── canvas_action.dart      # Undo/redo action models
        │   │   ├── canvas_layer.dart       # Layer model (visibility, opacity)
        │   │   ├── canvas_selection.dart    # Selection model for rectangular and lasso selections
        │   │   ├── canvas_session.dart     # Canvas session state
        │   │   └── paint_stroke.dart       # Paint stroke data model (fontFamily, letterSpacing)
        │   ├── providers/
        │   │   └── canvas_notifier.dart    # Canvas state management (layers, tools, colors, pending text state)
        │   ├── services/
        │   │   ├── canvas_flatten_service.dart      # Flatten visible layers to PNG
        │   │   ├── canvas_gallery_service.dart      # Canvas-gallery integration
        │   │   └── canvas_persistence_service.dart  # Canvas session persistence
        │   └── widgets/
        │       ├── canvas_color_picker.dart  # Canvas-specific color picker
        │       ├── canvas_editor.dart       # Main canvas editor UI (resizeToAvoidBottomInset: false)
        │       ├── canvas_paint_surface.dart # Drawing surface with gesture handling, inline text editor, tap support
        │       ├── canvas_toolbar.dart      # Tool selection toolbar
        │       └── layer_panel.dart         # Layer management panel
        ├── director_tools/                # Director Tools (server-side augmentation)
        │   ├── models/                    # Director tool types and request models
        │   ├── providers/                 # DirectorToolsNotifier state management
        │   └── widgets/                   # Tool picker, emotion selector, colorize controls
        ├── enhance/                       # Enhance (quick img2img refinement)
        │   ├── models/                    # Enhance config model
        │   ├── providers/                 # EnhanceNotifier state management
        │   └── widgets/                   # Enhance controls UI
        ├── jukebox/                       # Easter egg: media player UI
        │   └── widgets/
        │       ├── jukebox_panel.dart      # Main jukebox panel
        │       ├── jukebox_now_playing.dart # Now-playing display
        │       ├── jukebox_song_list.dart   # Song browser list
        │       ├── jukebox_soundfont_picker.dart # Soundfont selection
        │       └── jukebox_style_section.dart   # Karaoke style settings
        ├── img2img/                       # Img2Img editor
        │   ├── providers/
        │   │   └── img2img_notifier.dart   # Source/mask state management
        │   ├── services/
        │   │   └── img2img_request_builder.dart  # Request payload construction
        │   └── widgets/
        │       └── img2img_editor.dart     # Canvas with brush painting
        ├── ml/                            # ML model manager UI
        │   └── widgets/
        │       ├── ml_models_manager.dart  # Model download/management interface
        │       ├── ml_model_picker.dart    # Model selection picker
        │       └── segmentation_overlay.dart # SAM point-based segmentation UI
        └── slideshow/                     # Slideshow player
            ├── models/
            │   └── slideshow_config.dart   # SlideshowConfig model (timing, Ken Burns, source)
            ├── providers/
            │   └── slideshow_notifier.dart # Slideshow config state management
            ├── services/
            │   └── slideshow_animation_service.dart  # Transition and Ken Burns animation
            └── widgets/
                ├── slideshow_launcher.dart # Slideshow configuration and launch UI
                └── slideshow_player.dart   # Full-screen slideshow playback
```

## Provider Dependency Tree

All state flows through `ChangeNotifier` subclasses provided via `MultiProvider` in `main.dart`:

```text
ThemeNotifier                (standalone — provides VisionTokens, ThemeData)
LocaleNotifier               (standalone — provides Locale, persists to SharedPreferences)
GalleryNotifier              (standalone)
DirectorRefNotifier          (standalone)
VibeTransferNotifier         (standalone)
DirectorToolsNotifier        (standalone)
EnhanceNotifier              (standalone)
MLNotifier                   (standalone)
JukeboxNotifier              (standalone — easter egg media player)
SlideshowNotifier            (standalone — manages slideshow configs)
CascadeNotifier              (standalone)
CanvasNotifier               (standalone — manages canvas layers, tools, drawing state)
Img2ImgNotifier              (standalone)
TextGenNotifier              (standalone — NovelAI text-model state, streaming, history)
CharacterLibraryNotifier     (standalone — saved characters + closets)
CharacterGenNotifier         (depends on: CharacterLibraryNotifier, TextGenNotifier)
  └── via ChangeNotifierProxyProvider2
GenerationNotifier           (depends on: GalleryNotifier, DirectorRefNotifier, VibeTransferNotifier, DirectorToolsNotifier, EnhanceNotifier, TextGenNotifier; also reads CharacterLibraryNotifier)
  └── via ChangeNotifierProxyProvider6
WildcardNotifier             (depends on: GenerationNotifier — for tagService, wildcardService)
TagLibraryNotifier           (depends on: GenerationNotifier — for tagService)
```

`GuestWorkspaceHost` (`core/guest/guest_workspace.dart`) sits below these providers and above `MaterialApp`. It provides the workspace notifiers again: the same instances normally, blank ones while Guest Mode is on (see **Guest Mode**).

**Standalone notifiers** use `ChangeNotifierProvider(create: ...)`.
**Dependent notifiers** use `ChangeNotifierProxyProvider` variants (e.g. `ChangeNotifierProxyProvider2`, `ChangeNotifierProxyProvider6`) to inject dependencies.

## Key Design Patterns

### Feature Architecture
Each feature follows the pattern: `features/{name}/models/`, `providers/`, `services/`, `widgets/`. Models are pure data classes with `copyWith()` and JSON serialization. Providers are `ChangeNotifier` subclasses that own the mutable state. Widgets consume state via `context.watch<T>()` / `context.read<T>()`.

### Immutable State Updates
All notifiers create new list/object instances on mutation (never mutate in place), then call `notifyListeners()`.

### Cascade Preview Persistence
Beats carry stable IDs through JSON and `copyWith`; clones get fresh IDs. Old cascades receive deterministic `legacy_N` IDs so their indexed preview files can migrate. The notifier captures cascade/beat ownership before queuing writes and uses session tokens to reject stale loads. Preview pruning happens only after the edited cascade is saved successfully, preserving the original images when edits are discarded. Enabling persistence merges existing records with current images and explicit clears.

The file store hashes cascade names and beat IDs, writes image bytes and generation metadata together in checksummed JSON records, and publishes replacements with a same-directory rename. It rejects linked storage directories, skips unreadable records individually, and deletes only recognized preview files without recursive directory deletion. Legacy migration reads only exact-name child directories and removes an old file only after its new record is written. Desktop shutdown briefly drains the notifier's accepted preview writes before closing.

Before awaiting a render, playback captures a `CascadeGenerationTarget` containing the notifier owner, session token, and stable beat ID. Completion rejects old sessions and removed beats, resolves reordered beats by ID, and advances only if the rendered beat is still selected. `GenerationNotifier.generateCascadeBeat` returns a `CascadeGenerationResult` containing that call's bytes, metadata, and saved basename. Auto-export uses the same generation record; a late save updates viewer bookkeeping only if that image is still displayed. Playback never reconstructs a completed render from the viewer's mutable metadata getters.

The persistence setting is available only on native platforms. Web supplies no preview store and hides the setting; it does not promise restoration across browser sessions.

### Canvas and Mask Pointer Lifecycles
CanvasPaintSurface and MaskCanvas observe raw pointer arrival and cancellation before InteractiveViewer's scale callbacks can commit a one-finger stroke. A second pointer cancels the active gesture and latches multi-pointer suppression until all contacts end. A remaining pinch finger cannot begin painting; a fresh contact can. This keeps pinch zoom and mouse painting on the same interaction path without leaving partial strokes.

### PNG Metadata Round-Trip
Generation settings are embedded in PNG text chunks as JSON. Importing reads these chunks to reconstruct settings, enabling generate-save-reimport workflows.

On desktop, a dropped file (`IncomingImageDropTarget`) and an image pasted into the prompt (`ImagePasteRegion`) both go through `IncomingImageHandler.open`: `IncomingImageService` reads and checks the files in an isolate (by content, with size limits), the menu returns a choice, and only then does a notifier change. The handler ignores calls while its screen is covered or a menu is already open, because `desktop_drop` also reports drops to covered screens.

### Reference Image Processing
Both Director Reference and Vibe Transfer share `ReferenceImageProcessor` which resizes/pads images to NAI-compatible target dimensions (1024x1536, 1536x1024, or 1472x1472) via `compute()` isolate.

### Theme System
All UI styling flows through `VisionTokens`, a semantic token layer derived from `AppThemeConfig`. Widgets access tokens via `context.t` (a `BuildContext` extension). `ThemeNotifier` manages theme state with persistence to SharedPreferences, supports 8 built-in themes and unlimited user-created themes, and provides live preview during editing. The `ThemeBuilder` widget in Tools Hub exposes all theme properties (17 colors including `bgRemoval` and `upscale`, font family, font scale, bright mode) with a color picker dialog and real-time preview card. Widescreen sidebar layout is available with three modes (auto/always/never), configurable width, and configurable prompt position.

### Localization System
All UI strings flow through Flutter's `AppLocalizations` generated from `.arb` files. Widgets access strings via `context.l` (a `BuildContext` extension). `LocaleNotifier` manages the active locale and persists the selection to SharedPreferences. New languages are added by creating an `.arb` file and regenerating.

### Tools Hub Pattern
The Tools Hub sidebar defines tool items in a `_getTools()` method returning a list of `ToolItem` objects. The `_buildToolContent()` method uses a switch statement to route to the appropriate widget. New tools are added by inserting a `ToolItem` and a corresponding case. Currently 16 tools (Characters and Text Gen route to the standalone `features/characters` and `features/text_gen` subsystems).

### Characters & Outfits
A `SavedCharacter` is stored as one JSON file (`CharacterLibraryService`), with its closet of `ClosetOutfit`s persisted separately (`ClosetService`) so wardrobes stay portable — clothing never lives on the character. Appearance is split into buckets (base / face / hair / body, plus NSFW sub-buckets). Each outfit tracks per-slot dressing state; `outfit_classifier`/`outfit_slots_data` define the garment taxonomy and concealment rules, and `OutfitRenderer` renders an outfit at its current state (hiding concealed layers, adding `nsfw` when dishevelled). Saved characters surface in the tag autocomplete as `[Name]`/`[Name (Outfit)]`; on insertion, `CharacterLibraryNotifier` expands them into the full tag block and routes the character's + outfit's de-duplicated negative tags to the correct negative field. AI character/wardrobe generation (`CharacterGenService`, `WardrobeGeneratorService`) issues a single bounded text-gen call (`<<END>>` stop string) through `TextGenNotifier`, with gender- and era-aware undergarment rules. Photoshoot mode works on an ephemeral copy of the outfit and only writes back on an explicit "save state to outfit".

### Guest Mode
- **Two workspaces, not a cleared one.** `GuestWorkspaceHost` swaps which instances of the workspace notifiers (Generation, DirectorRef, VibeTransfer, ReferenceLibrary, DirectorTools, Enhance, TextGen, Cascade, Img2Img, Canvas) the screens find. The user's are never touched, so a running job finishes where it started, and only the user's `GenerationNotifier` reads or writes the session snapshot. Guest instances live in memory and write no presets, cascades, references or model settings. A new notifier that holds private work belongs in `Workspace`.
- **Look up notifiers after an `await` with care**: the tree may have switched. Hold the instance from before. `GalleryNotifier.guestSwitches` tells whether that happened. Pages below the current one are closed on a switch (`GuestRouteObserver`), and the main screen is rebuilt (`PerWorkspace`).
- **Anything that lists, counts or exports images uses `GalleryNotifier.visibleItems` / `visibleAlbums`** (or `activeItems`). `items`, `allItems` and `albums` ignore Guest Mode.
- **Prompt tags** go through `GuestPromptTags` (`core/guest/guest_prompt_tags.dart`) on the text being sent, never on stored text. `guest_prompt_tags` in the metadata marks such an image, with the user's text in `original_prompt` and `original_negative_prompt`. `guest_tagged_prompt` and `guest_tagged_negative` hold that text with the tags, so an import that keeps a style's text can take just the tags out.
- **Tool settings in preferences** (custom sizes, Focused Inpaint) are kept in memory by `PreferencesService` while Guest Mode is on. A new setting that a tool saves needs the same (`_guestValue` / `_keepForGuest`); what is on the Settings page is app-wide and saved.
- **PIN**: `core/guest/guest_gate.dart` (`confirmOwner`) reuses `PinEntryScreen`, with one attempt counter for all of its uses. Tag suggestions are stopped in `TagSuggestionHelper` and `TagSuggestionOverlay`.

### Tag Autocomplete & Imported Tag Sources
`TagService` merges the bundled Danbooru list with every enabled imported source into one lookup. The bundled record always wins a name collision and only absorbs extra aliases / a higher count; among imported lists the manifest order is the priority. `TagSourceService` persists `Tags/sources/tag_sources.json` (ordered manifest), one `<id>.json` per source and a `user_tag_state.json` sidecar for favourites / example images, all through `KvStore` so it works on web too. `TagListParser` sniffs the file shape (a1111 CSV, header CSV in any column order, e621 `db_export`, JSON array/map, plain text, optionally gzipped) and `TagSiteProfile` maps the site-specific category digits (the same digit means *meta* on Danbooru and *species* on e621). Prefix suggestions come from a sorted-name index searched by binary search; the substring and alias passes only run when the prefix pass under-fills the result list.

### Prompt Styles & Model Targeting
A `PromptStyle` carries a `models` set (`NaiModelFamily.v45` / `.v5`, both by default; legacy files, packs and imports load as both) and an optional steps/CFG override. The STYLES panel, cascade beats and Alt+Left/Right cycling only list styles whose set contains the active model's family; `reconcileActiveStylesForModel` (in `styles.dart`) drops an active style made only for the other family on a model switch, swapping in that family's style marked default when one exists. `RenderSettingsCoordinator` (`lib/features/generation/services/model_settings_memory.dart`) remembers steps / guidance per family (pref `model_render_settings`, also in the session snapshot and backups) and pushes a selected style's override while it is active, restoring the per-model values when it is deselected.

### Text Generation
`TextGenService` (core) is a model-aware client: GLM/Xialong models route through the OpenAI-style `/oa/v1/completions` (GLM-4.6 through `/oa/v1/chat/completions`), legacy Kayra/Clio/Erato through `/ai/generate`, all on the same `pst-` token as image generation. `TextGenNotifier` owns model/parameter state, SSE streaming, client-side stop strings, reasoning capture (GLM "enable thinking"), and local history. It is also the engine behind the Characters and Wardrobe AI generators.

### ML Inference Pipeline
Model registry defines available models → download manager fetches with SHA-256 verification → device capability detection selects optimal execution provider (DirectML, CUDA, TensorRT, CoreML, NNAPI, or CPU) → ONNX Runtime loads model → tiled processing for large images → result saved to gallery. The pipeline supports background removal (binary mask + alpha matte), upscaling (2x with tile overlap), and interactive segmentation (SAM encoder + decoder).

### Quick Action Overlay
Context-aware floating action buttons rendered on the image viewer. Each button checks preconditions (e.g., BG Removal only appears when a model is downloaded) and is individually toggleable via Settings. Actions dispatch to the appropriate notifier (ML, Director Tools, Enhance, etc.).

## Data Lifecycle

### Text-to-Image Generation
1. User enters prompt, adjusts settings in UI widgets
2. `GenerationNotifier` updates `GenerationState`
3. On generate: prompt → `WildcardProcessor` for `__pattern__` expansion
4. Active styles inject prefix/suffix/negative content
5. `DirectorRefNotifier.buildPayload()` assembles 5 parallel arrays
6. `VibeTransferNotifier.buildPayload()` assembles 3 parallel arrays
7. `NovelAIService` asks `buildNaiGenerateBody` for the per-model JSON payload (V4.5/V5 sanitiser), sends via Dio, decompresses ZIP response
8. `ImageUtils.injectMetadata()` writes the app's settings record into the PNG (in Isolate) — into its own `NAIWeaver` chunk when NovelAI's canonical `Comment` chunk is present (which is kept verbatim), else into `Comment`; `extractMetadata()` hands readers one merged view
9. Image saved to `output/` folder, `GalleryNotifier` picks it up

### Img2Img / Inpainting
1. Source image loaded into `Img2ImgNotifier` (from file, last generation, or canvas editor)
2. If using canvas: `CanvasNotifier` manages multi-layer drawing state; `CanvasFlattenService` merges visible layers to PNG
3. PNG metadata auto-imported to populate prompt fields (tEXt + iTXt chunk extraction)
4. User paints mask on canvas with brush tools
5. `Img2ImgRequestBuilder` constructs request with base64 source, mask, strength, noise
6. `GenerationNotifier.generateImg2Img()` sends with `action: 'img2img'`
7. Client-side mask compositing blends original and generated images per-pixel
8. Original source image saved as `Src_*.png` alongside generated `Gen_*.png` with matching timestamps

### ML Processing
1. User selects a model from the ML Models manager or triggers processing from quick actions / gallery detail view
2. `MLNotifier` checks device capabilities (GPU, RAM) and selects optimal execution provider
3. Model downloaded via `MLDownloadManager` with SHA-256 integrity verification (if not already cached)
4. `MLInferenceService` loads ONNX model and runs inference (tiled for upscaling, encoder+decoder for segmentation)
5. Result saved to gallery with appropriate filename prefix (e.g., `BG_`, `Up_`)

### Director Tools
1. Source image selected from image viewer, quick action overlay, or gallery detail view
2. `DirectorToolsNotifier` sends base64 image + tool type to NovelAI `augment-image` API
3. For Colorize: includes `defry` and optional `prompt` parameters; for Emotion: includes selected mood
4. API returns processed image; result saved to gallery

### Enhance
1. Source image selected from image viewer, quick action overlay, or gallery detail view
2. `EnhanceNotifier` sends the image via the `img2img` API with enhance-specific strength, noise and scale; the numeric scale chips derive from NovelAI's `[2, 1.5, 1]` rule filtered by the 3,145,728 px cap, and on V5 the MAX option sends the source at its own dimensions with `upscaled_enhance: true` (result ≈ 3.1 MP)
3. Result saved to gallery

### Gallery Import
1. User picks files via file picker or imports from external source
2. `GalleryImportService` extracts EXIF creation date from image metadata
3. Image converted to PNG if needed
4. `OriginalDate` PNG text chunk injected for refresh-resilient date recovery
5. File saved to output directory; `GalleryNotifier` picks it up with correct sort ordering

### Cascade Generation
1. User defines beats in Cascade Editor with characters, environment tags, styles
2. `CascadeStitchingService` assembles per-beat prompts from character appearances + environment
3. `GenerationNotifier.generateCascadeBeat()` generates each beat sequentially
4. Results displayed in `CascadePlaybackView` overlay

### Preset Save/Load
1. `savePreset()` captures: prompt, negative, settings, characters, interactions, director references, vibe transfers
2. Serialized to `presets.json` via `PresetStorage`
3. `applyPreset()` restores all fields including reference notifier state

### Character Generation
1. The generate dialog collects a free-text vibe (blank → model picks), era preset, location, optional artist-tag style, NSFW flag, and starter-wardrobe count (0–3)
2. `CharacterGenService` issues a single bounded `TextGenNotifier` call with a lean appearance-only prompt and a `<<END>>` stop string
3. The response is parsed into a `SavedCharacter` (split appearance buckets + `artistTag`) plus a starter closet of `ClosetOutfit`s, with gender/era-aware undergarment rules
4. `CharacterLibraryService` writes the character JSON; `ClosetService` persists the closet separately
5. The character is immediately insertable in any prompt field via the tag autocomplete

### Photoshoot
1. User opens Photoshoot for a character + outfit; the outfit is copied into ephemeral working state
2. Dress/Scene/Prompt drawer assembles a prompt from the rendered outfit + style + pose/environment presets
3. GENERATE snapshots the main editor's prompt + negative, writes the assembled prompt (and character/outfit negatives) into the shared controllers, runs `GenerationNotifier.generate()`, then restores the snapshot; SEND instead pops back and appends to the main prompt
4. Saved closet is untouched unless the user taps "save state to outfit"

### Pack Export/Import
1. `PackService.exportPack()` bundles selected presets, styles, wildcards, director ref images, saved refs/vibes, character presets, custom themes, gallery albums, imported tag lists (manifest + per-source JSON), and an allowlisted app/jukebox settings blob (including `model_render_settings` and `gallery_viewer_controls_pinned`) into a ZIP archive (`.vpack`)
2. Director reference images extracted to `references/` directory in the ZIP, referenced via `@ref:filename` pointers in preset JSON
3. Saved director references and vibe transfers are included in packs via `saved_refs/` and `saved_vibes/` directories
4. The settings blob is allowlisted on both export and import — API key, PIN hash, and folder paths are intentionally excluded so a pack can't inject those
5. `PackService.importPackFile()` (native: from the path, in an isolate, with progress) or `importPack()` (web: from bytes) opens a `.vpack`, extracts contents, and restores items with reference image re-embedding (a restart fully applies imported settings/themes)
6. `GenerationNotifier.reloadPresetsAndStyles()` refreshes state after import

## Data Files

| File/Directory | Purpose |
|---|---|
| `Tags/high-frequency-tags-list.json` | Danbooru tag library for auto-complete (never modified by imports) |
| `Tags/sources/tag_sources.json` | Ordered manifest of imported tag lists (order = priority on name collisions) |
| `Tags/sources/<id>.json` | One imported tag list |
| `Tags/sources/user_tag_state.json` | Favourites / example images set on imported tags (survives re-import) |
| `wildcards/*.txt` | User-defined wildcard substitution files |
| `presets.json` | Saved generation presets |
| `prompt_styles.json` | Saved prompt style templates |
| `output/` | Generated image output directory |
| `ml_models/` | Downloaded ML model files (ONNX) |
| `lib/l10n/app_*.arb` | Localization string files (en, ja, zh) |
