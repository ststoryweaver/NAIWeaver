import 'package:flutter/foundation.dart';
import '../../features/director_ref/models/director_reference.dart';
import '../../features/vibe_transfer/models/vibe_transfer.dart';
import '../../features/generation/models/nai_character.dart';
import 'json_list_store.dart';

class GenerationPreset {
  final String name;
  final String prompt;
  final String negativePrompt;
  final double width;
  final double height;
  final double scale;
  final double steps;
  final String sampler;
  final bool smea;
  final bool smeaDyn;
  final bool decrisper;

  /// Noise schedule, Prompt Guidance Rescale and Variety+ (issue #35). All
  /// three default to NovelAI's own defaults so presets saved before they
  /// existed load unchanged: karras / 0 / off.
  final String noiseSchedule;
  final double cfgRescale;
  /// `skip_cfg_above_sigma`; null = Variety+ off.
  final double? varietyBoostSigma;

  /// NovelAI model id the preset pins (`nai-diffusion-5-full` …). Null =
  /// "preset doesn't pin a model" (every preset saved before V5).
  final String? model;
  final List<NaiCharacter> characters;
  final List<NaiInteraction> interactions;
  final List<DirectorReference> directorReferences;
  final List<VibeTransfer> vibeTransfers;

  GenerationPreset({
    required this.name,
    required this.prompt,
    required this.negativePrompt,
    required this.width,
    required this.height,
    required this.scale,
    required this.steps,
    required this.sampler,
    required this.smea,
    required this.smeaDyn,
    required this.decrisper,
    this.noiseSchedule = 'karras',
    this.cfgRescale = 0,
    this.varietyBoostSigma,
    this.model,
    this.characters = const [],
    this.interactions = const [],
    this.directorReferences = const [],
    this.vibeTransfers = const [],
  });

  Map<String, dynamic> toJson() => {
        'name': name,
        'prompt': prompt,
        'negativePrompt': negativePrompt,
        'width': width,
        'height': height,
        'scale': scale,
        'steps': steps,
        'sampler': sampler,
        'smea': smea,
        'smeaDyn': smeaDyn,
        'decrisper': decrisper,
        'noiseSchedule': noiseSchedule,
        'cfgRescale': cfgRescale,
        'varietyBoostSigma': varietyBoostSigma,
        if (model != null) 'model': model,
        'characters': characters.map((c) => c.toJson()).toList(),
        'interactions': interactions.map((i) => i.toJson()).toList(),
        'directorReferences': directorReferences.map((r) => r.toJson()).toList(),
        'vibeTransfers': vibeTransfers.map((v) => v.toJson()).toList(),
      };

  /// [refImage] supplies a director reference's image when its JSON points at
  /// a file instead of holding the image inline (packs); null = inline.
  factory GenerationPreset.fromJson(Map<String, dynamic> json,
          {Uint8List? Function(Map<String, dynamic> ref)? refImage}) =>
      GenerationPreset(
        name: json['name'],
        prompt: json['prompt'],
        negativePrompt: json['negativePrompt'],
        width: (json['width'] as num).toDouble(),
        height: (json['height'] as num).toDouble(),
        scale: (json['scale'] as num).toDouble(),
        steps: (json['steps'] as num).toDouble(),
        sampler: json['sampler'],
        smea: json['smea'] ?? false,
        smeaDyn: json['smeaDyn'] ?? false,
        decrisper: json['decrisper'] ?? false,
        noiseSchedule: json['noiseSchedule'] as String? ?? 'karras',
        cfgRescale: (json['cfgRescale'] as num?)?.toDouble() ?? 0,
        varietyBoostSigma: (json['varietyBoostSigma'] as num?)?.toDouble(),
        model: json['model'] as String?,
        characters: (json['characters'] as List<dynamic>?)
                ?.map((c) => NaiCharacter.fromJson(c as Map<String, dynamic>))
                .toList() ??
            const [],
        interactions: (json['interactions'] as List<dynamic>?)
                ?.map((i) => NaiInteraction.fromJson(i as Map<String, dynamic>))
                .toList() ??
            const [],
        directorReferences: (json['directorReferences'] as List<dynamic>?)
                ?.map((r) => DirectorReference.fromJson(
                    r as Map<String, dynamic>,
                    imageBytes: refImage?.call(r)))
                .toList() ??
            const [],
        vibeTransfers: (json['vibeTransfers'] as List<dynamic>?)
                ?.map((v) => VibeTransfer.fromJson(v as Map<String, dynamic>))
                .toList() ??
            const [],
      );
}

class PresetStorage {
  static const _store = JsonListStore<GenerationPreset>(
    prefsKey: 'saved_generation_presets',
    decode: GenerationPreset.fromJson,
  );

  static Future<List<GenerationPreset>> loadPresets(String filePath) async {
    try {
      return await _store.load(filePath) ?? [];
    } catch (e) {
      debugPrint("Error loading presets: $e");
      return [];
    }
  }

  /// False (never an exception) when the presets could not be stored.
  static Future<bool> savePresets(
      String filePath, List<GenerationPreset> presets) async {
    try {
      // Lazy, so only one preset's images are encoded at a time. A copy of the
      // list, because the caller may change it while the file is written.
      await _store.save(filePath, List.of(presets).map((p) => p.toJson()));
      return true;
    } catch (e) {
      debugPrint("Error saving presets: $e");
      return false;
    }
  }
}
