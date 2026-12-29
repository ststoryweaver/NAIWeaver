import 'package:flutter/foundation.dart';
import '../../../core/models/nai_model.dart';
import '../../../core/services/preferences_service.dart';
import '../models/director_reference.dart';
import '../services/reference_image_processor.dart';

class DirectorRefNotifier extends ChangeNotifier {
  List<DirectorReference> _references = [];
  bool _isProcessing = false;
  int _idCounter = 0;

  /// Defaults for newly added references — initially 1.0 / 0.8 but updated
  /// whenever the user adjusts a reference, so subsequent additions inherit
  /// the last-applied values.
  double _defaultStrength = 1.0;
  double _defaultFidelity = 0.8;
  PreferencesService? _prefs;

  List<DirectorReference> get references => _references;
  bool get isProcessing => _isProcessing;
  double get defaultStrength => _defaultStrength;
  double get defaultFidelity => _defaultFidelity;

  /// Initialize last-applied defaults (typically called from PreferencesService
  /// at app startup).
  void setDefaults({double? strength, double? fidelity, PreferencesService? prefs}) {
    if (strength != null) _defaultStrength = strength;
    if (fidelity != null) _defaultFidelity = fidelity;
    if (prefs != null) _prefs = prefs;
  }

  /// Returns false when [imageBytes] could not be processed (nothing is added).
  Future<bool> addReference(
    Uint8List imageBytes, {
    DirectorReferenceType type = DirectorReferenceType.character,
  }) async {
    _isProcessing = true;
    notifyListeners();

    try {
      final (v45, v5) = await ReferenceImageProcessor.processBoth(imageBytes);
      final ref = DirectorReference(
        id: 'ref_${_idCounter++}',
        originalImageBytes: imageBytes,
        processedBase64: v45,
        processedV5Base64: v5,
        type: type,
        strength: _defaultStrength,
        fidelity: _defaultFidelity,
      );
      _references = List.from(_references)..add(ref);
      return true;
    } catch (e) {
      debugPrint('DirectorRefNotifier: Failed to process image: $e');
      return false;
    } finally {
      _isProcessing = false;
      notifyListeners();
    }
  }

  /// Adds a saved library reference with its stored settings (type,
  /// strength, fidelity, outfit preference). The last-applied defaults follow
  /// it, as if the user had set them by hand.
  Future<void> addSavedReference(DirectorReference saved) async {
    final before = _references.length;
    await addReference(saved.originalImageBytes);
    if (_references.length == before) return; // processing failed
    final id = _references.last.id;
    updateType(id, saved.type);
    updateStrength(id, saved.strength);
    updateFidelity(id, saved.fidelity);
    if (saved.preferSameOutfit != null) {
      updatePreferSameOutfit(id, saved.preferSameOutfit!);
    }
  }

  void removeReference(String id) {
    _references = _references.where((r) => r.id != id).toList();
    notifyListeners();
  }

  void updateType(String id, DirectorReferenceType type) {
    _references = _references.map((r) {
      // A new type starts from its own "Prefer same outfit" default.
      if (r.id == id) {
        return r.type == type
            ? r
            : r.copyWith(type: type, clearPreferSameOutfit: true);
      }
      return r;
    }).toList();
    notifyListeners();
  }

  void updatePreferSameOutfit(String id, bool prefer) {
    _references = _references.map((r) {
      if (r.id == id) return r.copyWith(preferSameOutfit: prefer);
      return r;
    }).toList();
    notifyListeners();
  }

  void updateStrength(String id, double strength) {
    _references = _references.map((r) {
      if (r.id == id) return r.copyWith(strength: strength);
      return r;
    }).toList();
    _defaultStrength = strength;
    _prefs?.setRefLastStrength(strength);
    notifyListeners();
  }

