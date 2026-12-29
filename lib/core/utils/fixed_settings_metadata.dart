import '../models/nai_model.dart';

/// Metadata keys for the negatives a fixed-settings model (V5 Full Medium)
/// left out of the request. `uc` keeps recording what was really sent.
const String unsentNegativeKey = 'unsent_negative_prompt';
const String unsentCharacterNegativesKey = 'unsent_character_negatives';

/// Set when Guest Prompt Tags were added to what was sent. The prompt fields
/// record that text; `original_prompt` and `original_negative_prompt` hold the
/// user's own, which is what an import should bring back.
const String guestTagsKey = 'guest_prompt_tags';

/// The user's own text with the Guest Prompt Tags in front, as it stands in
/// the recorded prompt and negative between a style's text.
const String guestTaggedPromptKey = 'guest_tagged_prompt';
const String guestTaggedNegativeKey = 'guest_tagged_negative';

/// [recorded], the prompt or negative that was sent, without the Guest Prompt
/// Tags in it. A style's text stays.
String? withoutGuestTags(Object? recorded, Object? tagged, Object? own) {
  if (recorded is! String) return null;
  if (tagged is! String || own is! String) return recorded;
  // Requests are sent without backslashes.
  String sent(String text) => text.replaceAll('\\', '');
  return sent(tagged).isEmpty
      ? recorded
      : recorded.replaceFirst(sent(tagged), sent(own));
}

/// The negative prompt to put in a box when an image is taken into a tool.
String? importedNegative(Map<String, dynamic> settings, {String? source}) {
  final own = settings['original_negative_prompt'];
  if (settings[guestTagsKey] == true && own is String) return own;
  return withUserSettings(settings, source: source)['uc'] as String?;
}

/// Prepares an image's metadata for restoring settings from it.
///
/// On V5 Full Medium the steps, sampler and negatives in the record are
/// NovelAI's, not the user's. Importing them would leave 14 steps and the
/// Heavy preset in the editor once Effort is back on High, so they are taken
/// out, and the user's own negatives put back when the app recorded them.
/// [source] is the PNG `Source` text, the only mark of Medium on an image
/// saved from NovelAI's site. Metadata of any other model is returned as is.
Map<String, dynamic> withUserSettings(
  Map<String, dynamic> settings, {
  String? source,
}) {
  final id =
      settings['base_model'] ??
      settings['model'] ??
      settings['model_name'] ??
      (NaiModel.isMediumSource(source) ? NaiModel.v5FullMedium.id : null);
  final model = NaiModel.tryParse(id?.toString());
  if (model == null || model.caps.fixedSettings == null) return settings;

  final negative = settings[unsentNegativeKey]?.toString();
  final characterNegatives = settings[unsentCharacterNegativesKey];
  final v4Negative = settings['v4_negative_prompt'];
  final v4Caption = v4Negative is Map ? v4Negative['caption'] : null;
  final captions = v4Caption is Map ? v4Caption['char_captions'] : null;
  return {
    ...settings,
    'model': id.toString(),
    'uc': negative,
    'undesired_content': negative,
    if (v4Caption is Map)
      'v4_negative_prompt': <String, dynamic>{
        'caption': <String, dynamic>{
          ...v4Caption,
          'base_caption': negative ?? '',
          if (captions is List)
            'char_captions': [
              for (final (i, c) in captions.indexed)
                <String, dynamic>{
                  if (c is Map) ...c,
                  if (characterNegatives is List &&
                      i < characterNegatives.length)
                    'char_caption': characterNegatives[i].toString(),
                },
            ],
        },
      },
  }..removeWhere(
    (key, _) => const {'steps', 'sampler', 'cfg_rescale'}.contains(key),
  );
}
