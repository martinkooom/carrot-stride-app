import 'dart:math';
import 'package:carrot_stride/rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final starter = catalog.first;
  Map<String, Object> initial() => {
    ...starter.initialRow(),
    'level': 1,
    'xp_quarters': 0,
    'points': 0,
  };

  test('Haru Urara starts with Mile and gains eight stats per 1000 XP', () {
    expect(starter.name, 'Haru Urara');
    final first = gainXp(starter, initial(), 4000);
    expect(first.row['level'], 2);
    expect(first.row['xp_quarters'], 0);
    expect(power(first.events.single.gains.values), 8);
    expect(gainXp(starter, first.row, 4000).row['level'], 3);
  });

  test('bench XP preserves quarters and levels can exceed 100', () {
    final prior = {...initial(), 'level': 100, 'xp_quarters': 3999};
    final result = gainXp(starter, prior, 2);
    expect(result.row['level'], 101);
    expect(result.row['xp_quarters'], 1);
    expect(power(result.events.single.gains.values), 8);
  });

  test('focus changes wait for the in-progress level and carry excess XP', () {
    final old = {...initial(), 'xp_quarters': 3600, 'training_next': 'sprint'};
    final result = gainXp(starter, old, (100 + 600 + 25) * 4);
    expect(result.row['training_focus'], 'sprint');
    expect(result.row['training_next'], isNull);
    expect(result.row['level'], 3);
    expect(result.row['xp_quarters'], 100);
    expect(power(result.events.single.gains.values), 13);
  });

  test(
    'distance focuses match their growth weights and redirect capped stats',
    () {
      for (final focus in TrainingFocus.values) {
        final result = applyTraining(starter, initial(), focus, 100);
        expect([
          for (var i = 0; i < statKeys.length; i++)
            result[statKeys[i]]! - starter.base[i],
        ], focus.weights);
      }
      final capped = {...initial(), 'spd': starter.statCap};
      final result = gainXp(starter, {
        ...capped,
        'training_focus': 'sprint',
      }, 2400);
      expect(result.row['spd'], starter.statCap);
      expect(power(result.events.single.gains.values), 5);
    },
  );

  test('gates only pay on 10,000-step crossings', () {
    expect(gatesEarned(0, 9999), 0);
    expect(gatesEarned(9999, 10000), 1);
    expect(gatesEarned(10000, 30000), 2);
  });

  test(
    'starter recruiting skips owned Umas before returning to random gates',
    () {
      expect(nextStarterRecruit({'haru-urara'})?.id, 'tokai-teio');
      expect(
        nextStarterRecruit({'haru-urara', 'tokai-teio'})?.id,
        'mejiro-mcqueen',
      );
      expect(
        nextStarterRecruit({'haru-urara', 'mejiro-mcqueen'})?.id,
        'tokai-teio',
      );
      expect(nextStarterRecruit({'haru-urara', ...starterRecruits}), isNull);
    },
  );

  test('gate selects only from locked Umas', () {
    final locked = catalog.skip(1).toList();
    final random = Random(42);
    while (locked.isNotEmpty) {
      expect(locked.remove(chooseUnlock(locked, random)), isTrue);
    }
    expect(catalog.length, 25);
    expect(catalog.map((uma) => uma.id).toSet().length, catalog.length);
  });
}
