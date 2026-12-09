import 'dart:math';

import 'aptitudes.dart';
import 'rules.dart';
import 'skills.dart';

const dailyRaceLimit = 3;

enum RaceTier {
  preOp(
    'Pre-OP',
    'Easy',
    280,
    [3, 0, 0, 0, 0],
    [
      RaceCourse('Opening Sprint', 1200, 52, [5, 1, 2, 1, 1]),
    ],
  ),
  g3(
    'G3',
    'Medium',
    440,
    [1, 4, 0, 0, 0],
    [
      RaceCourse('Meadow Stakes', 1600, 86, [3, 2, 3, 1, 1]),
    ],
  ),
  g2(
    'G2',
    'Hard',
    660,
    [0, 2, 6, 0, 0],
    [
      RaceCourse('Ridgeline Cup', 2000, 130, [2, 3, 3, 1, 1]),
    ],
  ),
  g1(
    'G1',
    'Very hard',
    1000,
    [0, 0, 2, 9, 0],
    [
      RaceCourse('Summit Grand Prix', 2400, 198, [2, 3, 1, 3, 1]),
    ],
  ),
  tripleCrown(
    'Custom · Triple Crown',
    'Very, very hard',
    1500,
    [6, 6, 4, 4, 4],
    [
      RaceCourse('Spring Crown', 1600, 280, [4, 1, 2, 1, 2]),
      RaceCourse('Derby Crown', 2400, 300, [2, 3, 2, 1, 2]),
      RaceCourse('Autumn Crown', 3000, 320, [1, 4, 1, 2, 2]),
    ],
  );

  const RaceTier(
    this.label,
    this.difficulty,
    this.recommendedPower,
    this.reward,
    this.courses,
  );
  final String label, difficulty;
  final int recommendedPower;
  final List<int> reward;
  final List<RaceCourse> courses;

  List<RaceCourse> coursesOn(DateTime day) {
    final dayNumber =
        DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch ~/
        Duration.millisecondsPerDay;
    return [
      for (final (heat, course) in courses.indexed)
        course.atDistance(
          RaceDistance.values[(dayNumber + index + heat) %
              RaceDistance.values.length],
          title: this == preOp ? 'Opening Stakes' : null,
        ),
    ];
  }
}

class RaceCourse {
  const RaceCourse(this.name, this.meters, this.rivalRating, this.weights);
  final String name;
  final int meters, rivalRating;
  final List<int> weights;

  RaceCourse atDistance(RaceDistance distance, {String? title}) => RaceCourse(
    title ?? name,
    distance.standardMeters,
    rivalRating,
    distance.weights,
  );
}

String raceDistanceNames(String? saved) => saved == null
    ? ''
    : saved
          .split(',')
          .map((name) => RaceDistance.values.byName(name).title)
          .join(' / ');

typedef RaceLane = ({String name, double time, bool player});
typedef RaceHeat = ({
  RaceCourse course,
  List<RaceLane> finish,
  int place,
  UmaSkill? skill,
  RaceAptitude? aptitude,
  String? coachingTip,
});
typedef RaceResult = ({
  RaceTier tier,
  Uma uma,
  List<RaceHeat> heats,
  Map<String, int> rewards,
});

String raceRewardLabel(Map<String, int> rewards) => rewards.entries
    .map((entry) => '+${entry.value} ${entry.key.toUpperCase()}')
    .join(' · ');

Map<String, int> advertisedReward(RaceTier tier) => {
  for (var i = 0; i < statKeys.length; i++)
    if (tier.reward[i] > 0) statKeys[i]: tier.reward[i],
};

RaceResult runRace(
  RaceTier tier,
  Uma uma,
  List<int> stats,
  Random random, {
  int foodPercent = 0,
  int bond = 0,
  List<AptitudeGrade>? aptitudes,
  DateTime? day,
}) {
  final heats = [
    for (final course in day == null ? tier.courses : tier.coursesOn(day))
      runRaceHeat(
        course,
        uma,
        stats,
        random,
        foodPercent: foodPercent,
        bond: bond,
        aptitudes: aptitudes,
        rivalNames: dailyRivals(course.meters, uma, random),
      ),
  ];

  final rewards = <String, int>{};
  if (heats.every((heat) => heat.place == 1)) {
    for (var i = 0; i < statKeys.length; i++) {
      final amount = min(tier.reward[i], max(0, uma.statCap - stats[i]));
      if (amount > 0) rewards[statKeys[i]] = amount;
    }
  }
  return (tier: tier, uma: uma, heats: heats, rewards: rewards);
}

