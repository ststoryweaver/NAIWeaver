/// The Guest Prompt Tags for one request: tags the user wants added to every
/// image prompt while Guest Mode is on. They nudge the model and guarantee
/// nothing.
///
/// Every image request goes through this one helper (txt2img, img2img /
/// inpaint, Enhance, Cascade beats, tag previews). It is applied to the text
/// that is sent, never to a prompt box, preset or beat, and before the style
/// prefix, which the service puts in front.
///
/// Not used by Director Tools (fixed image operations, whose only text is a
/// color or mood hint) or Text Gen (image tags would end up in the prose).
class GuestPromptTags {
  final String positive;
  final String negative;

  const GuestPromptTags({this.positive = '', this.negative = ''});

  /// Guest Mode is off, or nothing is set: every prompt passes unchanged.
  static const none = GuestPromptTags();

  bool get isEmpty => positive.isEmpty && negative.isEmpty;

  String applyToPrompt(String prompt) =>
      positive.isEmpty || _hasAll(prompt, positive)
          ? prompt
          : '$positive, $prompt';

  String applyToNegative(String prompt) {
    if (negative.isEmpty || _hasAll(prompt, negative)) return prompt;
    return prompt.isEmpty ? negative : '$negative, $prompt';
  }

  /// Whether [prompt] already holds [tags] as whole tags, in order. An image
  /// made in Guest Mode brings them back when its prompt is loaded.
  static bool _hasAll(String prompt, String tags) {
    final wanted = _split(tags);
    if (wanted.isEmpty) return false;
    final have = _split(prompt);
    for (var i = 0; i + wanted.length <= have.length; i++) {
      var same = true;
      for (var j = 0; j < wanted.length && same; j++) {
        same = have[i + j] == wanted[j];
      }
      if (same) return true;
    }
    return false;
  }

  static List<String> _split(String text) => [
        for (final tag in text.split(','))
          if (tag.trim().isNotEmpty) tag.trim().toLowerCase(),
      ];
}
