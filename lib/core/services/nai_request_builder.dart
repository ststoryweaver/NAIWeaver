import '../../features/generation/models/nai_character.dart';
import '../../features/generation/services/active_characters.dart';
import '../models/nai_model.dart';

/// Strips backslashes from a prompt before it reaches the NovelAI API.
/// NovelAI prompts have no use for `\` (it's not an escape or weighting
/// character in their syntax), and stray backslashes — usually pasted in by
/// accident from other tooling — only pollute the prompt. Done here, at the
/// single API chokepoint, so every path (txt2img, img2img, characters) is
/// covered. Returns an empty string for null input.
String sanitizePromptForNai(String? prompt) =>
    (prompt ?? '').replaceAll('\\', '');

/// Pure builder for the `/ai/generate-image` request body.
///
/// This is the per-model sanitizer NovelAI's own frontend applies before it
/// POSTs (research doc §2.3), expressed as data from [NaiCaps]:
///
/// * V4.5 bodies are unchanged from what this app has always sent, except
///   that `sm` / `sm_dyn` are forced false (sending `true` returns HTTP 500
///   on every V4+ model).
/// * `noise_schedule` is honoured only where the model offers a picker
///   (V4.5); V5 always gets its forced default. `cfg_rescale` and
///   `skip_cfg_above_sigma` (Variety+) are emitted only for models whose caps
///   allow them — V5 drops Variety+ at launch.
/// * V5 bodies drop `sm`/`sm_dyn` entirely, force `noise_schedule: karras`,
///   drop the Vibe Transfer / Director Reference arrays (not supported at
///   launch), send `params_version: 4`, raw 3-dp character centers, and emit
///   the alpha fields only when transparency is requested.
/// * A model with fixed settings (V5 Full Medium) gets its own steps, sampler
///   and negative whatever the caller passed; character negatives go out blank.
///
/// No I/O, no Flutter — unit-testable.
Map<String, dynamic> buildNaiGenerateBody({
  required NaiModel model,
  required String prompt,
  required int width,
  required int height,
  required int seed,
  int steps = 28,
  double scale = 6.0,
  String sampler = 'k_euler_ancestral',
  String? negativePrompt,
  bool smea = false,
  bool smeaDyn = false,
  bool decrisper = false,
  String? noiseSchedule,
  double? cfgRescale,
  double? varietyBoostSigma,
  String? promptPrefix,
  String? promptSuffix,
  List<NaiCharacter> characters = const [],
  List<NaiInteraction> interactions = const [],
  String action = 'generate',
  String? sourceImageBase64,
  String? maskBase64,
  double? img2imgStrength,
  double? img2imgNoise,
  bool? colorCorrect,
  bool upscaledEnhance = false,
  int? maskBlur,
  List<String>? directorRefImages,
  List<Map<String, dynamic>>? directorRefDescriptions,
  List<double>? directorRefStrengths,
  List<double>? directorRefSecondaryStrengths,
  List<double>? directorRefInfoExtracted,
  List<String>? vibeTransferImages,
  List<double>? vibeTransferStrengths,
  List<double>? vibeTransferInfoExtracted,
  bool? useCoords,
  bool transparentBackground = false,
}) {
  // V5 Curated inpainting is routed to the V4.5 Curated wire model, so the
  // body must be V4.5-shaped as well; every other action shapes for `model`.
  final bodyModel = model.bodyModelFor(action);
  final caps = bodyModel.caps;
  final transparent = transparentBackground && caps.transparency;

  // NovelAI prepends `transparent background` to the quality suffix when the
  // Transparent BG toggle is on; we slot it between the prompt and the style
  // suffix so it lands in the same place.
  final alphaTag = transparent ? ', transparent background' : '';
  String inputPrompt = sanitizePromptForNai(
      '${promptPrefix ?? ''}$prompt$alphaTag${promptSuffix ?? ''}');

  // Leave out characters that are off (before the cap, so they don't use up
  // places), then cap at what the model accepts.
  final active = ActiveCharacters.of(characters, interactions);
  final effectiveCharacters = active.characters.length > caps.maxCharacters
      ? active.characters.sublist(0, caps.maxCharacters)
      : active.characters;

  // NovelAI's web UI collects quoted strings from the base prompt *and*
  // every character prompt, then appends them as a `teXt:` block at the
  // very end of the base caption (after style suffixes). Manual `Text:` /
  // `teXt:` disables the auto path.
  if (caps.autoText) {
    inputPrompt = applyAutoText(
      inputPrompt,
      extraSources: effectiveCharacters.map(
        (c) => sanitizePromptForNai(c.prompt),
      ),
    );
  }
  // Styles, demo mode and the user's own negative all arrive in
  // [negativePrompt], so a model with fixed settings drops every one of them.
  final fixed = caps.fixedSettings;
  final effectiveNegativePrompt = fixed != null
      ? fixed.negativeFor(inputPrompt)
      : sanitizePromptForNai(negativePrompt);
  final bool isMultiCharacter = effectiveCharacters.isNotEmpty;

  Map<String, dynamic> centerJson(NaiCoordinate c) => caps.freeformPosition
      ? {'x': _round3(c.x), 'y': _round3(c.y)}
      : c.toJson();

  // Build character captions with interaction tags
  final List<Map<String, dynamic>> charCaptions = [];
  for (int i = 0; i < effectiveCharacters.length; i++) {
    final character = effectiveCharacters[i];
    String caption = character.prompt;

    for (final interaction in active.interactions) {
      if (interaction.type == InteractionType.mutual) {
        if (interaction.sourceCharacterIndices.contains(i)) {
          caption = 'mutual#${interaction.actionName}, $caption';
        }
      } else {
        if (interaction.sourceCharacterIndices.contains(i)) {
          caption = 'source#${interaction.actionName}, $caption';
        } else if (interaction.targetCharacterIndices.contains(i)) {
          caption = 'target#${interaction.actionName}, $caption';
        }
      }
    }

    charCaptions.add({
      'char_caption': sanitizePromptForNai(caption),
      'centers': [centerJson(character.center)],
    });
  }

  // DDIM is silently remapped to Euler Ancestral on V4/V5 by NovelAI's UI.
  final effectiveSampler =
      fixed?.sampler ?? (sampler == 'ddim' ? 'k_euler_ancestral' : sampler);

  final sendDirector = caps.characterReference &&
      (action != 'infill' || caps.characterReferenceInfill) &&
      directorRefImages != null &&
      directorRefImages.isNotEmpty;
  // Vibe Transfer and Precise/Character Reference are mutually exclusive:
  // NovelAI's own UI hides Vibe once a Director reference is set, and sending
  // both produces a ZIP whose image entry is empty or truncated (issue #24) —
  // which used to be saved verbatim as a corrupt file. Director wins, matching
  // the frontend. V5 has no Vibe Transfer, and its inpainting takes no
  // Precise Reference ("not yet supported" per NovelAI).
  // Inpaint strength. On V4+ models the top-level `strength` alone does
  // nothing for infill: NovelAI's site (and the Krita plugin, which mirrors
  // it) also sends `inpaintImg2ImgStrength`, plus — below 100% — the nested
  // `img2img` block that the official schema describes as "used by inpaint".
  // Every model the app offers inpaints through a V4+ wire model (V5 Curated
  // routes to V4.5 Curated), so this applies to all infill bodies. Plain
  // img2img keeps its flat strength/noise keys untouched.
  final inpaintStrength = action == 'infill'
      ? ((img2imgStrength ?? 1.0) * 100).round() / 100
      : null;

  // Vibes need the selected model's capability too, not just the body
  // model's: V5 Curated inpaints through V4.5 Curated, which takes vibes, but
  // V5 never sends them. For V4.5 the two caps are the same model.
  final sendVibes = model.caps.vibeTransfer &&
      caps.vibeTransfer &&
      !sendDirector &&
      vibeTransferImages != null &&
      vibeTransferImages.isNotEmpty;

  final parameters = <String, dynamic>{
    'params_version': bodyModel.defaults.paramsVersion,
    'width': width,
    'height': height,
    'scale': scale,
    'sampler': effectiveSampler,
    'steps': fixed?.steps ?? steps,
    'seed': seed,
    'n_samples': 1,
    // `caps.noiseSchedule` means "the user may pick one". When false (V5) the
    // frontend deletes the key and re-adds the forced default — so an
    // unsupported choice can never leak through. Unknown values fall back to
    // the model default rather than being passed to the API verbatim.
    'noise_schedule': caps.noiseSchedule
        ? (noiseSchedule != null &&
                bodyModel.noiseSchedules.contains(noiseSchedule)
            ? noiseSchedule
            : bodyModel.defaults.noiseSchedule)
        : bodyModel.defaults.noiseSchedule,
    // V4.5: keep the keys (byte-identical body) but never true.
    // V5: the frontend deletes them outright.
    if (!bodyModel.isV5) 'sm': caps.smea && smea,
    if (!bodyModel.isV5) 'sm_dyn': caps.smea && smeaDyn,
    'dynamic_thresholding': caps.decrisper && decrisper,
    // Prompt Guidance Rescale. Supported on V4.5 and V5 alike; 0 is NovelAI's
    // default and is sent explicitly, matching their frontend.
    if (caps.cfgRescale)
      'cfg_rescale': cfgRescale ?? bodyModel.defaults.cfgRescale,
    // Variety+ raises the sigma floor below which CFG is skipped. The
    // frontend sends null when the toggle is off, and deletes the key
    // entirely on models without the capability (V5 at launch).
    if (caps.varietyPlus) 'skip_cfg_above_sigma': varietyBoostSigma,
    'uc': effectiveNegativePrompt,
    if (isMultiCharacter)
      'characterPrompts': charCaptions.map((cc) {
        return {
          'prompt': cc['char_caption'],
          'center': (cc['centers'] as List).isNotEmpty
              ? (cc['centers'] as List).first
              : {'x': 0.5, 'y': 0.5},
        };
      }).toList(),
    'v4_prompt': {
      'caption': {
        'base_caption': inputPrompt,
        'char_captions': charCaptions,
      },
      'use_coords': active.useCoords(useCoords) ?? isMultiCharacter,
      'use_order': true,
    },
    'v4_negative_prompt': {
      'caption': {
        'base_caption': effectiveNegativePrompt,
        'char_captions': effectiveCharacters.map((c) {
          final neg = c.toV4NegativePrompt();
          final caption = neg['char_caption'];
          if (caption is String) {
            neg['char_caption'] =
                fixed != null ? '' : sanitizePromptForNai(caption);
          }
          neg['centers'] = [centerJson(c.center)];
          return neg;
        }).toList(),
      }
    },
    // V5-only extras, in the order NovelAI's frontend emits them.
    if (bodyModel.isV5 && effectiveSampler == 'k_euler_ancestral') ...{
      'deliberate_euler_ancestral_bug': false,
      'prefer_brownian': true,
    },
    if (transparent) ...{
      'straight_alpha': true,
      'tag_hint_transparent_background': true,
    },
    if (fixed != null) 'tag_hint_uc_preset': fixed.ucPresetHint,
    // img2img / inpainting parameters
    if (action != 'generate' && sourceImageBase64 != null)
      'image': sourceImageBase64,
    if (action != 'generate' && maskBase64 != null) 'mask': maskBase64,
    if (action != 'generate' && img2imgStrength != null)
      'strength': img2imgStrength,
    if (inpaintStrength != null) 'inpaintImg2ImgStrength': inpaintStrength,
    if (inpaintStrength != null && inpaintStrength < 1)
      'img2img': {
        'strength': inpaintStrength,
        'color_correct': colorCorrect ?? true,
      },
    if (action == 'img2img' && img2imgNoise != null) 'noise': img2imgNoise,
    if (action == 'img2img') 'extra_noise_seed': seed,
    // Enhance "Max": img2img at the SOURCE size, the server scales the result
    // to the 3,145,728 px cap. Only models with the capability (V5) get the
    // key at all, following the per-caps stripping above.
    if (action == 'img2img' && caps.maxEnhance && upscaledEnhance)
      'upscaled_enhance': true,
    if (action != 'generate') 'add_original_image': true,
    if (action == 'infill' && maskBlur != null) 'mask_blur': maskBlur,
    // Director reference (Precise Reference) parameters
    if (sendDirector) 'director_reference_images': directorRefImages,
    if (sendDirector &&
        directorRefDescriptions != null &&
        directorRefDescriptions.isNotEmpty)
      'director_reference_descriptions': directorRefDescriptions,
    if (sendDirector &&
        directorRefStrengths != null &&
        directorRefStrengths.isNotEmpty)
      'director_reference_strength_values': directorRefStrengths,
    if (sendDirector &&
        directorRefSecondaryStrengths != null &&
        directorRefSecondaryStrengths.isNotEmpty)
      'director_reference_secondary_strength_values':
          directorRefSecondaryStrengths,
    if (sendDirector &&
        directorRefInfoExtracted != null &&
        directorRefInfoExtracted.isNotEmpty)
      'director_reference_information_extracted': directorRefInfoExtracted,
    // Vibe Transfer (Reference Image) parameters
    if (sendVibes) 'reference_image_multiple': vibeTransferImages,
    if (sendVibes &&
        vibeTransferStrengths != null &&
        vibeTransferStrengths.isNotEmpty)
      'reference_strength_multiple': vibeTransferStrengths,
    if (sendVibes &&
        vibeTransferInfoExtracted != null &&
        vibeTransferInfoExtracted.isNotEmpty)
      'reference_information_extracted_multiple': vibeTransferInfoExtracted,
  };

  return {
    'input': inputPrompt,
    'model': action == 'infill' ? model.inpaintingId : model.id,
    'action': action,
    'parameters': parameters,
  };
}

