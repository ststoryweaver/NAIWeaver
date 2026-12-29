import '../models/nai_character.dart';

/// What a request may use of the character list: the characters that are on,
/// and the interactions between them, pointing at their new positions.
///
/// Interactions refer to characters by index, so leaving a character out
/// without this would put `source#` / `target#` tags on the wrong one. The
/// stored lists are never changed: turning a character back on restores
/// everything. With every character on, the original lists are returned as
/// they are, which also makes it safe to apply twice.
class ActiveCharacters {
  final List<NaiCharacter> characters;
  final List<NaiInteraction> interactions;

  /// Characters exist, but every one of them is off.
  final bool allOff;

  const ActiveCharacters._(
    this.characters,
    this.interactions, {
    this.allOff = false,
  });

  factory ActiveCharacters.of(
    List<NaiCharacter> characters,
    List<NaiInteraction> interactions,
  ) {
    if (characters.every((c) => c.enabled)) {
      return ActiveCharacters._(characters, interactions);
    }
    final active = <NaiCharacter>[];
    final newIndex = <int, int>{};
    for (var i = 0; i < characters.length; i++) {
      if (!characters[i].enabled) continue;
      newIndex[i] = active.length;
      active.add(characters[i]);
    }
    List<int> remap(List<int> indices) => [
      for (final i in indices) ?newIndex[i],
    ];
    return ActiveCharacters._(active, [
      for (final interaction in interactions)
        if (isInteractionSent(interaction, characters))
          interaction.copyWith(
            sourceCharacterIndices: remap(interaction.sourceCharacterIndices),
            targetCharacterIndices: remap(interaction.targetCharacterIndices),
          ),
    ], allOff: active.isEmpty);
  }

  /// Character positions cannot apply when nobody is left to place. A caller's
  /// choice is otherwise kept.
  bool? useCoords(bool? requested) => allOff ? false : requested;
}

/// Whether [interaction] still has the characters it needs: someone on each
/// side of a source/target action, or two people in a mutual one. One saved
/// with fewer only needs those it was saved with.
bool isInteractionSent(
  NaiInteraction interaction,
  List<NaiCharacter> characters,
) {
  bool isOn(int i) => i >= 0 && i < characters.length && characters[i].enabled;
  final sources = interaction.sourceCharacterIndices;
  final targets = interaction.targetCharacterIndices;
  if (interaction.type == InteractionType.mutual) {
    // Old saves split a mutual pair over both lists.
    final people = {...sources, ...targets};
    final needed = people.length < 2 ? people.length : 2;
    return (sources.isEmpty || sources.any(isOn)) &&
        people.where(isOn).length >= needed;
  }
  return (sources.isEmpty || sources.any(isOn)) &&
      (targets.isEmpty || targets.any(isOn));
}
