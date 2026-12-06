/// Container format of an encoded image, identified from its magic bytes.
///
/// Saved references keep the bytes the user picked unchanged, but nothing
/// records which format they were in, so anything that writes them back out
/// (image export, pack/preset files, the on-disk library) sniffs the header
/// to pick the right extension and MIME type.
enum ImageFormat {
  png('png', 'image/png'),
  jpeg('jpg', 'image/jpeg'),
  webp('webp', 'image/webp'),
  gif('gif', 'image/gif'),
  bmp('bmp', 'image/bmp'),

  /// Unrecognised header. Written with a neutral `.bin` extension rather than
  /// claiming to be a PNG.
  unknown('bin', 'application/octet-stream');

  /// File extension without the dot.
  final String extension;
  final String mimeType;

  const ImageFormat(this.extension, this.mimeType);

  static ImageFormat detect(List<int> bytes) {
    bool startsWith(List<int> sig, [int offset = 0]) {
      if (bytes.length < offset + sig.length) return false;
      for (var i = 0; i < sig.length; i++) {
        if (bytes[offset + i] != sig[i]) return false;
      }
      return true;
    }

    if (startsWith(const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
      return ImageFormat.png;
    }
    if (startsWith(const [0xFF, 0xD8, 0xFF])) return ImageFormat.jpeg;
    // RIFF....WEBP
    if (startsWith(const [0x52, 0x49, 0x46, 0x46]) &&
        startsWith(const [0x57, 0x45, 0x42, 0x50], 8)) {
      return ImageFormat.webp;
    }
    if (startsWith(const [0x47, 0x49, 0x46, 0x38])) return ImageFormat.gif;
    if (startsWith(const [0x42, 0x4D])) return ImageFormat.bmp;
    return ImageFormat.unknown;
  }

  /// [baseName] with this format's extension appended.
  String fileName(String baseName) => '$baseName.$extension';
}

