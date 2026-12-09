import 'dart:math';

import 'package:carrot_stride/garden.dart';
import 'package:carrot_stride/races.dart';
import 'package:carrot_stride/rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('walking finds count only new 5000-step crossings', () {
    expect(walkingFinds(4900, 4999, 0, Random(3)), isEmpty);
    final found = walkingFinds(4900, 15000, 0, Random(3));
    expect(found.values.fold(0, (total, count) => total + count), 3);
    expect(found.keys.every(lightSnackIngredients.contains), isTrue);
  });

  test(
    'light snack uses every other garden item and lasts longer for Oguri',
    () {
      const snack = Crop.ogurisLightSnack;
      expect(
        lightSnackIngredients,
        unorderedEquals(Crop.values.where((crop) => crop != snack)),
      );
      expect(snack.growTime, const Duration(hours: 2));
      expect(snack.trainingXpFor('haru-urara'), 3000);
      expect(snack.trainingXpFor('oguri-cap'), 4000);
    },
  );

  test('honey lasts twice as long for Tokai Teio', () {
    TrainingBonus after1200(String umaId) => walkingBonus(
      steps: 1200,
      active: true,
      bondSteps: 0,
      carrotQuarters: Crop.honey.trainingXpFor(umaId) * 4,
      remainder: 0,
    );

    expect(after1200(catalog.first.id).carrotQuarters, 0);
    final teio = after1200('tokai-teio');
    expect(teio.xpQuarters, 7200);
    expect(teio.carrotQuarters, 4800);
  });

  test('bond has five tiers and permanent XP caps at 15 percent', () {
    expect([0, ...bondTargets].map(bondLevel), [0, 1, 2, 3, 4, 5]);
    final result = walkingBonus(
      steps: 1000,
      active: true,
      bondSteps: bondTargets.last,
      carrotQuarters: 0,
      remainder: 0,
    );
    expect(result.xpQuarters, 4600);
    expect(result.bondSteps, bondTargets.last);
  });

  test('a carrot gives 50 percent on exactly the next 1000 base XP', () {
    final result = walkingBonus(
      steps: 1250,
      active: true,
      bondSteps: bondTargets.last,
      carrotQuarters: 4000,
      remainder: 0,
    );
    expect(result.xpQuarters, 7750);
    expect(result.carrotQuarters, 0);
  });

  test('crossing a bond milestone gives identical XP across sync batches', () {
    final combined = walkingBonus(
      steps: 4000,
      active: true,
      bondSteps: 5800,
      carrotQuarters: 3250,
      remainder: 0,
    );
    final first = walkingBonus(
      steps: 333,
      active: true,
      bondSteps: 5800,
      carrotQuarters: 3250,
      remainder: 0,
    );
    final next = walkingBonus(
      steps: 3667,
      active: true,
      bondSteps: first.bondSteps,
      carrotQuarters: first.carrotQuarters,
      remainder: first.remainder,
    );
    expect(first.xpQuarters + next.xpQuarters, combined.xpQuarters);
    expect(next.remainder, combined.remainder);
    expect(next.bondSteps, 9800);
  });

  test('bench gains half XP and keeps its earned bond bonus', () {
    final result = walkingBonus(
      steps: 1000,
      active: false,
      bondSteps: bondTargets.first,
      carrotQuarters: 0,
      remainder: 0,
    );
    expect(result.xpQuarters, 2040);
    expect(result.bondSteps, bondTargets.first + 500);
  });

  test(
    'bench bond keeps half steps across syncs and applies newly earned XP bonuses',
    () {
      final first = walkingBonus(
        steps: 1,
        active: false,
        bondSteps: bondTargets.first - 1,
        carrotQuarters: 0,
        remainder: 0,
      );
      expect(first.bondSteps, bondTargets.first - 1);
      expect(first.bondHalfRemainder, 1);
      final next = walkingBonus(
        steps: 51,
        active: false,
        bondSteps: first.bondSteps,
        bondHalfRemainder: first.bondHalfRemainder,
        carrotQuarters: 0,
        remainder: first.remainder,
      );
      final combined = walkingBonus(
        steps: 52,
        active: false,
        bondSteps: bondTargets.first - 1,
        carrotQuarters: 0,
        remainder: 0,
      );
      expect(next.bondSteps, bondTargets.first + 25);
      expect(next.bondHalfRemainder, 0);
      expect(first.xpQuarters + next.xpQuarters, 106);
      expect(first.xpQuarters + next.xpQuarters, combined.xpQuarters);
      expect(next.remainder, combined.remainder);
    },
  );

  test('shared food keeps favorite bonuses and preserves longer boosts', () {
    expect(Crop.honey.sharedBoostQuarters('haru-urara', 0), 4800);
    expect(Crop.honey.sharedBoostQuarters('tokai-teio', 0), 9600);
    expect(Crop.honey.sharedBoostQuarters('mejiro-mcqueen', 6000), 6000);
  });

  test(
    'daily food improves race performance without permanently raising stats',
    () {
      final uma = catalog.first;
      final baseline = runRace(RaceTier.preOp, uma, uma.base, Random(42));
      final apple = runRace(
        RaceTier.preOp,
        uma,
        uma.base,
        Random(42),
        foodPercent: Crop.apple.racePercent,
      );
      final mint = runRace(
        RaceTier.preOp,
        uma,
        uma.base,
        Random(42),
        foodPercent: Crop.mint.racePercent,
      );
      double resultTime(RaceResult result) =>
          result.heats.single.finish.singleWhere((lane) => lane.player).time;
      expect(resultTime(mint), lessThan(resultTime(apple)));
      expect(resultTime(apple), lessThan(resultTime(baseline)));
      expect(uma.base, [72, 58, 52, 48, 61]);
      expect(mint.rewards, baseline.rewards);
    },
  );
}
