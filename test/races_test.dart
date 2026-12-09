import 'dart:math';

import 'package:carrot_stride/races.dart';
import 'package:carrot_stride/rules.dart';
import 'package:carrot_stride/skills.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test(
    'daily tiers rotate each distance with a stable preview and three distinct Crown heats',
    () {
      for (final tier in RaceTier.values) {
        final leadDistances = <RaceDistance>{};
        for (var offset = 0; offset < 4; offset++) {
          final day = DateTime(2026, 12, 9 + offset);
          final uma = catalog.first;
          final result = runRace(tier, uma, uma.base, Random(42), day: day);
          expect(result.heats.length, tier.courses.length);
          final preview = tier.coursesOn(day.add(const Duration(hours: 10)));
          expect(
            result.heats.map((heat) => heat.course.meters),
            preview.map((course) => course.meters),
          );
          final distances = <RaceDistance>{};
          for (final heat in result.heats) {
            final distance = RaceDistance.forMeters(heat.course.meters);
            distances.add(distance);
            expect(heat.course.weights, distance.weights);
            final rivals = heat.finish
                .where((lane) => !lane.player)
                .map((lane) => lane.name)
                .toSet();
            expect(rivals.length, 5);
            expect(
              rivals
                  .intersection(raceRivalNames(heat.course.meters).toSet())
                  .length,
              2,
            );
            expect(rivals.contains(uma.name), isFalse);
          }
          expect(distances.length, result.heats.length);
          leadDistances.add(
            RaceDistance.forMeters(result.heats.first.course.meters),
          );
        }
        expect(leadDistances, RaceDistance.values.toSet());
      }
    },
  );
  test('daily rivals change between entries and exclude retired Umas', () {
    final first = dailyRivals(1200, catalog.first, Random(1));
    final second = dailyRivals(1200, catalog.first, Random(2));
    expect(first, isNot(second));
    expect([...first, ...second], isNot(contains('Deep Impact')));
  });
  test('race coach targets a trainable weakness weighted by the course', () {
    final uma = catalog.first;
    const sprint = RaceCourse('Sprint', 1200, 100, [5, 1, 2, 1, 1]);
    const long = RaceCourse('Long', 3000, 100, [1, 5, 1, 2, 1]);
    expect(
      raceCoachingTip(sprint, uma, [40, 35, 80, 80, 80]),
      contains('Sprint training'),
    );
    expect(
      raceCoachingTip(long, uma, [40, 35, 80, 80, 80]),
      contains('Long training'),
    );
    expect(
      raceCoachingTip(long, uma, [40, uma.statCap, 80, 80, 80]),
      isNot(contains('STA')),
    );
  });

  test(
    'every Uma has a named skill and Bond 1 unlocks matching race skills',
    () {
      final names = [for (final uma in catalog) umaSkills[uma.id]!.name];
      expect(names.toSet().length, catalog.length);
      final turbo = umaById('twin-turbo');
      final locked = runRace(RaceTier.preOp, turbo, turbo.base, Random(42));
      final sprint = runRace(
        RaceTier.preOp,
        turbo,
        turbo.base,
        Random(42),
        bond: 1,
      );
      final mile = runRace(RaceTier.g3, turbo, turbo.base, Random(42), bond: 1);
      expect(locked.heats.single.skill, isNull);
      expect(sprint.heats.single.skill?.name, 'Twin Kick');
      expect(mile.heats.single.skill, isNull);
      double playerTime(RaceResult result) =>
          result.heats.single.finish.singleWhere((lane) => lane.player).time;
      expect(playerTime(sprint), lessThan(playerTime(locked)));
    },
  );

  test('Haru Urara can win Pre-OP and earns its direct stat reward', () {
    final uma = catalog.first;
    final result = runRace(RaceTier.preOp, uma, uma.base, Random(42));
    expect(result.heats.single.place, 1);
    expect(result.rewards, {'spd': 3});
  });

  test('the starting stats earn no reward for losing G1', () {
    final uma = catalog.first;
    final result = runRace(RaceTier.g1, uma, uma.base, Random(42));
    expect(result.heats.single.place, 6);
    expect(result.rewards, isEmpty);
  });

  test(
    'all three Triple Crown heats must be won to earn the series reward',
    () {
      final uma = catalog.first;
      final weak = runRace(RaceTier.tripleCrown, uma, uma.base, Random(42));
      expect(weak.heats.length, 3);
      expect(weak.rewards, isEmpty);
      final strong = runRace(
        RaceTier.tripleCrown,
        uma,
        List.filled(5, 500),
        Random(42),
      );
      expect(strong.heats.map((heat) => heat.place), [1, 1, 1]);
      expect(strong.rewards, {
        'spd': 6,
        'sta': 6,
        'pwr': 4,
        'guts': 4,
        'wit': 4,
      });
    },
  );

  test('race rewards respect the stat cap', () {
    final uma = catalog.first;
    final result = runRace(RaceTier.tripleCrown, uma, [
      600,
      599,
      600,
      600,
      600,
    ], Random(42));
    expect(result.rewards, {'sta': 1});
  });
}
