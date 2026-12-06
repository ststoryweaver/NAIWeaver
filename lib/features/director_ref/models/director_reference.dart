import 'dart:convert';
import 'dart:typed_data';

enum DirectorReferenceType {
  character,
  style,
  characterAndStyle,

  /// V5 only: the outfit, without the wearer (`costume` on the wire).
  outfit,
}

extension DirectorReferenceTypeX on DirectorReferenceType {
  /// The V4.5 `base_caption`. [outfit] has no V4.5 equivalent and is never
  /// sent there (see [DirectorReference.isSendable]).
  String get apiCaption {
    switch (this) {
      case DirectorReferenceType.character:
        return 'character';
      case DirectorReferenceType.style:
        return 'style';
      case DirectorReferenceType.characterAndStyle:
        return 'character&style';
      case DirectorReferenceType.outfit:
        return 'costume';
    }
  }

  /// Only exists on models with V5-style Precise Reference.
  bool get isV5Only => this == DirectorReferenceType.outfit;

  /// Whether the V5 "Prefer same outfit" toggle applies to this type.
  bool get hasOutfitPreference =>
      this == DirectorReferenceType.character ||
      this == DirectorReferenceType.characterAndStyle;

  /// NovelAI's default for "Prefer same outfit": off for Character, on for
  /// Character & Style (the plain V4.5 captions keep their old meaning).
  bool get defaultPreferSameOutfit =>
      this == DirectorReferenceType.characterAndStyle;

  String get label {
    switch (this) {
      case DirectorReferenceType.character:
        return 'CHARACTER';
      case DirectorReferenceType.style:
        return 'STYLE';
      case DirectorReferenceType.characterAndStyle:
        return 'CHAR & STYLE';
      case DirectorReferenceType.outfit:
        return 'OUTFIT';
    }
  }
}

class DirectorReference {
  final String id;
  final Uint8List originalImageBytes;

  /// V4.5 image: padded onto the nearest of three fixed canvases.
  final String processedBase64;

  /// V5 image: cover-cropped to the nearest ~1 MP bucket. Derived, never
  /// persisted; empty until processed.
  final String processedV5Base64;
  final DirectorReferenceType type;
  final double strength;
  final double fidelity;

  /// V5 "Prefer same outfit"; null means the type's default
  /// ([DirectorReferenceTypeX.defaultPreferSameOutfit]).
  final bool? preferSameOutfit;

  /// Whether this reference is included in the generation payload. Disabled
  /// references stay in the list but are filtered out of
  /// [DirectorRefNotifier.buildPayload].
  final bool enabled;

  DirectorReference({
    required this.id,
    required this.originalImageBytes,
    required this.processedBase64,
    this.processedV5Base64 = '',
    this.type = DirectorReferenceType.character,
    this.strength = 0.6,
    this.fidelity = 0.5,
    this.preferSameOutfit,
    this.enabled = true,
  });

  bool get effectivePreferSameOutfit =>
      preferSameOutfit ?? type.defaultPreferSameOutfit;

  /// Whether this reference can be sent to a model with ([v5] = true) or
  /// without V5-style Precise Reference. Outfit references are V5 only.
  bool isSendable({required bool v5}) => v5 || !type.isV5Only;

  /// The `base_caption` for the model family. V5 encodes "Prefer same outfit"
  /// in the caption (`character_mainoutfit` / `character&style_anyoutfit`);
  /// V4.5 folds both back to the plain type.
  String captionFor({required bool v5}) {
    if (v5 && type.hasOutfitPreference) {
      final prefer = effectivePreferSameOutfit;
      if (type == DirectorReferenceType.character && prefer) {
        return 'character_mainoutfit';
      }
      if (type == DirectorReferenceType.characterAndStyle && !prefer) {
        return 'character&style_anyoutfit';
      }
    }
    return type.apiCaption;
  }

  DirectorReference copyWith({
    DirectorReferenceType? type,
    double? strength,
    double? fidelity,
    String? processedBase64,
    String? processedV5Base64,
    bool? preferSameOutfit,
    bool clearPreferSameOutfit = false,
    bool? enabled,
  }) {
    return DirectorReference(
      id: id,
      originalImageBytes: originalImageBytes,
      processedBase64: processedBase64 ?? this.processedBase64,
      processedV5Base64: processedV5Base64 ?? this.processedV5Base64,
      type: type ?? this.type,
      strength: strength ?? this.strength,
      fidelity: fidelity ?? this.fidelity,
      preferSameOutfit: clearPreferSameOutfit
          ? null
          : (preferSameOutfit ?? this.preferSameOutfit),
      enabled: enabled ?? this.enabled,
    );
  }

  /// [includeImage] = false leaves out `originalImageBytes`, for stores that
  /// keep the image in a file of its own (the native reference library).
  Map<String, dynamic> toJson({bool includeImage = true}) => {
        'id': id,
        if (includeImage) 'originalImageBytes': base64Encode(originalImageBytes),
        'type': type.name,
        'strength': strength,
        'fidelity': fidelity,
        if (preferSameOutfit != null) 'preferSameOutfit': preferSameOutfit,
        'enabled': enabled,
      };

  /// [imageBytes] supplies the image when the JSON was written without it
  /// (`toJson(includeImage: false)`).
  factory DirectorReference.fromJson(Map<String, dynamic> json,
      {Uint8List? imageBytes}) {
    final typeStr = json['type'] as String? ?? 'character';
    final type = DirectorReferenceType.values.firstWhere(
      (t) => t.name == typeStr,
      orElse: () => DirectorReferenceType.character,
    );
    return DirectorReference(
      id: json['id'] as String? ?? 'ref_0',
      originalImageBytes:
          imageBytes ?? base64Decode(json['originalImageBytes'] as String),
      processedBase64: '', // Re-derived on load via ReferenceImageProcessor
      type: type,
      strength: (json['strength'] as num?)?.toDouble() ?? 0.6,
      fidelity: (json['fidelity'] as num?)?.toDouble() ?? 0.5,
      preferSameOutfit: json['preferSameOutfit'] as bool?,
      enabled: json['enabled'] as bool? ?? true,
    );
  }
}

/// DTO: the 5 parallel lists ready for API injection.
class DirectorRefPayload {
  final List<String> images;
  final List<Map<String, dynamic>> descriptions;
  final List<double> strengths;
  final List<double> secondaryStrengths;
  final List<double> infoExtracted;

  DirectorRefPayload({
    required this.images,
    required this.descriptions,
    required this.strengths,
    required this.secondaryStrengths,
    required this.infoExtracted,
  });
}
