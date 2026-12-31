# NAIWeaver Feature Catalog

## Core Generation
- **Text-to-Image**: Full NovelAI Diffusion V5 / V4.5 generation with prompt/negative prompt, configurable dimensions, steps, scale, sampler selection
- **Model Picker + Capability Layer**: V5 Full · V5 Curated · V4.5 Full · V4.5 Curated. Per-model capabilities (`NaiModel`/`NaiCaps`) gate the UI (Vibe Transfer greyed on V5 with a tooltip) and sanitise the request (V5: karras forced, no SMEA, raw coordinates, `params_version` 4; V4.5 unchanged). "DEFAULTS" resets steps/scale/sampler to NovelAI's per-model defaults
- **V5 Full Effort (Medium / High)**: Medium is its own model id (`v5FullMedium`) shown as V5 Full plus an Effort control. `NaiCaps.fixedSettings` makes the request builder send 14 steps, Euler Ancestral and the Heavy negative; the UI locks those controls and keeps the user's values for High. Unsent negatives are recorded in the image metadata so an import restores them. Precise Reference on Medium is off behind one flag, `NaiCaps.mediumPreciseReference`
- **V5 Extras**: free-drag character positioning (32 characters), TRANSPARENT BG toggle (RGBA output over a checkerboard), auto-`teXt:` from quoted strings (base + character prompts, blank-line separated, last in the base caption), V5 tags in autocomplete, V5 quality/UC style presets
- **Opus V5 Usage Battery**: Anlas chip shows the V5 allowance (% / ~images left, warning colour when low) plus any purchased extra usage (`0% +50%`) and the MODEL section shows a pre-flight FREE / V5 ALLOWANCE / COSTS ANLAS label
- **Per-Model Steps and CFG Memory**: Switching between V4.5 and V5 restores the steps / guidance last used on each family (kept in the session snapshot and in backups as `model_render_settings`, so it survives with *Remember session* off). A style can carry its own steps/CFG override that applies while it is selected and hands back the per-model values when it is deselected
- **Img2Img / Inpainting**: Source image transformation with strength/noise controls, client-side mask compositing for selective inpainting, canvas editor integration, mask save/load (export to PNG, load pre-painted masks), img2img presets (save/load/delete named settings), and mask customization (adjustable mask color, opacity, and overlay patterns with zoom/pan support)
- **Img2Img Iterative Workflow**: "Use Result as Source" button to feed the current generation back as the img2img source for iterative refinement
- **Img2Img Prompt Auto-Import**: Automatically extract and apply prompt from PNG metadata (tEXt + iTXt chunks) when loading a source image
- **Custom Output Folder**: Configurable output directory for desktop platforms (Windows, Linux)
- **Custom Filename & Save-Subfolder Patterns**: `<prompt>`, `<seed>`, `<album:fallback>`, zero-padded date/time tokens and `<digits:0000>` per-folder counters with a live preview. Subfolders are auto-created under the output folder, under a custom export folder, and (Android) under a Storage Access Framework picked folder / SD card, where `<digits>` counts per subfolder too. The device-gallery album export is flat by design
- **Multi-Character Generation**: Up to 6 characters (V4.5) / 32 (V5) with independent prompts, negative prompts, and pixel-coordinate positioning via `char_captions` and `use_coords`
- **Character Interactions**: Typed interaction tags (`source#action`, `target#action`, `mutual#action`) automatically injected into character captions, with multi-participant support (multiple source/target characters per interaction)
- **Character On/Off**: Leave a character out of a render without deleting it, from its card, compact chip or editor. Its interactions pause and come back with it; presets and sessions remember the switch
- **Expanded Character Editor**: Inline character editor in the settings panel with per-character tag suggestions, UC editing, position grid, and character presets — alternative to the compact shelf
- **Character Presets**: Save and load reusable character configurations (name, prompt, UC) for quick character switching
- **Character Editor Mode**: Toggle between expanded (settings panel) and compact (shelf below prompt) modes via Settings
- **Custom Resolution Dialog**: Enter arbitrary resolutions with automatic 64-snap validation; optionally save custom resolutions for reuse across sessions
- **Seed Control**: Manual seed input with randomization toggle for reproducible or varied generations
- **Widescreen Sidebar Layout**: Alternative layout mode that places the settings panel in a persistent sidebar you can drag to any width, optimized for ultrawide and multi-monitor displays