RaceHeat runRaceHeat(
  RaceCourse course,
  Uma uma,
  List<int> stats,
  Random random, {
  int foodPercent = 0,
  int bond = 0,
  List<AptitudeGrade>? aptitudes,
  List<String>? rivalNames,
}) {
  final skill = bond >= skillBondLevel ? umaSkills[uma.id] : null;
  final aptitude = aptitudes == null
      ? null
      : RaceAptitude.forCourse(aptitudes, course.meters);
  final appliedSkill = skill != null && skill.appliesTo(course.meters)
      ? skill
      : null;
  final weighted = [
    for (var i = 0; i < statKeys.length; i++) stats[i] * course.weights[i],
  ];
  final skillBonus = appliedSkill == null
      ? 0
      : weighted[appliedSkill.stat] * appliedSkill.percent / 100;
  final ability =
      ((power(weighted) + skillBonus) / power(course.weights)) *
      (1 + foodPercent / 100) *
      (aptitude?.factor ?? 1);
  double time(double rating) {
    final pace = 10 + sqrt(max(1, rating)) * 0.62;
    return course.meters / pace;
  }

  final names = rivalNames ?? raceRivalNames(course.meters);
  final lanes = <RaceLane>[
    (
      name: uma.name,
      time: time(ability * (0.90 + random.nextDouble() * 0.20)),
      player: true,
    ),
    for (final (index, name) in names.indexed)
      (
        name: name,
        time: time(
          course.rivalRating *
              _rivalFactors[index % _rivalFactors.length] *
              (0.92 + random.nextDouble() * 0.16),
        ),
        player: false,
      ),
  ]..sort((a, b) => a.time.compareTo(b.time));

  final place = lanes.indexWhere((lane) => lane.player) + 1;
  return (
    course: course,
    finish: lanes,
    place: place,
    skill: appliedSkill,
    aptitude: aptitude,
    coachingTip: place == 1 ? null : raceCoachingTip(course, uma, stats),
  );
}

const _rivalFactors = [0.93, 1.0, 1.05, 0.86, 0.9];

List<String> dailyRivals(int meters, Uma runner, Random random) {
  final roster = [
    for (final uma in catalog)
      if (!uma.retired && uma.id != runner.id) uma.name,
  ]..shuffle(random);
  final locals = [...raceRivalNames(meters)]..shuffle(random);
  return [...roster.take(3), ...locals.take(2)];
}

List<String> raceRivalNames(int meters) =>
    switch (RaceDistance.forMeters(meters)) {
      RaceDistance.sprint => const ['Big Arthur', 'Red Falx', 'Lord Kanaloa'],
      RaceDistance.mile => const ['Indy Champ', 'Songline', 'Gran Alegria'],
      RaceDistance.medium => const ['Loves Only You', 'Almond Eye', 'Equinox'],
      RaceDistance.long => const ['Silver Sonic', 'Deep Bond', 'Justin Palace'],
    };

String raceCoachingTip(RaceCourse course, Uma uma, List<int> stats) {
  int? target;
  var largestGap = -1;
  for (var i = 0; i < statKeys.length; i++) {
    if (stats[i] >= uma.statCap) continue;
    final gap = max(0, course.rivalRating - stats[i]) * course.weights[i];
    if (target == null ||
        gap > largestGap ||
        (gap == largestGap && course.weights[i] > course.weights[target])) {
      target = i;
      largestGap = gap;
    }
  }
  if (target == null) {
    return 'All training stats are capped. Try raising this distance grade or entering an Uma who suits the course.';
  }
  final stat = statKeys[target].toUpperCase();
  double growth(TrainingFocus focus) =>
      focus.weights[target!] * focus.points / focus.xp;
  final focus = TrainingFocus.values.reduce(
    (a, b) => growth(a) >= growth(b) ? a : b,
  );
  return 'Focus on $stat for the rematch. ${focus.label} training builds it fastest.';
}
