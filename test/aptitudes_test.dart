import 'dart:math';

import 'package:carrot_stride/aptitudes.dart';
import 'package:carrot_stride/races.dart';
import 'package:carrot_stride/rules.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('each Uma has five starting grades and at most one A distance', () {
    for (final uma in catalog) {
      final grades = aptitudeGrades(uma.id);
      expect(grades.length, Aptitude.values.length);
      expect(
        grades.skip(1).where((grade) => grade == AptitudeGrade.a).length,
        lessThanOrEqualTo(1),
      );
    }
  });

  test('marks require both career steps and levels and upgrades cost one', () {
    expect(aptitudeMarksEarned(24, 150000), 0);
    expect(aptitudeMarksEarned(25, 149999), 0);
    expect(aptitudeMarksEarned(25, 150000), 1);
    expect(aptitudeMarksEarned(1000, 1000000), 4);
    expect(
      aptitudeMarksAvailable('haru-urara', {
        'level': 25,
        'milestone_half_steps': 150000,
        'aptitude_grades': 'dacee',
      }),
      0,
    );
  });

  test('an A distance blocks a second A and boosts the matching race', () {
    final grades = aptitudeGrades('king-halo', 'babcd');
    expect(canRaiseAptitude(grades, Aptitude.mile), isFalse);
    expect(canRaiseAptitude(grades, Aptitude.medium), isTrue);
    expect(canRaiseAptitude(grades, Aptitude.turf), isTrue);
    expect(
      RaceAptitude.forCourse(grades, 1200).factor,
      greaterThan(RaceAptitude.forCourse(grades, 1600).factor),
    );
  });

  test('raising Sprint improves the sprint time without changing Mile', () {
    final uma = catalog.first;
    final base = aptitudeGrades(uma.id);
    final improved = aptitudeGrades(uma.id, 'dacee');
    RaceHeat heat(RaceTier tier, List<AptitudeGrade> grades) => runRace(
      tier,
      uma,
      uma.base,
      Random(42),
      aptitudes: grades,
    ).heats.single;
    double playerTime(RaceHeat heat) =>
        heat.finish.singleWhere((lane) => lane.player).time;

    final sprint = heat(RaceTier.preOp, improved);
    expect(sprint.aptitude?.grade, AptitudeGrade.a);
    expect(
      playerTime(sprint),
      lessThan(playerTime(heat(RaceTier.preOp, base))),
    );
    expect(
      playerTime(heat(RaceTier.g3, improved)),
      playerTime(heat(RaceTier.g3, base)),
    );
  });
}
