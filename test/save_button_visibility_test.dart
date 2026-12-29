import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/widgets/quick_action_overlay.dart';

void main() {
  test('SAVE button visibility', () {
    for (final (isWeb, autoSave, imageSaved, canSave, shown) in [
      // Native: unsaved, not saved by itself, and something SAVE can do.
      (false, true, false, true, false),
      (false, true, true, true, false),
      (false, true, false, false, false),
      (false, false, false, true, true),
      (false, false, false, false, false),
      (false, false, true, true, false),
      // Web: auto-save makes no difference.
      (true, true, false, true, true),
      (true, false, false, true, true),
      (true, true, true, true, false),
      (true, false, true, true, false),
      (true, true, false, false, false),
      (true, false, false, false, false),
    ]) {
      expect(
        shouldShowSaveButton(
            isWeb: isWeb,
            autoSave: autoSave,
            imageSaved: imageSaved,
            canSave: canSave),
        shown,
        reason: 'web=$isWeb auto=$autoSave saved=$imageSaved can=$canSave',
      );
    }
  });
}
