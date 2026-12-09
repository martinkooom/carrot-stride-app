import 'races.dart';
import 'skills.dart';

const starterCupCourses = [
  RaceCourse('Orchard Dash', 1200, 68, [5, 1, 2, 1, 1]),
  RaceCourse('Meadow Mile', 1600, 77, [3, 2, 3, 1, 1]),
  RaceCourse('Ridgeline Run', 3000, 90, [1, 4, 1, 2, 2]),
];
const starterCupRivals = ['Lord Kanaloa', 'Songline', 'Justin Palace'];
const _cupCourses = [
  ...starterCupCourses,
  RaceCourse('Paddock Circuit', 2200, 84, [2, 3, 2, 2, 1]),
];

List<RaceCourse> starterCupCoursesFor(RaceDistance excluded) =>
    _cupCourses
        .where((course) => RaceDistance.forMeters(course.meters) != excluded)
        .toList()
      ..sort((first, second) => first.meters.compareTo(second.meters));

int cupCourseRecordKey(RaceCourse course) => _cupCourses.indexOf(course);

typedef CupStanding = ({String name, int points, bool player});
typedef CupLeg = ({String umaId, RaceHeat heat, int? previousMs, int bestMs});
typedef CupSummary = ({List<CupStanding> standings, bool won, int score});
typedef CupResult = ({List<CupLeg> legs, CupSummary summary, int bestScore});

String cupDistanceLabel(RaceCourse course) =>
    RaceDistance.forMeters(course.meters).title;

CupSummary scoreCup(List<RaceHeat> heats) {
  final scores = <(String, bool), int>{};
  for (final heat in heats) {
    for (final (index, lane) in heat.finish.indexed) {
      final runner = lane.player ? ('Your team', true) : (lane.name, false);
      scores.update(
        runner,
        (score) => score + heat.finish.length - index,
        ifAbsent: () => heat.finish.length - index,
      );
    }
  }
  final standings =
      [
        for (final entry in scores.entries)
          (name: entry.key.$1, points: entry.value, player: entry.key.$2),
      ]..sort((a, b) {
        final score = b.points.compareTo(a.points);
        return score == 0 ? a.name.compareTo(b.name) : score;
      });
  final score = scores[('Your team', true)]!;
  return (
    standings: standings,
    won: standings
        .where((entry) => !entry.player)
        .every((entry) => score > entry.points),
    score: score,
  );
}
