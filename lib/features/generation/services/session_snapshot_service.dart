import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../../../core/models/nai_model.dart';
import '../../../core/services/kv_store.dart';
import '../models/nai_character.dart';
import '../../director_ref/models/director_reference.dart';
import '../../vibe_transfer/models/vibe_transfer.dart';

/// Data object for session snapshot serialization.
class SessionSnapshot {
  final String prompt;
  final String negativePrompt;
  final String seed;
  final double width;
  final double height;
  final double scale;
  final double steps;
  final String sampler;
  final bool smea;
  final bool smeaDyn;
  final bool decrisper;
  final String noiseSchedule;
  final double cfgRescale;
  final double? varietyBoostSigma;
  final bool randomizeSeed;
  final bool autoPositioning;
  final List<String> activeStyleNames;
  final bool isStyleEnabled;
  final bool furryMode;
  final NaiModel model;
  final bool transparentBackground;
  final List<NaiCharacter> characters;
  final List<NaiInteraction> interactions;
  final List<DirectorReference> directorReferences;
  final List<VibeTransfer> vibeTransfers;

  /// Per-model steps / guidance memory (ModelSettingsMemory.toJson). Null
  /// when the snapshot predates it.
  final Map<String, dynamic>? modelSettingsMemory;

  SessionSnapshot({
    required this.prompt,
    required this.negativePrompt,
    required this.seed,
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
    required this.randomizeSeed,
    required this.autoPositioning,
    required this.activeStyleNames,
    required this.isStyleEnabled,
    required this.furryMode,
    required this.model,
    this.transparentBackground = false,
    required this.characters,
    required this.interactions,
    required this.directorReferences,
    required this.vibeTransfers,
    this.modelSettingsMemory,
  });

  Map<String, dynamic> toJson() => {
        'prompt': prompt,
        'negative_prompt': negativePrompt,
        'seed': seed,
        'width': width,
        'height': height,
        'scale': scale,
        'steps': steps,
        'sampler': sampler,
        'smea': smea,
        'smea_dyn': smeaDyn,
        'decrisper': decrisper,
        'noise_schedule': noiseSchedule,
        'cfg_rescale': cfgRescale,
        'variety_boost_sigma': varietyBoostSigma,
        'randomize_seed': randomizeSeed,
        'auto_positioning': autoPositioning,
        'active_style_names': activeStyleNames,
        'is_style_enabled': isStyleEnabled,
        'furry_mode': furryMode,
        'nai_model': model.id,
        // Legacy flag kept so older builds reading this file stay coherent.
        'use_curated': model.isCurated,
        'transparent_background': transparentBackground,
        'characters': characters.map((c) => c.toJson()).toList(),
        'interactions': interactions.map((i) => i.toJson()).toList(),
        'director_references':
            directorReferences.map((r) => r.toJson()).toList(),
        'vibe_transfers': vibeTransfers.map((v) => v.toJson()).toList(),
        if (modelSettingsMemory != null)
          'model_settings_memory': modelSettingsMemory,
      };

  factory SessionSnapshot.fromJson(Map<String, dynamic> json) {
    final characters = (json['characters'] as List<dynamic>?)
            ?.map((c) => NaiCharacter.fromJson(c as Map<String, dynamic>))
            .toList() ??
        [];
    final interactions = (json['interactions'] as List<dynamic>?)
            ?.map((i) => NaiInteraction.fromJson(i as Map<String, dynamic>))
            .toList() ??
        [];
    final directorReferences = (json['director_references'] as List<dynamic>?)
            ?.map(
                (r) => DirectorReference.fromJson(r as Map<String, dynamic>))
            .toList() ??
        [];
    final vibeTransfers = (json['vibe_transfers'] as List<dynamic>?)
            ?.map((v) => VibeTransfer.fromJson(v as Map<String, dynamic>))
            .toList() ??
        [];

    return SessionSnapshot(
      prompt: json['prompt'] as String? ?? '',
      negativePrompt: json['negative_prompt'] as String? ?? '',
      seed: json['seed'] as String? ?? '',
      width: (json['width'] as num?)?.toDouble() ?? 832,
      height: (json['height'] as num?)?.toDouble() ?? 1216,
      scale: (json['scale'] as num?)?.toDouble() ?? 5.0,
      steps: (json['steps'] as num?)?.toDouble() ?? 28,
      sampler: json['sampler'] as String? ?? 'k_euler_ancestral',
      smea: json['smea'] as bool? ?? false,
      smeaDyn: json['smea_dyn'] as bool? ?? false,
      decrisper: json['decrisper'] as bool? ?? false,
      noiseSchedule: json['noise_schedule'] as String? ?? 'karras',
      cfgRescale: (json['cfg_rescale'] as num?)?.toDouble() ?? 0,
      varietyBoostSigma: (json['variety_boost_sigma'] as num?)?.toDouble(),
      randomizeSeed: json['randomize_seed'] as bool? ?? true,
      autoPositioning: json['auto_positioning'] as bool? ?? false,
      activeStyleNames: (json['active_style_names'] as List<dynamic>?)
              ?.cast<String>()
              .toList() ??
          [],
      isStyleEnabled: json['is_style_enabled'] as bool? ?? true,
      furryMode: json['furry_mode'] as bool? ?? false,
      // Pre-V5 snapshots only carry `use_curated`; map it to the V4.5 model
      // (never auto-migrate to V5).
      model: NaiModel.tryParse(json['nai_model'] as String?) ??
          NaiModel.fromLegacyCurated(json['use_curated'] as bool? ?? false),
      transparentBackground: json['transparent_background'] as bool? ?? false,
      characters: characters,
      interactions: interactions,
      directorReferences: directorReferences,
      vibeTransfers: vibeTransfers,
      modelSettingsMemory: json['model_settings_memory'] is Map
          ? Map<String, dynamic>.from(json['model_settings_memory'] as Map)
          : null,
    );
  }
}

/// Handles saving, restoring, and deleting session snapshot files.
class SessionSnapshotService {
  static const String _prefsKey = 'session_snapshot';
  final String sessionFilePath;

  SessionSnapshotService({required this.sessionFilePath});

  /// The last queued save or delete. They run one at a time in call order, so
  /// a delete always lands after a save already in flight.
  Future<void> _pending = Future.value();

  Future<void> save(SessionSnapshot snapshot) async {
    try {
      final value = jsonEncode(snapshot.toJson());
      await _enqueue(() => KvStore.writeString(
            path: sessionFilePath,
            prefsKey: _prefsKey,
            value: value,
          ));
    } catch (e) {
      debugPrint('Session save error: $e');
    }
  }

  Future<void> _enqueue(Future<void> Function() action) {
    final result = _pending.then((_) => action());
    _pending = result.then((_) {}, onError: (_) {});
    return result;
  }

  Future<SessionSnapshot?> restore() async {
    try {
      final raw = await KvStore.readString(
        path: sessionFilePath,
        prefsKey: _prefsKey,
      );
      if (raw == null) return null;

      final json = jsonDecode(raw) as Map<String, dynamic>;
      return SessionSnapshot.fromJson(json);
    } catch (e) {
      debugPrint('Session restore error: $e');
      return null;
    }
  }

  Future<void> delete() async {
    try {
      await _enqueue(
          () => KvStore.remove(path: sessionFilePath, prefsKey: _prefsKey));
    } catch (e) {
      debugPrint('Session delete error: $e');
    }
  }
}
