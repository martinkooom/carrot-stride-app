import 'dart:math';

import 'package:carrot_stride/races.dart';
import 'package:carrot_stride/rules.dart';
import 'package:carrot_stride/skills.dart';
import 'package:carrot_stride/team_cup.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('Grand Circuit uses four distances and requires all three Umas', () {
    final division = CupDivision.grand;
    final courses = division.courses(RaceDistance.sprint);
    expect(courses.map(cupDistanceLabel), ['Sprint', 'Mile', 'Medium', 'Long']);
    expect(division.maximumScore, 16);
    expect(
      division.accepts([
        ...starterTeam,
        starterTeam.first,
      ], starterTeam.toSet()),
      isTrue,
    );
    expect(
      division.accepts([
        starterTeam.first,
        starterTeam.first,
        ...starterTeam.take(2),
      ], starterTeam.toSet()),
      isFalse,
    );
  });
  test('Cup can include Medium without reusing the existing records', () {
    final distances = starterCupCoursesFor(RaceDistance.sprint);
    expect(distances.map(cupDistanceLabel), ['Mile', 'Medium', 'Long']);
    expect(distances.map(cupCourseRecordKey), [1, 3, 2]);
    expect(starterCupCoursesFor(RaceDistance.medium), starterCupCourses);
  });
  test('cup points combine three different Umas into one team score', () {
    final heats = [
      for (final (index, course) in starterCupCourses.indexed)
        runRaceHeat(
          course,
          umaById(starterTeam[index]),
          List.filled(5, 200),
          Random(index),
          rivalNames: starterCupRivals,
        ),
    ];
    expect(heats.map((heat) => heat.place), [1, 1, 1]);
    final result = scoreCup(heats);
    expect(result.standings.length, 4);
    expect(result.standings.first.player, isTrue);
    expect(result.score, 12);
    expect(result.won, isTrue);
  });

  test('a tied first place does not award the team badge', () {
    final base = runRaceHeat(
      starterCupCourses.first,
      catalog.first,
      catalog.first.base,
      Random(0),
    );
    RaceHeat heat(int place, {bool swapRivals = false}) {
      final runners = base.finish.where((lane) => !lane.player).toList();
      if (swapRivals) runners.insert(1, runners.removeAt(0));
      runners.insert(place - 1, base.finish.singleWhere((lane) => lane.player));
      return (
        course: base.course,
        finish: runners,
        place: place,
        skill: null,
        aptitude: null,
        coachingTip: null,
      );
    }

    final result = scoreCup([heat(1), heat(1), heat(4, swapRivals: true)]);
    expect(result.score, 9);
    expect(result.standings.take(2).map((standing) => standing.points), [9, 9]);
    expect(result.won, isFalse);
  });
}
