/// Compact `yyyyMMdd_HHmmssSSS` timestamp for ML / editor output filenames.
///
/// Used to be `HHmmss` only, so an Enhance / BG-removal / upscale saved at
/// the same time of day on a later day silently replaced the earlier file.
String generateTimestamp() {
  final n = DateTime.now();
  String two(int v) => v.toString().padLeft(2, '0');
  return '${n.year}${two(n.month)}${two(n.day)}_'
      '${two(n.hour)}${two(n.minute)}${two(n.second)}'
      '${n.millisecond.toString().padLeft(3, '0')}';
}
