import 'skills.dart';

enum Aptitude {
  turf('Turf'),
  sprint('Sprint'),
  mile('Mile'),
  medium('Medium'),
  long('Long');

  const Aptitude(this.label);
  final String label;
}

enum AptitudeGrade {
  g(.90),
  f(.93),
  e(.96),
  d(.98),
  c(1),
  b(1.03),
  a(1.06);

  const AptitudeGrade(this.factor);
  final double factor;
  String get label => name.toUpperCase();
}

// Turf, Sprint, Mile, Medium, Long.
const _startingGrades = {
  'haru-urara': 'DBCEE',
  'king-halo': 'BBBCD',
  'sakura-bakushin-o': 'BBCDF',
  'rice-shower': 'BECCB',
  'mejiro-mcqueen': 'AECBB',
  'tokai-teio': 'ADBBC',
  'oguri-cap': 'ACBBC',
  'daiwa-scarlet': 'ACBBD',
  'vodka': 'ACBCE',
  'gold-ship': 'AEDBB',
  'symboli-rudolf': 'ADBBB',
  'deep-impact': 'AECBB',
  'manhattan-cafe': 'BEDBB',
  'twin-turbo': 'BBCDG',
  'fine-motion': 'ACBBD',
  'agnes-tachyon': 'ADBBE',
  'pay-the-butler': 'BDCBC',
  'still-in-love': 'ADBBC',
  'kitasan-black': 'AEDBB',
  'grass-wonder': 'ACBBC',
  'curren-chan': 'BBCEF',
  'fuji-kiseki': 'BBBCD',
  'gold-city': 'BCBCE',
  'ines-fujin': 'BCBBD',
  'matikanetannhauser': 'BDCBB',
};

const aptitudeMilestones = [
  (level: 25, steps: 75000),
  (level: 50, steps: 150000),
  (level: 75, steps: 250000),
  (level: 100, steps: 375000),
];

List<AptitudeGrade> aptitudeGrades(String umaId, [String? saved]) => [
  for (final grade in (saved ?? _startingGrades[umaId]!).toLowerCase().split(
    '',
  ))
    AptitudeGrade.values.byName(grade),
];

int aptitudeMarksEarned(int level, int halfSteps) => aptitudeMilestones
    .where((goal) => level >= goal.level && halfSteps >= goal.steps * 2)
    .length;

int aptitudeMarksAvailable(String umaId, Map<String, Object?> row) {
  final base = aptitudeGrades(umaId);
  final current = aptitudeGrades(umaId, row['aptitude_grades'] as String?);
  var spent = 0;
  for (var index = 0; index < base.length; index++) {
    spent += current[index].index - base[index].index;
  }
  return aptitudeMarksEarned(
        row['level'] as int,
        row['milestone_half_steps'] as int,
      ) -
      spent;
}

bool canRaiseAptitude(List<AptitudeGrade> grades, Aptitude aptitude) {
  final grade = grades[aptitude.index];
  if (grade == AptitudeGrade.a) return false;
  return aptitude == Aptitude.turf ||
      grade != AptitudeGrade.b ||
      !grades.skip(1).contains(AptitudeGrade.a);
}

class RaceAptitude {
  const RaceAptitude(this.turf, this.distance, this.grade);

  factory RaceAptitude.forCourse(List<AptitudeGrade> grades, int meters) {
    final distance = RaceDistance.forMeters(meters);
    return RaceAptitude(grades.first, distance, grades[distance.index + 1]);
  }

  final AptitudeGrade turf, grade;
  final RaceDistance distance;
  double get factor => (turf.factor + grade.factor) / 2;
}
