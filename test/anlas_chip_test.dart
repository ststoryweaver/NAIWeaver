import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/models/nai_model.dart';
import 'package:naiweaver/core/services/preferences_service.dart';
import 'package:naiweaver/core/theme/theme_notifier.dart';
import 'package:naiweaver/features/generation/widgets/anlas_chip.dart';
import 'package:naiweaver/l10n/app_localizations.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

Future<void> _pump(
  WidgetTester tester, {
  required double percent,
  double purchased = 0,
  bool negative = false,
  bool isV5 = true,
  double width = 1280,
}) async {
  tester.view.physicalSize = Size(width, 800);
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
        home: Scaffold(
          appBar: AppBar(
            toolbarHeight: 48,
            actions: [
              AnlasChip(
                anlas: 9842,
                subscription: NaiSubscription(
                  tier: 3,
                  active: true,
                  anlas: 9842,
                  usage: NaiUsage(
                    percent: percent,
                    isNegative: negative,
                    secondsPerPercent: 7888,
                    purchasedPercent: purchased,
                  ),
                ),
                isV5: isV5,
                onRefresh: () {},
              ),
            ],
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

String _tooltip(WidgetTester tester) =>
    tester.widget<Tooltip>(find.byType(Tooltip)).message!;

void main() {
  testWidgets('no purchased usage: just the regular percent', (tester) async {
    await _pump(tester, percent: 82);
    expect(find.text('82%'), findsOneWidget);
    expect(find.textContaining('+'), findsNothing);
    expect(_tooltip(tester), isNot(contains('Purchased')));
  });

  testWidgets('purchased usage shows next to an empty allowance, no warning', (
    tester,
  ) async {
    await _pump(tester, percent: 12, negative: true, purchased: 50);
    expect(find.text('0% +50%'), findsOneWidget);
    expect(find.byIcon(Icons.battery_alert), findsNothing);
    expect(_tooltip(tester), contains('Purchased extra: 50.0% (~865 images)'));
    expect(_tooltip(tester), contains('When both are empty'));
  });

  testWidgets('phone stacks the two and fits the toolbar', (tester) async {
    await _pump(tester, percent: 100, purchased: 400, width: 360);
    expect(find.text('100%'), findsOneWidget);
    expect(find.text('+400%'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(tester.getSize(find.byType(InkWell)).height, lessThan(48));
  });

  testWidgets('nothing left warns; V4.5 hides the battery', (tester) async {
    await _pump(tester, percent: 0);
    expect(find.byIcon(Icons.battery_alert), findsOneWidget);
    await _pump(tester, percent: 0, isV5: false);
    expect(find.text('0%'), findsNothing);
  });
}
