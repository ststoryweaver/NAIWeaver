import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/services/kv_store_io.dart' show pendingWrites;

/// Runs out the timers of the app under test and waits for the saves they
/// start. Call it last in a widget test whose folder is deleted afterwards.
///
/// Such a save goes on only while the test pumps, one step each time. Left
/// halfway it keeps its file open for good, and Windows does not delete the
/// folder of an open file.
Future<void> finishSaves(WidgetTester tester) async {
  Future<void> step() async {
    await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)));
    await tester.pump(const Duration(milliseconds: 100));
  }

  await tester.pump(const Duration(seconds: 30));
  // A save queues behind the one before it, so it is not listed as a pending
  // write until a few steps after its timer.
  for (var i = 0; i < 4; i++) {
    await step();
  }
  for (var i = 0; i < 500 && pendingWrites.isNotEmpty; i++) {
    await step();
  }
  expect(pendingWrites, isEmpty, reason: 'a save never finished');
}
