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

  test('Haru Urara starts at level 1 and earns eight points per 1000 XP', () {
    expect(starter.name, 'Haru Urara');
    final first = gainXp(starter, initial(), 4000);
    expect(first.row, {'level': 2, 'xp_quarters': 0, 'points': 8});
    expect(first.events.single.points, 8);
    expect(gainXp(starter, first.row, 4000).row['level'], 3);
  });

  test('bench XP preserves quarters and levels can exceed 100', () {
    final prior = {...initial(), 'level': 100, 'xp_quarters': 3999};
    final result = gainXp(starter, prior, 2);
    expect(result.row, {'level': 101, 'xp_quarters': 1, 'points': 8});
  });

  test('gates only pay on 25,000-step crossings', () {
    expect(gatesEarned(0, 24999), 0);
    expect(gatesEarned(24999, 25000), 1);
    expect(gatesEarned(25000, 75000), 2);
  });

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