## Reference Systems
- **Director Reference (Precise Reference)**: Upload reference images to guide character appearance or artistic style. Supports 3 reference types (Character, Style, Character & Style) with per-reference strength and fidelity sliders. 5 parallel API arrays. Shelf visibility toggleable via Settings. REF button provides quick-load popup for saved references.
- **Saved Reference Quick-Load**: Saved director references accessible directly from the REF button via a popup menu for instant loading without navigating to the Reference Manager
- **Vibe Transfer (Reference Image)**: Apply the aesthetic "vibe" of reference images to influence generation style. Each vibe has independent strength (0.0–1.0) and information extraction (0.0–1.0) controls. 3 parallel API arrays. Multiple vibes can be active simultaneously, allowing layered style influence without precise character matching.

## Prompt Engineering
- **Syntax Highlighting**: NAI prompt syntax highlighting for `{emphasis}`, `[de-emphasis]`, and `N::strength` patterns
- **Keyboard Tag Navigation**: Tab/Shift+Tab to cycle through tag suggestions, Enter to accept — the cascade director uses the same bindings
- **Strength Prefix Suggestions**: Tag suggestions work inside strength prefixes (e.g. `2::1gi`)
- **Danbooru Tag Library**: Bundled high-frequency Danbooru tag database with intelligent auto-suggest and auto-completion as you type, backed by a sorted-name prefix index (binary search) so even a large imported list stays responsive; substring and alias passes only run when the prefix pass hasn't filled the list
- **Imported Tag Lists (Tag Sources)**: Tag Library → *Tag lists* imports a1111-tagcomplete style CSV, header CSV in any column order (including e621's `db_export` dump, gzipped or not), a JSON array/map, or one-tag-per-line text. The importer sniffs the shape, lets you fix the column mapping, and asks which **category numbering** the file uses (Danbooru / e621 / merged / custom, with an auto-guess). Pick a minimum post count, which categories to keep, and whether underscores become spaces. Each list is stored separately from the bundled data and can be toggled, reordered (priority on name collisions; the bundled list always wins and absorbs extra aliases), renamed, updated from a newer file, exported or deleted. Suggestions from an imported list carry a source badge; favourites and example images set on imported tags live in a sidecar that survives re-import; imported lists ride along in `.vpack` backups
- **Species / Lore / Contributor Categories**: New tag categories with their own colours, plus `/fs` and `/fl` favourites shortcuts
- **Tag Library Visual Examples**: Generate and save example images per tag with thumbnail previews for quick visual reference
- **Tag Library Preview Settings**: Customizable generation parameters for tag test generations
- **Wildcard System**: `__pattern__` syntax replaced with random lines from corresponding wildcard files, supports recursive expansion up to 5 levels and dot syntax in filenames
- **Wildcard Favorites**: Star system for marking frequently-used wildcards for quick access
- **Wildcard Randomization Modes**: Per-file randomization modes — random, sequential, shuffle, and weighted — for fine-grained control over wildcard expansion
- **Wildcard Drag-to-Reorder**: Persistent custom ordering for the wildcard file list via drag-to-reorder
- **Prompt Styles**: Reusable prefix/suffix/negative templates that wrap around your prompt. Multiple styles can be active simultaneously.
- **Style Defaults**: Mark styles as auto-selected on application launch
- **Style Model Targeting**: Each style declares *Works with* V4.5 and/or V5 (both by default; list rows show a badge). The STYLES panel, cascade beats and Alt+Left/Right cycling only offer styles made for the active model, with an "N styles hidden" hint; switching models swaps an active style made only for the other family for that family's default. Older style files, packs and imports load as "both"
- **Style Save / Save As New**: The Style Editor overwrites a renamed style in place (*Save changes*) or makes a copy (*Save as new*, auto-suffixed " (Copy)" when the name is taken)
- **Style Reordering**: Drag-to-reorder active styles with expandable style chips layout
- **Artist Tag Category**: `artist:` prefix filtering in tag autocomplete for targeted artist searches
- **Tag Alias System**: Type in Japanese, Korean, Chinese, or other languages and see alias-matched tag suggestions displayed as `alias → english_tag`, with automatic resolution to English Danbooru tags at generation time
- **CJK-Aware Search**: Minimum query length of 1 character for CJK scripts across all tag suggestion fields
- **Weight Syntax Preservation**: Aliased tags preserve weight syntax (e.g. `{女の子}` → `{1girl}`)

## Tools Hub (16 Tools)
- **Wildcard Manager**: Browse, create, edit, and delete wildcard files with live preview, favorites, per-file randomization modes, and drag-to-reorder
- **Tag Library Manager**: Search, browse, favorite, and preview tags with inline image generation and visual examples, plus a *Tag lists* button for importing and managing your own tag sources
- **Preset Manager**: Full preset editor with inline sliders, character/interaction editing, and reference management
- **Style Editor**: Create and edit prompt style templates with prefix, suffix, and negative content, *Works with* model targeting, and an optional per-style steps/CFG override
- **Reference Manager**: Add, configure, and manage Director Reference images with type/strength/fidelity controls
- **Cascade Editor**: Multi-beat sequential scene generation with per-beat character slots (add / remove / reorder), environment tags, prompt stitching, custom resolutions, per-beat MANUAL / AI placement, and Cast button for quick save-and-return
- **Img2Img Editor**: Source image loading, multi-layer canvas editor integration, blank canvas option with custom resolutions, brush-based mask painting, strength/noise controls, client-side inpainting
- **Director Tools**: 6 server-side image augmentation tools (Remove BG, Line Art, Sketch, Colorize, Emotion, Declutter) via NovelAI's augment-image API
- **Enhance**: Quick img2img refinement with strength, noise, and scale controls (plus MAX ✨ on V5) — accessible from Tools Hub, image viewer, and gallery detail view
- **ML Models**: Download and manage on-device ML models for background removal, upscaling, and segmentation with device capability detection
- **Slideshow**: Configurable image slideshow player with transition timing, Ken Burns (pan/zoom) effect, and source selection from gallery or specific albums
- **Packs**: Export and import NAIWeaver Packs (`.vpack` files) containing presets, styles, wildcards, director reference images, characters, themes, albums, imported tag lists and settings as portable ZIP archives
- **Theme Builder**: Full theme customization with 8 built-in themes, custom user themes, color picker, font selector, text scale slider, bright mode toggle, and live preview
- **Settings**: API key management, auto-save toggle, shelf visibility, quick action button toggles, upscale backend (ML Local vs NovelAI API), tooltip visibility, character editor mode, custom output folder (desktop), locale selection, layout mode (widescreen sidebar), device export options, and sidebar configuration

## Cascade System
- **Multi-Beat Scenes**: Define sequential beats with character slots, environment tags, per-beat prompts, and custom resolutions per beat
- **Per-Beat Roster**: Add, remove, or drag-reorder character slots on a single beat (up to the active model's character limit: 6 on V4.5, 32 on V5); slots are bound to cast members so identity survives removal and reorder, and the cast sheet only shows the characters on the selected beat
- **Per-Beat Placement**: MANUAL / AI toggle per beat; the position grid matches the beat's aspect ratio
- **Action Interactions**: Pick any other character as the partner; cycle forward / mutual / reverse from a single direction button
- **Prompt Stitching Service**: Assembles final prompts from character appearances + environment + global styles
- **Character Appearance Casting**: Define a character's look once and reuse across multiple beats
- **Cascade Library**: Save and load cascade configurations via SharedPreferences
- **Cascade Playback View**: Inline beat-by-beat playback overlay for cascade mode; the ALBUM quick action adds the currently viewed beat and checks albums that image already belongs to
- **Optional Beat Image Persistence**: Off-by-default setting to save each beat's last generated image to disk and restore it when the cascade is reopened
- **Unsaved Changes Guard**: Save/discard confirmation dialog when leaving the cascade editor with unsaved modifications
- **Cast Button**: Save the active cascade to library and return to the main screen in one action
- **Responsive Navigation**: Labeled "Back to Library" and "Exit Cascade" buttons with mobile/desktop sizing

## Canvas Editor
- **Multi-Layer Canvas**: Full canvas editor with layer management — add, delete, reorder layers, per-layer visibility toggle and opacity control
- **Drawing Tools**: Paint brush, eraser, shapes (rectangle, circle, line), fill bucket, and text tool
- **Inline Text Editor**: Text tool opens an inline editor with live canvas preview and blinking cursor (replaces modal dialog)
- **Google Fonts for Text**: Choose any Google Fonts family for the text tool via a searchable font picker
- **Letter Spacing Control**: Adjustable letter spacing for canvas text strokes
- **Persistent Text Settings**: Font size, font family, and letter spacing persist across text strokes within a session
- **Eyedropper**: Pick colors from the canvas for precise color matching
- **Android Touch Support**: Tap-based tools (text, fill, eyedropper) work correctly on touch devices via `onTapUp` gesture handling
- **Keyboard-Safe Canvas**: Canvas does not resize when the soft keyboard opens for text editing
- **Flatten-to-PNG**: Merge all visible layers into a single PNG for seamless img2img pipeline integration, with Google Fonts and letter spacing rendered correctly
- **Selection Tools**: Select (rectangular) and lasso (freeform) selection tools for precise area manipulation on the canvas
- **Blur Tool**: Gaussian blur brush for softening or obscuring regions of the canvas
- **Clone Stamp**: Sample from one area of the canvas and paint that content elsewhere for seamless duplication and touch-ups
- **Canvas Zoom & Pan**: Zoom in/out and pan across the canvas for detailed editing at any scale
- **Canvas Keyboard Shortcuts**: Keyboard shortcuts for switching between canvas tools, adjusting brush size, undo/redo, and other common operations
- **Blank Canvas Option**: Start from a blank canvas in the img2img source picker with standard or custom resolutions
- **Img2Img Source Image Save**: Automatically save the source drawing (`Src_*.png`) alongside the generated result (`Gen_*.png`) with matching timestamps

## Anlas Balance Tracker
- **Real-Time Anlas Display**: Current Anlas balance shown in the app bar
- **Auto-Refresh**: Balance automatically updates after each generation

## Furry Mode
- **Fur Dataset Prefix Toggle**: Enable fur dataset prefix for txt2img and Cascade generation to target the furry model

## In-App Update Checker
- **GitHub Releases Integration**: Check for new NAIWeaver versions via the GitHub releases API with in-app notification

## Slideshow
- **Configurable Slideshow Player**: Full-screen image slideshow with customizable transition duration
- **Ken Burns Effect**: Animated pan and zoom during slide display for dynamic visual presentation
- **Source Selection**: Play slideshows from the full gallery or a specific album
- **Saved Configurations**: Create, name, and save multiple slideshow configurations with a default selection

## Gallery
- **Image Vault**: Browse all generated images with search and filtering
- **Full-Screen Detail View**: PageView swipe navigation with keyboard support, per-page zoom with double-tap (2.5x) and pinch-to-zoom, auto-hiding controls with tap/hover to reveal and a pin button that keeps the overlays on screen (remembered across sessions and backups) (grey screen rendering bug fixed)
- **Detail View Action Bar**: Bottom action bar with Prompt Import, Img2Img, Enhance, Director Tools, Remove BG, Upscale, NAI Upscale, Char Ref, Vibe, and Slideshow actions
- **Metadata Display**: Prompt text, resolution, scale, steps, sampler, and seed shown as chips in the detail view
- **Post-Processing Badge Detection**: Filename prefix-based badges for processed images
- **EXIF Date Preservation**: Gallery import preserves original creation dates from EXIF metadata, fixing Android date clustering issues
- **OriginalDate PNG Chunk**: Refresh-resilient date recovery via injected PNG text chunk
- **Auto-Save**: Automatically saves all generated images to the output folder (configurable)
- **Export Button**: Save images from the gallery detail view with platform-branched behavior (Downloads folder on mobile, save-as dialog on desktop) and filename collision handling
- **Favorites**: Star/pin images in the gallery with a favorites-only filter toggle, persisted via SharedPreferences
- **Multi-Select**: Long-press (mobile) or rectangle drag (desktop) to select multiple images, with select-all toggle
- **Bulk Export**: Export multiple selected images at once to device gallery (mobile) or chosen folder (desktop)
- **Bulk Delete**: Delete multiple selected images with confirmation dialog
- **Virtual Albums**: Folder-like organization without moving files, managed via SharedPreferences
- **Sort Options**: Sort by date, name, file size, or date added in ascending or descending order (8 sort modes)
- **Move to Album**: Move-to-album option in the "Add to album" bottom sheet
- **Side-by-Side Comparison**: Compare two images with synced zoom, swap, and metadata chips
- **Image Info Overlay**: Hover over gallery tiles on desktop to see prompt and filename

## NAIWeaver Packs
- **Pack Export**: Select presets, styles, wildcards, saved references, and vibe transfers to bundle into a `.vpack` ZIP archive
- **Pack Import**: Open `.vpack` files, preview contents, and selectively import items; large packs are read from disk in the background with a progress bar
- **Director Reference Bundling**: Reference images extracted to `references/` in the ZIP and restored on import via `@ref:filename` pointers
- **Saved References in Packs**: Saved director references included in pack export/import for portable reference sharing
- **Vibe Transfers in Packs**: Vibe transfer configurations included in pack export/import for sharing aesthetic styles
- **Pack Manager UI**: Full management interface in the Tools Hub for creating, browsing, and importing packs

## Metadata System
- **PNG Metadata Injection**: Generation settings (prompt, seed, dimensions, sampler, etc.) embedded in PNG Comment and Description text chunks using isolate-based processing
- **PNG Metadata Extraction**: Read settings back from any PNG with embedded metadata
- **Drop or Paste an Image** (desktop): Drop an image on the main screen, or paste one into the prompt (Ctrl/Cmd+V or right-click), and choose: import its settings, img2img, Precise Reference (with type), Vibe Transfer or Director Tools. Nothing changes until you pick; actions the model can't use say why; several images can be added as references or vibes together
- **Selective Metadata Import**: Choose which categories to import (Prompt, Negative Prompt, Characters, Seed, Styles, Settings) with unavailable categories auto-detected and greyed out

## Localization
- **Multi-Language Support**: English, Japanese, and Simplified Chinese included out of the box
- **Extensible via ARB Files**: Add new languages by creating a new `.arb` file in `lib/l10n/` and running the Flutter localization generator
- **Locale Persistence**: Selected language saved across sessions via SharedPreferences
- **Full UI Coverage**: All tool names, labels, buttons, and messages are localized

## Linux Support
- **AppImage Build**: Linux desktop support via AppImage distribution
- **CI/CD Integration**: Automated Linux AppImage builds via GitHub Actions

## Android / Mobile Support
- **Responsive Layouts**: Adaptive UI that switches between desktop (sidebar, row layouts) and mobile (drawers, column stacking) based on platform
- **Mobile Navigation**: Tools Hub uses `endDrawer` on mobile; list+editor tools use `_showingEditor` flag for list/editor navigation
- **Bottom Sheet Settings**: Img2Img settings presented via FAB and `showModalBottomSheet` on mobile
- **Touch-Friendly Controls**: Enlarged slider thumbs (8px vs 4px desktop), `touchTarget()` sizing utilities
- **Keyboard-Aware Layout**: Prompt field offset adjusts for `viewInsets.bottom` on mobile
- **Safe Area Handling**: Proper `SafeArea` wrapping with `bottom: false` for body content

## Theme System
- **Token-Based Theming**: All UI colors and fonts flow through `VisionTokens` semantic design tokens, accessed via `context.t` extension
- **8 Built-In Themes**: OLED Dark (default), Soft Dark, Midnight, Pastel Purple, Rose Quartz, Emerald, Amber Terminal, Cyberpunk
- **Custom User Themes**: Create, edit, and delete custom themes based on any existing theme, persisted via SharedPreferences
- **17 Configurable Colors**: Background, surface (high/mid), text (primary/secondary/tertiary/disabled/minimal), border (strong/medium/subtle), accent (main/edit/success/danger), bgRemoval, upscale
- **Font Selection**: 7 font options (JetBrains Mono, Fira Code, IBM Plex Mono, Space Mono, Roboto Mono, Inter, Space Grotesk) via Google Fonts
- **Text Scale**: Adjustable font scale slider (75%–150%) applied globally through `t.fontSize()`
- **Bright Mode Toggle**: Per-theme toggle for brighter or dimmer text rendering
- **Color Picker**: Hex color input with curated palette grid for quick color selection
- **Live Preview**: Theme changes preview in real-time before saving

## Security & Guest Mode
- **PIN Lock**: 4-digit PIN to lock the app on launch, with set/verify dialogs and SHA-256 + salt hashing
- **Lock on Resume**: Re-lock the app when returning from background (configurable)
- **Biometric Unlock**: Fingerprint or face unlock support via `local_auth` (configurable), with enrollment availability check before enabling
- **API Key Backup Fallback**: Automatic fallback to backed-up API key when primary key storage fails or is corrupted
- **Guest Mode** (called Demo Mode before): For handing someone your device or sharing your screen. The gallery, its counts, slideshows and the gallery ZIP use only the images on your Guest List, and albums and saved slideshows without one are left out; persisted via SharedPreferences
- **Separate Guest Workspace**: Turning it on puts away your prompts, image, characters, references and tool sessions (img2img, Enhance, Director Tools, Canvas, Cascade, Text Gen); turning it off brings them back, also after a restart when Remember Session is on. Guests start blank, and what they type is cleared at the end. Images they save stay in the gallery, not on the Guest List
- **Hidden Tools**: Wildcards, Tag Library, Presets, Styles, Characters and pack export/import are covered while it is on
- **PIN to Turn Off**: Uses the app PIN (or biometrics) if one is set, also for editing the Guest List or Guest Prompt Tags while it is on. Without a PIN anyone can turn it off, which the app says when you turn it on
- **Guest List**: Full-screen grid picker for the images guests may see, with ALL/CLEAR bulk actions (confirmed first) and toggleable grid columns (cycles 2–3 on mobile, 3–5 on desktop); images can also be added or removed from the gallery's selection bar and the image view
- **Tag Suggestion Suppression**: Tag auto-suggest is hidden in every text field while Guest Mode is on
- **Guest Prompt Tags**: Configurable positive prefix (default: "safe") and negative prefix (default: "nsfw, explicit") prepended to what is sent in txt2img, img2img, inpaint, Enhance and Cascade while Guest Mode is on. They nudge the model and guarantee nothing. Not used by Director Tools or Text Gen, and V5 Full Medium sends no negative

## UI / UX
- **Dark Theme (Default)**: High-contrast black (#000000) background with off-white (#FAFAFA) text, JetBrains Mono font
- **Collapsible Settings Panel**: Slide-up advanced settings panel with grabber handle
- **Interactive Image Viewer**: Pinch-to-zoom with `InteractiveViewer` (the whole preview box takes pointers, including the letterbox bands), loading pulse animation, drag-drop overlay
- **Top-Centre Toasts**: Short confirmations such as "Copied to clipboard" appear as a toast at the top of the screen so they never cover a bottom action bar
- **Character Shelf**: Horizontal scrollable shelf for quick character management on the main screen (compact mode); alternative expanded inline editor available in the settings panel
- **Director Reference Shelf**: Horizontal shelf with type-colored chips for reference images (toggleable via Settings)
- **Vibe Transfer Shelf**: Horizontal shelf with green-accented chips for vibe references (toggleable via Settings)
- **Quick Edit Button**: One-tap access to send the current generation into the Img2Img editor
- **Sidebar Layout Modes**: Configurable layout modes including default (bottom panel) and widescreen sidebar for ultrawide displays, selectable in Settings
- **Device Export**: Export images directly to device storage from the quick action overlay and gallery views
- **Quick Action Overlay**: Floating action buttons on the image viewer for Save, Edit, Remove BG, Upscale, Enhance, Director Tools, and Export to Device (individually configurable)

## On-Device ML Processing
- **ML Model Registry**: 8 downloadable models across 3 categories (background removal, upscaling, segmentation)
- **Device Capability Detection**: Automatic GPU acceleration detection (DirectML, CUDA, CoreML, NNAPI) with RAM-aware model recommendations
- **Graceful GPU Fallback**: Automatic provider fallback chain (CUDA → DirectML → CPU) when DLLs are missing
- **Background Removal**: 3 models (ISNet Anime, RMBG-2.0 Q4F16, RMBG-2.0 FP16) with binary mask and alpha matte output modes
- **Image Upscaling**: 3 models (SPAN 2x DC, Compact 2x, RealPLKSR 2x DC) with tiled processing for large images to avoid memory issues
- **Interactive Segmentation**: SAM 2.1-Tiny with point-based selection using separate encoder and decoder model pair
- **Batch Processing**: Apply BG removal or upscaling across multiple gallery images in one operation
- **Sprite Sheet Generation**: Generate sprite sheets from batch-processed images
- **ML Models Manager**: Tools Hub interface for browsing, downloading, and managing ML models with progress tracking
- **SHA-256 Verification**: All model downloads verified with SHA-256 integrity checks
- **Comparison Slider**: Reusable before/after widget with synchronized zoom and pan for comparing upscale results

## Director Tools
- **6 Augmentation Tools**: Remove BG, Line Art, Sketch, Colorize, Emotion, and Declutter via NovelAI's `augment-image` API
- **Emotion Mood Picker**: 24 mood presets (happy, sad, angry, smug, aroused, scared, surprised, tired, etc.)
- **Colorize Controls**: Defry (defringe) strength parameter and optional prompt input for guided colorization
- **Multi-Access Points**: Accessible from Tools Hub, image viewer quick actions, and gallery detail view action bar

## Enhance
- **Quick Img2Img Refinement**: One-tap image enhancement with configurable strength, noise, and scale controls; the numeric scale chips follow NovelAI's 2× / 1.5× / 1× rule filtered by the 3,145,728 px cap
- **Enhance "Max" (V5)**: A MAX ✨ chip (offered when the source is below 0.8 × the pixel cap) sends the source at its own size (64-rounded) with `upscaled_enhance: true` and gets it back at 2× — or the source aspect scaled to the 3,145,728 px cap when 2× would exceed it; the dimension line shows the predicted size. Verified live on 2026-09-09: Max is charged in Anlas even on Opus (output-size img2img price × strength × ~1.46), and the Anlas figure uses that fit
- **Multi-Access Points**: Accessible from Tools Hub, image viewer quick actions, and gallery detail view action bar

## Quick Action Overlay
- **Floating Action Buttons**: 7 buttons on the generated image viewer — Save, Edit, Remove BG, Upscale, Enhance, Director Tools, Export to Device
- **Individually Configurable**: Each button can be shown or hidden via Settings
- **Context-Aware**: BG Removal and Upscale buttons only appear when at least one corresponding ML model is downloaded

## Keyboard Shortcuts
- **Ctrl+Enter**: Generate image from any focused field without clicking the Generate button
- **Alt+Arrow**: Cycle through prompt styles made for the active model with Alt+Left/Right arrow keys
- **Canvas Tool Shortcuts**: Single-key shortcuts for switching between paint, erase, select, lasso, blur, clone stamp, and other canvas tools

## NovelAI API Upscaling
- **Server-Side 4x Upscale**: High-quality image upscaling via NovelAI's API as an alternative to local ML models
- **Backend Toggle**: Configurable upscale backend selection (ML Local vs NovelAI API) in Settings

## Post-Processing
- **SMEA / SMEA DYN / Decrisper**: Removed — no V4+ model supports them; presets that still carry the flags show a note instead
- **On-Device Upscaling**: Local ML-powered 2x upscaling (see On-Device ML Processing)
- **NovelAI API Upscaling**: Server-side 4x upscaling (see NovelAI API Upscaling)
- **Background Removal**: On-device BG removal with multiple model options (see On-Device ML Processing)
- **Director Tools**: Server-side image augmentation (see Director Tools)
