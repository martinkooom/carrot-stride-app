// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:carrot_stride/garden.dart';
import 'package:carrot_stride/aptitudes.dart';
import 'package:carrot_stride/garden_screen.dart';
import 'package:carrot_stride/race_screen.dart';
import 'package:carrot_stride/races.dart';
import 'package:carrot_stride/stride_ui.dart';

Widget phone(Widget content) => MaterialApp(
  theme: strideTheme(),
  home: MediaQuery(
    data: const MediaQueryData(textScaler: TextScaler.linear(1.25)),
    child: Scaffold(
      body: ListView(padding: const EdgeInsets.all(16), children: [content]),
    ),
  ),
);

void main() {
  testWidgets('dashboard banner fits a long name on a narrow phone', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      phone(
        const StrideBanner(
          title: 'Matikanetannhauser',
          caption: 'Active Uma',
          illustrated: true,
          footer: Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              StridePill('Level 105'),
              StridePill('Bond 5 / 5', icon: Icons.favorite_border),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Matikanetannhauser'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('garden status and harvest fit large text on a narrow phone', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    GardenPlant? harvested;
    await tester.pumpWidget(
      phone(
        GardenPanel(
          stock: const {Crop.carrot: 2},
          plants: const [
            (crop: Crop.carrot, readyMs: 1, slot: 1),
            (crop: Crop.carrot, readyMs: 2, slot: 2),
          ],
          teamBoosts: const {'haru-urara': 0},
          busy: false,
          onPlant: (_, _) {},
          onFeed: (_) {},
          onHarvest: (plant) => harvested = plant,
        ),
      ),
    );
    expect(find.text('2 ready to harvest'), findsOneWidget);
    expect(find.text('2 of 4 planting slots used'), findsOneWidget);
    await tester.tap(find.text('Harvest').first);
    expect(harvested?.crop, Crop.carrot);
    expect(harvested?.slot, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('race entries still work with large text on a narrow phone', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 780));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    RaceTier? selected;
    await tester.pumpWidget(
      phone(
        RaceMenu(
          umaName: 'Matikanetannhauser',
          aptitudes: aptitudeGrades('matikanetannhauser'),
          power: 800,
          attempts: const [],
          busy: false,
          food: Crop.mint,
          foodStock: const {Crop.apple: 1, Crop.mint: 1, Crop.blueberries: 1},
          onFood: (_) {},
          day: DateTime(2026, 12, 9),
          onEnter: (tier) => selected = tier,
        ),
      ),
    );
    final button = find.text('Enter race').first;
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
    await tester.tap(button);
    expect(selected, RaceTier.preOp);
    final series = find.text('Enter series');
    await tester.ensureVisible(series);
    await tester.pumpAndSettle();
    expect(find.textContaining('Spring Crown'), findsOneWidget);
    expect(find.textContaining('Derby Crown'), findsOneWidget);
    expect(find.textContaining('Autumn Crown'), findsOneWidget);
    await tester.tap(series);
    expect(selected, RaceTier.tripleCrown);
    expect(tester.takeException(), isNull);
  });
}
