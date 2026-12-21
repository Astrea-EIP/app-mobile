import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:astrea/core/theme/app_theme.dart';
import 'package:astrea/features/map/presentation/widgets/map_alert.dart';
import 'package:astrea/features/map/presentation/widgets/map_widgets.dart';

const String _collapseLabel = "Réduire l'alerte";

Future<void> _pump(
  WidgetTester tester,
  Widget child, {
  bool disableAnimations = false,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme,
      home: MediaQuery(
        data: MediaQueryData(disableAnimations: disableAnimations),
        child: Scaffold(body: SingleChildScrollView(child: child)),
      ),
    ),
  );
}

void main() {
  group('MapAlertPanel', () {
    for (final MapAlertType type in MapAlertType.values) {
      testWidgets('${type.name} shows its Figma content', (
        WidgetTester tester,
      ) async {
        await _pump(
          tester,
          MapAlertPanel(
            type: type,
            onCollapse: () {},
            onPrimary: () {},
            onSecondary: () {},
            onLink: () {},
          ),
        );

        expect(find.text(type.title), findsOneWidget);
        expect(find.text(type.message), findsOneWidget);
        expect(find.byIcon(type.icon), findsOneWidget);
        expect(find.text(type.primaryLabel), findsOneWidget);
        if (type.secondaryLabel != null) {
          expect(find.text(type.secondaryLabel!), findsOneWidget);
        }
        if (type.linkLabel != null) {
          expect(find.bySemanticsLabel(type.linkLabel!), findsOneWidget);
        }
        expect(find.bySemanticsLabel(_collapseLabel), findsOneWidget);
      });
    }

    testWidgets('runs the callback of each action', (
      WidgetTester tester,
    ) async {
      final List<String> calls = <String>[];
      const MapAlertType type = MapAlertType.noAccessibleRoute;

      await _pump(
        tester,
        MapAlertPanel(
          type: type,
          onCollapse: () => calls.add('collapse'),
          onPrimary: () => calls.add('primary'),
          onSecondary: () => calls.add('secondary'),
          onLink: () => calls.add('link'),
        ),
      );

      await tester.tap(find.text(type.primaryLabel));
      await tester.tap(find.text(type.secondaryLabel!));
      await tester.tap(find.bySemanticsLabel(type.linkLabel!));
      await tester.tap(find.bySemanticsLabel(_collapseLabel));

      expect(calls, <String>['primary', 'secondary', 'link', 'collapse']);
    });

    testWidgets('hides the optional actions without a callback', (
      WidgetTester tester,
    ) async {
      const MapAlertType type = MapAlertType.noAccessibleRoute;

      await _pump(
        tester,
        MapAlertPanel(type: type, onCollapse: () {}, onPrimary: () {}),
      );

      expect(find.text(type.primaryLabel), findsOneWidget);
      expect(find.text(type.secondaryLabel!), findsNothing);
      expect(find.bySemanticsLabel(type.linkLabel!), findsNothing);
    });

    testWidgets('is a live region announced to screen readers', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      const MapAlertType type = MapAlertType.offline;

      await _pump(
        tester,
        MapAlertPanel(type: type, onCollapse: () {}, onPrimary: () {}),
      );

      final SemanticsNode liveRegion = tester.getSemantics(
        find
            .ancestor(
              of: find.byType(GradientAccentCard),
              matching: find.byType(Semantics),
            )
            .first,
      );
      expect(
        liveRegion.getSemanticsData().flagsCollection.isLiveRegion,
        isTrue,
      );
      expect(
        tester.getSemantics(find.text(type.title)),
        isSemantics(label: type.title, isHeader: true),
      );
      handle.dispose();
    });

    testWidgets('reads title, text and actions before « Réduire »', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      const MapAlertType type = MapAlertType.noAccessibleRoute;

      await _pump(
        tester,
        MapAlertPanel(
          type: type,
          onCollapse: () {},
          onPrimary: () {},
          onSecondary: () {},
          onLink: () {},
        ),
      );

      final List<String> readLabels = tester.semantics
          .simulatedAccessibilityTraversal()
          .map((SemanticsNode node) => node.label)
          .where((String label) => label.isNotEmpty)
          .toList();
      expect(readLabels, <String>[
        type.title,
        type.message,
        type.primaryLabel,
        type.secondaryLabel!,
        type.linkLabel!,
        _collapseLabel,
      ]);
      handle.dispose();
    });

    testWidgets('outlines the panel and the collapse button at 3:1', (
      WidgetTester tester,
    ) async {
      await _pump(
        tester,
        MapAlertPanel(
          type: MapAlertType.offline,
          onCollapse: () {},
          onPrimary: () {},
        ),
      );

      final BoxDecoration card =
          tester
                  .widget<Container>(
                    find
                        .descendant(
                          of: find.byType(GradientAccentCard),
                          matching: find.byType(Container),
                        )
                        .first,
                  )
                  .decoration!
              as BoxDecoration;
      expect((card.border! as Border).top.color, AppColors.borderStrong);

      final Material collapse = tester.widget<Material>(
        find
            .descendant(
              of: find.bySemanticsLabel(_collapseLabel),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(
        (collapse.shape! as CircleBorder).side.color,
        AppColors.borderStrong,
      );
      expect(
        tester.getSize(find.bySemanticsLabel(_collapseLabel)),
        const Size.square(48),
      );
    });
  });

  group('MapAlertPill', () {
    testWidgets('is a button named after the alert', (
      WidgetTester tester,
    ) async {
      final SemanticsHandle handle = tester.ensureSemantics();
      bool expanded = false;
      const MapAlertType type = MapAlertType.offline;

      await _pump(
        tester,
        Center(
          child: MapAlertPill(type: type, onExpand: () => expanded = true),
        ),
      );

      expect(find.text(type.pillLabel), findsOneWidget);
      expect(type.pillSemanticsLabel, 'Hors ligne, toucher pour rouvrir');
      expect(
        tester.getSemantics(find.byType(MapAlertPill)),
        matchesSemantics(
          label: type.pillSemanticsLabel,
          isButton: true,
          hasTapAction: true,
        ),
      );
      expect(
        tester.getSize(find.byType(MapAlertPill)).height,
        greaterThanOrEqualTo(48),
      );

      final Material material = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(MapAlertPill),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(
        (material.shape! as StadiumBorder).side.color,
        AppColors.borderStrong,
      );

      await tester.tap(find.byType(MapAlertPill));
      expect(expanded, isTrue);
      handle.dispose();
    });
  });

  group('MapAlert', () {
    testWidgets('collapses into the pill and reopens the panel', (
      WidgetTester tester,
    ) async {
      const MapAlertType type = MapAlertType.noAccessibleRoute;

      await _pump(tester, MapAlert(type: type, onPrimary: () {}));

      expect(find.byType(MapAlertPanel), findsOneWidget);
      expect(find.byType(MapAlertPill), findsNothing);

      await tester.tap(find.bySemanticsLabel(_collapseLabel));
      await tester.pumpAndSettle();

      expect(find.byType(MapAlertPanel), findsNothing);
      expect(find.byType(MapAlertPill), findsOneWidget);
      expect(
        Focus.of(tester.element(find.text(type.pillLabel))).hasFocus,
        isTrue,
      );

      await tester.tap(find.byType(MapAlertPill));
      await tester.pumpAndSettle();

      expect(find.byType(MapAlertPanel), findsOneWidget);
      expect(find.byType(MapAlertPill), findsNothing);
      expect(Focus.of(tester.element(find.text(type.title))).hasFocus, isTrue);
    });

    testWidgets('can be reopened while the collapse is still animating', (
      WidgetTester tester,
    ) async {
      const MapAlertType type = MapAlertType.offline;

      await _pump(tester, MapAlert(type: type, onPrimary: () {}));

      await tester.tap(find.bySemanticsLabel(_collapseLabel));
      await tester.pump();
      await tester.tap(find.text(type.pillLabel), warnIfMissed: false);
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.byType(MapAlertPanel), findsOneWidget);
      expect(find.byType(MapAlertPill), findsNothing);
    });

    testWidgets('can start collapsed', (WidgetTester tester) async {
      await _pump(
        tester,
        MapAlert(
          type: MapAlertType.offline,
          onPrimary: () {},
          initiallyCollapsed: true,
        ),
      );

      expect(find.byType(MapAlertPill), findsOneWidget);
      expect(find.byType(MapAlertPanel), findsNothing);
    });

    testWidgets('switches without animation when animations are reduced', (
      WidgetTester tester,
    ) async {
      await _pump(
        tester,
        MapAlert(type: MapAlertType.offline, onPrimary: () {}),
        disableAnimations: true,
      );

      await tester.tap(find.bySemanticsLabel(_collapseLabel));
      await tester.pump();

      expect(find.byType(MapAlertPanel), findsNothing);
      expect(find.byType(MapAlertPill), findsOneWidget);
      expect(tester.hasRunningAnimations, isFalse);
    });
  });
}
