import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// A [TextField] for text that lives somewhere else (a notifier, a setting).
///
/// It keeps one controller across rebuilds, so the cursor, undo history and a
/// half-finished IME word survive the parent rebuilding on every keystroke.
/// Making a [TextEditingController] inside a build method loses all three.
///
/// A [value] that changes from outside (another preset picked, a character
/// removed) replaces the text and starts a fresh undo history.
class ValueTextField extends StatefulWidget {
  final String value;
  final ValueChanged<String> onChanged;
  final TapRegionCallback? onTapOutside;
  final TextInputType? keyboardType;
  final List<TextInputFormatter>? inputFormatters;
  final TextStyle? style;
  final InputDecoration? decoration;

  const ValueTextField({
    super.key,
    required this.value,
    required this.onChanged,
    this.onTapOutside,
    this.keyboardType,
    this.inputFormatters,
    this.style,
    this.decoration,
  });

  @override
  State<ValueTextField> createState() => _ValueTextFieldState();
}

class _ValueTextFieldState extends State<ValueTextField> {
  late TextEditingController _controller = _newController();

  TextEditingController _newController() => TextEditingController.fromValue(
    TextEditingValue(
      text: widget.value,
      selection: TextSelection.collapsed(offset: widget.value.length),
    ),
  );

  @override
  void didUpdateWidget(ValueTextField oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Our own edits come back as a value that already matches the text.
    if (widget.value == oldWidget.value || widget.value == _controller.text) {
      return;
    }
    final old = _controller;
    _controller = _newController();
    // The field below still listens to the old one until it rebuilds.
    WidgetsBinding.instance.addPostFrameCallback((_) => old.dispose());
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return TextField(
      controller: _controller,
      onChanged: widget.onChanged,
      onTapOutside: widget.onTapOutside,
      keyboardType: widget.keyboardType,
      inputFormatters: widget.inputFormatters,
      style: widget.style,
      decoration: widget.decoration ?? const InputDecoration(),
    );
  }
}