double _round3(double v) => (v * 1000).round() / 1000;

final RegExp _quotedText = RegExp(r'"([^"\n]+)"|「([^」\n]+)」');
/// Manual `Text:` / `teXt:` (any casing) already in the prompt, as its own
/// comma-or-newline-delimited tag, disables auto-collection.
final RegExp _hasTextBlock = RegExp(
  r'(?:^|[\n,])\s*teXt\s*:',
  caseSensitive: false,
);

List<String> extractQuotedStrings(String text) => _quotedText
    .allMatches(text)
    .map((m) => (m.group(1) ?? m.group(2) ?? '').trim())
    .where((s) => s.isNotEmpty)
    .toList();

/// NovelAI V5 "auto text": quoted strings (`"..."` or `「...」`) in the base
/// prompt and in [extraSources] (character prompts) are collected, in order,
/// and appended to the base prompt as `, teXt: …` — the last thing in the
/// caption, after style suffixes. Multiple quotes are separated by a blank
/// line (`\n\n`); the quotes themselves stay in their original positions.
/// A manual `Text:` / `teXt:` block disables this.
String applyAutoText(
  String prompt, {
  Iterable<String> extraSources = const [],
}) {
  if (_hasTextBlock.hasMatch(prompt)) return prompt;
  final quoted = <String>[
    ...extractQuotedStrings(prompt),
    for (final src in extraSources) ...extractQuotedStrings(src),
  ];
  if (quoted.isEmpty) return prompt;
  final trimmed = prompt.trimRight();
  final sep = trimmed.endsWith(',') ? ' ' : ', ';
  return '$trimmed${sep}teXt: ${quoted.join('\n\n')}';
}
