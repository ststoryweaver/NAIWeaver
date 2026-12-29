import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:image/image.dart' as img;
import '../../../../core/services/novel_ai_service.dart';
import '../models/augment_tool.dart';

/// A finished image with the source and tool it was made from.
typedef DirectorToolResult = ({
  Uint8List bytes,
  Uint8List sourceBytes,
  AugmentTool tool,
});

class DirectorToolsNotifier extends ChangeNotifier {
  NovelAIService? _service;

  /// Identifies the running job. Replacing or clearing the source moves it on,
  /// so a job that finishes later can tell the image it was for is gone.
  int _job = 0;

  Uint8List? _sourceImageBytes;
  int _sourceWidth = 0;
  int _sourceHeight = 0;
  AugmentTool _selectedTool = AugmentTool.bgRemoval;
  int _defry = 0;
  String _prompt = '';
  EmotionMood _selectedMood = EmotionMood.neutral;
  DirectorToolResult? _result;
  bool _isProcessing = false;
  String? _error;
  bool _errorMayBeCharged = false;

  Uint8List? get sourceImageBytes => _sourceImageBytes;
  int get sourceWidth => _sourceWidth;
  int get sourceHeight => _sourceHeight;
  AugmentTool get selectedTool => _selectedTool;
  int get defry => _defry;
  String get prompt => _prompt;
  EmotionMood get selectedMood => _selectedMood;
  DirectorToolResult? get result => _result;
  Uint8List? get resultBytes => _result?.bytes;
  bool get isProcessing => _isProcessing;
  String? get error => _error;

  /// The failed request may have been run and charged anyway.
  bool get errorMayBeCharged => _error != null && _errorMayBeCharged;
  bool get hasSource => _sourceImageBytes != null;
  bool get hasResult => _result != null;

  void updateService(NovelAIService? service) {
    _service = service;
  }

  Future<void> setSourceImage(Uint8List bytes) async {
    final decoded = await compute(_decodeImageDimensions, bytes);
    if (decoded == null) return;
    _job++;
    _isProcessing = false;
    _sourceImageBytes = bytes;
    _sourceWidth = decoded.$1;
    _sourceHeight = decoded.$2;
    _result = null;
    _error = null;
    notifyListeners();
  }

  void selectTool(AugmentTool tool) {
    _selectedTool = tool;
    _result = null;
    _error = null;
    notifyListeners();
  }

  void setDefry(int value) {
    _defry = value.clamp(0, 5);
    notifyListeners();
  }

  void setPrompt(String value) {
    _prompt = value;
  }

  void setMood(EmotionMood mood) {
    _selectedMood = mood;
    notifyListeners();
  }

  /// Runs the selected tool on the current source. The result is shown only if
  /// that source is still loaded when it arrives, but it is returned either
  /// way: it has been paid for, so the caller can still save it. Null when
  /// nothing was made.
  Future<DirectorToolResult?> process() async {
    final source = _sourceImageBytes;
    if (_service == null || source == null) return null;
    final job = ++_job;
    final tool = _selectedTool;
    _isProcessing = true;
    _error = null;
    _result = null;
    notifyListeners();

    try {
      final imageBase64 = base64Encode(source);

      String? promptToSend;
      if (tool.hasPrompt) {
        if (tool == AugmentTool.emotion) {
          promptToSend = '${_selectedMood.apiValue};;$_prompt';
        } else {
          promptToSend = _prompt;
        }
      }

      final bytes = await _service!.augmentImage(
        imageBase64: imageBase64,
        width: _sourceWidth,
        height: _sourceHeight,
        reqType: tool.apiValue,
        defry: tool.hasDefry ? _defry : null,
        prompt: promptToSend,
      );

      final result = (bytes: bytes, sourceBytes: source, tool: tool);
      if (job == _job) _result = result;
      return result;
    } on UnauthorizedException {
      if (job == _job) {
        _error = 'Authentication error: check API key';
        _errorMayBeCharged = false;
      }
    } catch (e) {
      if (job == _job) {
        _error = e.toString();
        _errorMayBeCharged = mayHaveBeenCharged(e);
      }
    } finally {
      if (job == _job) {
        _isProcessing = false;
        notifyListeners();
      }
    }
    return null;
  }

  @override
  void dispose() {
    _job++;
    super.dispose();
  }

  void clearResult() {
    _result = null;
    _error = null;
    notifyListeners();
  }

  void clear() {
    _job++;
    _sourceImageBytes = null;
    _sourceWidth = 0;
    _sourceHeight = 0;
    _result = null;
    _error = null;
    _isProcessing = false;
    _prompt = '';
    _defry = 0;
    _selectedMood = EmotionMood.neutral;
    _selectedTool = AugmentTool.bgRemoval;
    notifyListeners();
  }
}

(int, int)? _decodeImageDimensions(Uint8List bytes) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return null;
  return (decoded.width, decoded.height);
}
