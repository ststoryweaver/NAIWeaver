import 'dart:convert';
import 'package:flutter/foundation.dart';
import '../../../core/services/preferences_service.dart';
import '../models/nai_character.dart';
import '../models/character_preset.dart';

/// Manages character/interaction CRUD and character presets.
class CharacterManager {
  final PreferencesService _prefs;

  CharacterManager({required PreferencesService prefs}) : _prefs = prefs;

  /// Character cap of the V4.5 models. V5 accepts 32 — callers pass the
  /// active model's `maxCharacters` (see `NaiModel`) via [addCharacter].
  static const int maxCharacters = 6;

  /// Add a new character. Returns updated characters list, or null if at
  /// [maxCharacters] capacity.
  List<NaiCharacter>? addCharacter(List<NaiCharacter> current,
      {String name = '',
      String prompt = '',
      String uc = '',
      int maxCharacters = CharacterManager.maxCharacters}) {
    if (current.length >= maxCharacters) return null;
    return List<NaiCharacter>.from(current)
      ..add(NaiCharacter(
        name: name,
        prompt: prompt,
        uc: uc,
        center: NaiCoordinate(x: 0.5, y: 0.5),
      ));
  }

  /// Update a character at [index]. Returns updated list, or null if index invalid.
  List<NaiCharacter>? updateCharacter(
      List<NaiCharacter> current, int index, NaiCharacter character) {
    if (index < 0 || index >= current.length) return null;
    final updated = List<NaiCharacter>.from(current);
    updated[index] = character;
    return updated;
  }

  /// Remove character at [index]. Returns updated characters and interactions,
  /// or null if index invalid.
  ({List<NaiCharacter> characters, List<NaiInteraction> interactions})?
      removeCharacter(
    List<NaiCharacter> characters,
    List<NaiInteraction> interactions,
    int index,
  ) {
    if (index < 0 || index >= characters.length) return null;

    // Update characters
    final updatedChars = List<NaiCharacter>.from(characters)..removeAt(index);

    // Cleanup interactions: remove the index from lists, decrement higher indices
    final updatedInteractions = interactions
        .map((i) {
          var sources =
              i.sourceCharacterIndices.where((s) => s != index).toList();
          var targets =
              i.targetCharacterIndices.where((t) => t != index).toList();
          sources = sources.map((s) => s > index ? s - 1 : s).toList();
          targets = targets.map((t) => t > index ? t - 1 : t).toList();
          return i.copyWith(
              sourceCharacterIndices: sources,
              targetCharacterIndices: targets);
        })
        .where((i) {
          if (i.type == InteractionType.mutual) {
            return i.sourceCharacterIndices.isNotEmpty;
          }
          return i.sourceCharacterIndices.isNotEmpty &&
              i.targetCharacterIndices.isNotEmpty;
        })
        .toList();

    return (characters: updatedChars, interactions: updatedInteractions);
  }

  /// Add an interaction, or put it in place of [replacing], the one the user
  /// opened. Returns updated interactions list.
  ///
  /// Links may share an action name, so [replacing] is found by identity: if
  /// the list changed meanwhile, the same positions could be other characters.
  /// An edit whose original is gone is kept as a new link. A link that already
  /// exists (see [_sameLink]) is never stored twice.
  List<NaiInteraction> updateInteraction(
    List<NaiInteraction> current,
    NaiInteraction interaction, {
    NaiInteraction? replacing,
  }) {
    final updated = List<NaiInteraction>.from(current);
    final index = updated.indexWhere((i) => identical(i, replacing));

    if (interaction.actionName.isEmpty) {
      if (index >= 0) updated.removeAt(index);
      return updated;
    }

    // The sheet also saves when it is closed without a change. That must not
    // touch other links, or bring back one that is gone.
    if (replacing != null && _sameLink(interaction, replacing)) {
      // Rewrites an old split mutual pair if the user re-picked the direction.
      if (index >= 0) updated[index] = interaction;
      return updated;
    }

    final duplicate = updated.indexWhere(
        (i) => !identical(i, replacing) && _sameLink(i, interaction));
    if (index >= 0) {
      updated[index] = interaction;
      if (duplicate >= 0) updated.removeAt(duplicate);
    } else if (duplicate >= 0) {
      updated[duplicate] = interaction;
    } else {
      updated.add(interaction);
    }
    return updated;
  }

  /// Remove exactly this interaction, found by identity like in
  /// [updateInteraction]. Returns updated interactions list.
  List<NaiInteraction> removeInteraction(
      List<NaiInteraction> current, NaiInteraction interaction) {
    return current.where((i) => !identical(i, interaction)).toList();
  }

  /// Same action, type and characters. A to B is not B to A, but a mutual
  /// link has no order, and old saves split its pair over both lists.
  static bool _sameLink(NaiInteraction a, NaiInteraction b) {
    if (a.actionName != b.actionName || a.type != b.type) return false;
    if (a.type == InteractionType.mutual) {
      return setEquals(
        {...a.sourceCharacterIndices, ...a.targetCharacterIndices},
        {...b.sourceCharacterIndices, ...b.targetCharacterIndices},
      );
    }
    return setEquals(a.sourceCharacterIndices.toSet(),
            b.sourceCharacterIndices.toSet()) &&
        setEquals(a.targetCharacterIndices.toSet(),
            b.targetCharacterIndices.toSet());
  }

  /// Apply a character preset to a character at [charIndex].
  /// Returns updated character list, or null if index invalid.
  List<NaiCharacter>? applyCharacterPreset(
      List<NaiCharacter> current, int charIndex, CharacterPreset preset) {
    if (charIndex < 0 || charIndex >= current.length) return null;
    final updated = List<NaiCharacter>.from(current);
    updated[charIndex] = updated[charIndex].copyWith(
      name: preset.name,
      prompt: preset.prompt,
      uc: preset.uc,
    );
    return updated;
  }

  // — Character Presets persistence —

  List<CharacterPreset> loadPresets() {
    final raw = _prefs.characterPresets;
    if (raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List;
      return list
          .map((e) => CharacterPreset.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      debugPrint('CharacterManager.loadPresets: $e');
      return [];
    }
  }

  Future<bool> persistPresets(List<CharacterPreset> presets) async {
    final json =
        jsonEncode(presets.map((p) => p.toJson()).toList());
    return _prefs.setCharacterPresets(json);
  }
}
