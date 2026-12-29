import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:naiweaver/core/models/nai_model.dart';
import 'package:naiweaver/features/generation/providers/generation_notifier.dart';
import 'package:naiweaver/features/tools/enhance/providers/enhance_notifier.dart';
import 'package:naiweaver/features/tools/enhance/widgets/enhance_editor.dart';
import 'package:provider/provider.dart';

import 'guest/support.dart';

/// Enhance on Opus: free while there is V5 usage, a price once it is gone,
/// like the badge on the main screen.
void main() {
  const v5 = [NaiModel.v5Full, NaiModel.v5Curated, NaiModel.v5FullMedium];

  Uint8List image([int side = 512]) =>
      Uint8List.fromList(img.encodePng(img.Image(width: side, height: side)));

  NaiSubscription account({
    int tier = 3,
    double percent = 0,
    bool negative = false,
    double purchased = 0,
  }) => NaiSubscription(
    tier: tier,
    active: true,
    anlas: 1000,
    usage: NaiUsage(
      percent: percent,
      isNegative: negative,
      secondsPerPercent: 60,
      purchasedPercent: purchased,
    ),
  );
  const unknownUsage = NaiSubscription(tier: 3, active: true, anlas: 1000);

  Future<EnhanceNotifier> enhance(NaiModel model, {int side = 512}) async {
    final notifier = EnhanceNotifier()..updateModel(model);
    await notifier.setSourceImage(image(side));
    return notifier;
  }

  int? cost(EnhanceNotifier n, NaiSubscription? s) =>
      n.estimateCostFor(s)?.totalAnlas;

  for (final model in v5) {
    test('${model.name}: follows the usage that is left', () async {
      final n = await enhance(model);
      expect(cost(n, account(percent: 40)), 0);
      expect(cost(n, account(purchased: 10)), 0);
      final charged = cost(n, account())!;
      expect(charged, greaterThan(0));
      expect(cost(n, account(percent: 3, negative: true)), charged);
      // The same as without Opus.
      expect(cost(n, account(tier: 2, percent: 40)), charged);
      // Not known: never a promise, and never a failure.
      expect(n.estimateCostFor(null), isNull);
      expect(cost(n, unknownUsage), 0);
    });
  }

  test('V4.5 stays free on Opus, and is charged below it', () async {
    final n = await enhance(NaiModel.v45Full);
    expect(cost(n, account()), 0);
    expect(cost(n, unknownUsage), 0);
    expect(cost(n, account(tier: 2)), greaterThan(0));
  });

  test('over-size and Max stay charged with usage left', () async {
    final big = await enhance(NaiModel.v5Full, side: 1088);
    expect(cost(big, account(percent: 90)), greaterThan(0));
    final max = await enhance(NaiModel.v5Full);
    max.setMaxEnhance(true);
    expect(cost(max, account(percent: 90)), greaterThan(0));
  });

  testWidgets('the shown cost follows the usage', (tester) async {
    final app = GuestApp(GuestApp.tempDir(), await GuestApp.newPrefs());
    await app.start(tester, home: const EnhanceEditor());
    app.enhance.updateModel(NaiModel.v5Full);
    await tester.runAsync(() => app.enhance.setSourceImage(image()));
    final gen = app.page.read<GenerationNotifier>();
    Finder price() => find.textContaining('ANLAS');

    Future<void> show(NaiSubscription s) async {
      app.service.subscription = s;
      await gen.fetchAnlas();
      await app.settle(tester);
    }

    await show(account(percent: 40));
    expect(price(), findsNothing);
    await show(account());
    expect(price(), findsOneWidget);
    await show(account(purchased: 5));
    expect(price(), findsNothing);
    await app.close(tester);
  });
}
