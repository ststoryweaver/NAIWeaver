import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/services/preferences_service.dart';
import 'package:naiweaver/core/theme/theme_notifier.dart';
import 'package:naiweaver/core/widgets/resizable_sidebar.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const preset = 500.0;
  late ThemeNotifier theme;

  Future<ThemeNotifier> freshNotifier() async => ThemeNotifier(
      PreferencesService(
          await SharedPreferences.getInstance(), const FlutterSecureStorage()));

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    theme = await freshNotifier();
  });

  Future<void> pump(WidgetTester tester, {double window = 1400}) async {
    tester.view.physicalSize = Size(window, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(ChangeNotifierProvider.value(
      value: theme,
      child: MaterialApp(
        home: Builder(builder: (context) {
          final theme = context.watch<ThemeNotifier>();
          return ResizableSidebar(
            width: theme.sidebarCustomWidth ?? preset,
            onResized: theme.setSidebarCustomWidth,
            onReset: () => theme.setSidebarCustomWidth(null),
            sidebar: const SizedBox.expand(key: Key('sidebar')),
            content: const SizedBox.expand(key: Key('content')),
          );
        }),
      ),
    ));
  }

  Size sidebar(WidgetTester tester) =>
      tester.getSize(find.byKey(const Key('sidebar')));

  Offset edge(WidgetTester tester) => Offset(sidebar(tester).width + 2, 400);

  testWidgets('dragging the edge resizes live and is saved at the end',
      (tester) async {
    await pump(tester);
    expect(sidebar(tester), const Size(preset, 800));

    final drag = await tester.startGesture(edge(tester));
    await drag.moveBy(const Offset(40, 0));
    await drag.moveBy(const Offset(60, 0));
    await tester.pump();
    final live = sidebar(tester).width;
    expect(live, greaterThan(preset));
    expect(tester.getSize(find.byKey(const Key('content'))).width, 1400 - live);
    expect(theme.sidebarCustomWidth, isNull);

    await drag.up();
    await tester.pumpAndSettle();
    expect(sidebar(tester).width, live);
    expect((await freshNotifier()).sidebarCustomWidth, live);
  });

  testWidgets('stays within limits, also when the window gets smaller',
      (tester) async {
    await pump(tester);
    await tester.dragFrom(edge(tester), const Offset(-900, 0));
    await tester.pumpAndSettle();
    expect(sidebar(tester).width, ResizableSidebar.minWidth);

    await tester.dragFrom(edge(tester), const Offset(2000, 0));
    await tester.pumpAndSettle();
    expect(sidebar(tester).width, 1400 * ResizableSidebar.maxFraction);

    // Limited on screen only: the chosen width is back with the window.
    await pump(tester, window: 1200);
    expect(sidebar(tester).width, 1200 * ResizableSidebar.maxFraction);
    await pump(tester);
    expect(sidebar(tester).width, 1400 * ResizableSidebar.maxFraction);
  });

  testWidgets('a double-click or picking a preset drops the dragged width',
      (tester) async {
    await pump(tester);
    Future<void> widen() async {
      await tester.dragFrom(edge(tester), const Offset(100, 0));
      await tester.pumpAndSettle();
      expect(theme.sidebarCustomWidth, isNotNull);
    }

    await widen();
    await tester.tapAt(edge(tester));
    await tester.pump(const Duration(milliseconds: 100));
    await tester.tapAt(edge(tester));
    await tester.pumpAndSettle();
    expect(sidebar(tester).width, preset);

    await widen();
    await theme.setSidebarWidthMode('compact');
    expect(theme.sidebarCustomWidth, isNull);
    expect((await freshNotifier()).sidebarCustomWidth, isNull);
  });
}