  void updateFidelity(String id, double fidelity) {
    _references = _references.map((r) {
      if (r.id == id) return r.copyWith(fidelity: fidelity);
      return r;
    }).toList();
    _defaultFidelity = fidelity;
    _prefs?.setRefLastFidelity(fidelity);
    notifyListeners();
  }

  /// Toggles whether a reference is included in generation. The processed
  /// image data is retained, so re-enabling does not re-process the image.
  void toggleEnabled(String id) {
    _references = _references.map((r) {
      if (r.id == id) return r.copyWith(enabled: !r.enabled);
      return r;
    }).toList();
    notifyListeners();
  }

  /// Replaces all references wholesale (used when applying a preset).
  /// Re-processes each reference to derive processedBase64 from originalImageBytes.
  Future<void> setReferences(List<DirectorReference> refs) async {
    _isProcessing = true;
    notifyListeners();

    try {
      final processed = <DirectorReference>[];
      for (final ref in refs) {
        if (ref.processedBase64.isNotEmpty &&
            ref.processedV5Base64.isNotEmpty) {
          processed.add(ref);
        } else {
          // One undecodable image must not drop the whole set: keep the
          // reference with whatever it already had.
          try {
            final (v45, v5) = await ReferenceImageProcessor.processBoth(
                ref.originalImageBytes);
            processed.add(
                ref.copyWith(processedBase64: v45, processedV5Base64: v5));
          } catch (e) {
            debugPrint('DirectorRefNotifier: Failed to process ${ref.id}: $e');
            processed.add(ref);
          }
        }
      }
      _references = processed;
      _idCounter = processed.length;
    } catch (e) {
      debugPrint('DirectorRefNotifier: Failed to set references: $e');
    } finally {
      _isProcessing = false;
      notifyListeners();
    }
  }

  void clearAll() {
    _references = [];
    notifyListeners();
  }

  /// True when at least one enabled reference would be sent to a model with
  /// [caps] (default: V4.5 shape). Cheap; used by UI gates.
  bool hasActiveFor([NaiCaps caps = NaiCaps.v45]) => _references.any((r) =>
      r.enabled && r.isSendable(v5: caps.preciseReferenceV5));

  /// Assembles the 5 parallel arrays for API injection, shaped for the model
  /// that will receive the request body ([caps], default V4.5).
  /// Returns null if no reference applies.
  ///
  /// V4.5: padded canvas image, plain captions (Outfit skipped), Fidelity →
  /// `secondary = 1 - fidelity`, Strength clamped to 1.
  /// V5: bucketed image, outfit-aware captions, `secondary = 0`, Strength up
  /// to 5.
  DirectorRefPayload? buildPayload([NaiCaps caps = NaiCaps.v45]) {
    final v5 = caps.preciseReferenceV5;
    final active =
        _references.where((r) => r.enabled && r.isSendable(v5: v5)).toList();
    if (active.isEmpty) return null;

    final images = <String>[];
    final descriptions = <Map<String, dynamic>>[];
    final strengths = <double>[];
    final secondaryStrengths = <double>[];
    final infoExtracted = <double>[];

    for (final ref in active) {
      final image = v5 ? ref.processedV5Base64 : ref.processedBase64;
      if (image.isEmpty) continue; // still processing
      images.add(image);
      descriptions.add({
        'caption': {
          'base_caption': ref.captionFor(v5: v5),
          'char_captions': [],
        },
        'legacy_uc': false,
      });
      strengths.add(ref.strength.clamp(0.0, caps.referenceStrengthMax));
      // V4.5 Fidelity inversion: API value = 1.0 - UI fidelity. V5 has no
      // Fidelity and the web client always sends 0.
      secondaryStrengths.add(v5 ? 0.0 : 1.0 - ref.fidelity);
      infoExtracted.add(1.0);
    }

    if (images.isEmpty) return null;
    return DirectorRefPayload(
      images: images,
      descriptions: descriptions,
      strengths: strengths,
      secondaryStrengths: secondaryStrengths,
      infoExtracted: infoExtracted,
    );
  }
}
