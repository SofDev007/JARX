import 'package:Bloomee/screens/widgets/christmas/shake_tip_preview.dart';
import 'package:Bloomee/screens/widgets/christmas/shake_tip.dart';
import 'package:Bloomee/screens/widgets/snowfall.dart';
import 'package:Bloomee/services/db/db_provider.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final width in [320.0, 412.0, 800.0]) {
    testWidgets(
        'shake tip stays 10 pixels below the card on every frame at $width',
        (tester) async {
      await tester.binding.setSurfaceSize(Size(width, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final link = LayerLink();
      addTearDown(() => ShakeTip.stage.value = 0);
      await tester.pumpWidget(MaterialApp(
          home: Scaffold(
              body: Stack(children: [
        SingleChildScrollView(
            child: Column(children: [
          const SizedBox(height: 80),
          CompositedTransformTarget(
              link: link,
              child: const SizedBox(height: 150, width: double.infinity)),
          const SizedBox(height: 1300),
        ])),
        ShakeTipLayer(link: link),
      ]))));
      ShakeTip.stage.value = 1;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      final bubble = find
          .ancestor(
              of: find.text(shakeTips[1]!.$1),
              matching: find.byType(CustomPaint))
          .first;
      final tops = <double>[];
      for (var i = 0; i < 120; i++) {
        await tester.pump(const Duration(milliseconds: 16));
        tops.add(tester.getTopLeft(bubble).dy);
      }
      expect(tops.toSet(), {240.0});
      expect(tester.getTopLeft(bubble).dx, 16);
      final scroll = tester.state<ScrollableState>(find.byType(Scrollable));
      for (final offset in [20.0, 63.5, 120.0, 0.0]) {
        scroll.position.jumpTo(offset);
        await tester.pump();
        expect(tester.getTopLeft(bubble).dy, 240 - offset);
      }
      ShakeTip.stage.value = 2;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 600));
      expect(find.text(shakeTips[2]!.$1), findsOneWidget);
      await tester.tap(find.byIcon(Icons.close_rounded));
      await tester.pumpAndSettle();
      expect(ShakeTip.stage.value, 0);
      expect(find.byIcon(Icons.close_rounded), findsNothing);
      ShakeTip.stage.value = 1;
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 7999));
      expect(ShakeTip.stage.value, 1);
      await tester.pump(const Duration(milliseconds: 1));
      await tester.pumpAndSettle();
      expect(ShakeTip.stage.value, 0);
      expect(find.byIcon(Icons.close_rounded), findsNothing);
    });
  }

  testWidgets('developer can replay both tips without changing Home',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    // Simulate a completed first storm without opening a real account database.
    DBProvider.db = Future.error(StateError('Test storage unavailable'));
    await ShakeTip.offer();
    expect(ShakeTip.stage.value, 1);
    ShakeTip.single();
    expect(ShakeTip.stage.value, 2);
    DBProvider.db = Future.error(StateError('Test storage unavailable'));
    ShakeTip.stormDone();
    await tester.pump();
    expect(ShakeTip.stage.value, 0);
    await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: ReplayShakeTipButton())));
    await tester.tap(find.text('Replay Shake Tip'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text(shakeTips[1]!.$1), findsOneWidget);
    await tester.tap(find.text('Simulate one shake'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text(shakeTips[2]!.$1), findsOneWidget);
    await tester.tap(find.text('Replay'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text(shakeTips[1]!.$1), findsOneWidget);
    expect(ShakeTip.stage.value, 0);
    await tester.pageBack();
    await tester.pumpAndSettle();
    ShakeTip.single();
    expect(ShakeTip.stage.value, 0);
    expect(find.text('Replay Shake Tip'), findsOneWidget);
  });
}
