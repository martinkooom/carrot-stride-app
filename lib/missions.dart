import 'garden.dart';

enum DailyMission {
  walk3000('Walk 3,000 steps', 'steps', 3000, ingredient: Crop.carrot),
  walk6000('Walk 6,000 steps', 'steps', 6000, points: 3),
  walk10000(
    'Walk 10,000 steps',
    'steps',
    10000,
    points: 5,
    ingredient: Crop.honey,
  ),
  level2('Earn 2 Uma levels', 'levels', 2, ingredient: Crop.honey),
  level5('Earn 5 Uma levels', 'levels', 5, points: 4),
  race1('Enter a daily race', 'races', 1, ingredient: Crop.apple),
  race3('Enter 3 daily races', 'races', 3, ingredient: Crop.mint);

  const DailyMission(
    this.label,
    this.metric,
    this.goal, {
    this.points = 0,
    this.ingredient,
  });

  final String label, metric;
  final int goal, points;
  final Crop? ingredient;

  int progress(Map<String, Object?> day, int races) =>
      metric == 'races' ? races : day[metric] as int;

  String get reward => [
    if (points > 0) '+$points training stats for the active Uma',
    if (ingredient != null) '1 × ${ingredient!.label}',
  ].join(' · ');
}
