import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/models/nai_model.dart';
import 'package:naiweaver/core/services/preferences_service.dart';
import 'package:naiweaver/core/theme/theme_notifier.dart';
import 'package:naiweaver/features/generation/widgets/anlas_chip.dart';
import 'package:naiweaver/features/generation/widgets/effort_controls.dart';
import 'package:naiweaver/l10n/app_localizations.dart';
import 'package:naiweaver/l10n/app_localizations_en.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  double width = 360,
}) async {
  tester.view.physicalSize = Size(width, 700);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  SharedPreferences.setMockInitialValues({});
  final prefs = PreferencesService(
    await SharedPreferences.getInstance(),
    const FlutterSecureStorage(),
  );
  await tester.pumpWidget(
    ChangeNotifierProvider(
      create: (_) => ThemeNotifier(prefs),
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(body: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('switching effort picks the matching model', (tester) async {
    final semantics = tester.ensureSemantics();
    var model = NaiModel.v5Full;
    var changes = 0;
    await _pump(
      tester,
      StatefulBuilder(
        builder: (context, setState) => EffortSelector(
          model: model,
          onChanged: (m) => setState(() {
            model = m;
            changes++;
          }),
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    final medium = find.ancestor(
      of: find.text('MEDIUM'),
      matching: find.byType(InkWell),
    );
    expect(tester.getSize(medium).height, greaterThanOrEqualTo(40));

    await tester.tap(find.text('MEDIUM'));
    await tester.pumpAndSettle();
    expect(model, NaiModel.v5FullMedium);
    expect(
      tester.getSemantics(find.text('MEDIUM')),
      containsSemantics(isButton: true, isSelected: true),
    );
    await tester.tap(find.text('MEDIUM'));
    await tester.pumpAndSettle();
    expect(changes, 1, reason: 'the selected effort is not tapped again');

    await tester.tap(find.text('HIGH'));
    await tester.pumpAndSettle();
    expect(model, NaiModel.v5Full);
    semantics.dispose();
  });

  testWidgets('a locked setting shows the sent value and the user\'s own', (
    tester,
  ) async {
    await _pump(tester, const LockedSetting(value: '14', userValue: '26'));
    expect(find.text('14'), findsOneWidget);
    expect(find.text('Fixed on Medium. High uses your 26.'), findsOneWidget);
    expect(find.byIcon(Icons.lock_outline), findsOneWidget);
  });

  test('the usage tooltip gives no image counts on Medium', () {
    const usage = NaiUsage(
      percent: 50,
      isNegative: false,
      secondsPerPercent: 7888,
      purchasedPercent: 20,
    );
    final l = AppLocalizationsEn();
    expect(opusUsageTooltip(l, usage), contains('images'));
    final medium = opusUsageTooltip(l, usage, countImages: false);
    expect(medium, isNot(contains('images')));
    expect(medium, contains('50.0%'));
    expect(medium, contains('20.0%'));
  });
}
