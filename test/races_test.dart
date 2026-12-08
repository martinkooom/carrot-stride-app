import 'dart:math';

import 'package:carrot_stride/races.dart';
import 'package:carrot_stride/rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Haru Urara can win Pre-OP and earns its direct stat reward', () {
    final uma = catalog.first;
    final result = runRace(RaceTier.preOp, uma, uma.base, Random(42));
    expect(result.heats.single.place, 1);
    expect(result.rewards, {'spd': 1});
  });

  test('the starting stats earn no reward for losing G1', () {
    final uma = catalog.first;
    final result = runRace(RaceTier.g1, uma, uma.base, Random(42));
    expect(result.heats.single.place, 4);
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
        'spd': 3,
        'sta': 3,
        'pwr': 2,
        'guts': 2,
        'wit': 2,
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
