import 'rules.dart';

enum RaceDistance {
  sprint('Sprint', 'Sprints', [1000, 1200, 1400], [5, 1, 2, 1, 1]),
  mile('Mile', 'Mile races', [1500, 1600, 1800], [3, 2, 3, 1, 1]),
  medium('Medium', 'Medium races', [2000, 2200, 2400], [2, 3, 2, 2, 1]),
  long('Long', 'Long races', [2600, 2800, 3000], [1, 4, 1, 2, 2]);

  const RaceDistance(this.title, this.label, this.heatMeters, this.weights);
  final String title, label;
  final List<int> heatMeters, weights;
  int get standardMeters => heatMeters[1];

  static RaceDistance forMeters(int meters) => switch (meters) {
    <= 1400 => sprint,
    <= 1800 => mile,
    <= 2400 => medium,
    _ => long,
  };
}

class UmaSkill {
  const UmaSkill(this.name, this.stat, this.percent, [this.distance]);

  final String name;
  final int stat, percent;
  final RaceDistance? distance;

  bool appliesTo(int meters) =>
      distance == null || distance == RaceDistance.forMeters(meters);

  String get description =>
      '+$percent% ${statKeys[stat].toUpperCase()} in ${distance?.label.toLowerCase() ?? 'all daily races'}';
}

const skillBondLevel = 1;

const umaSkills = {
  'haru-urara': UmaSkill('Second Wind', 3, 10),
  'king-halo': UmaSkill('Royal Resolve', 2, 20, RaceDistance.mile),
  'sakura-bakushin-o': UmaSkill('Cherry Dash', 0, 20, RaceDistance.sprint),
  'rice-shower': UmaSkill('Midnight Stride', 1, 20, RaceDistance.long),
  'mejiro-mcqueen': UmaSkill('Silver Endurance', 1, 16, RaceDistance.medium),
  'tokai-teio': UmaSkill('Teio’s Comeback', 3, 18, RaceDistance.medium),
  'oguri-cap': UmaSkill('Full Plate Finish', 2, 12),
  'daiwa-scarlet': UmaSkill('Scarlet Lead', 0, 16, RaceDistance.mile),
  'vodka': UmaSkill('Last-Turn Grit', 3, 16, RaceDistance.mile),
  'gold-ship': UmaSkill('Wild Wake', 2, 20, RaceDistance.long),
  'symboli-rudolf': UmaSkill('Emperor’s Rhythm', 4, 12),
  'deep-impact': UmaSkill('Flight of the Hooves', 0, 18, RaceDistance.medium),
  'manhattan-cafe': UmaSkill('Night Pace', 1, 23, RaceDistance.long),
  'twin-turbo': UmaSkill('Twin Kick', 0, 23, RaceDistance.sprint),
  'fine-motion': UmaSkill('Poised Stride', 4, 18, RaceDistance.mile),
  'agnes-tachyon': UmaSkill('Pace Experiment', 4, 20, RaceDistance.medium),
  'pay-the-butler': UmaSkill('Masterful Timing', 4, 14),
  'still-in-love': UmaSkill('Heartfire Finish', 3, 20, RaceDistance.medium),
  'kitasan-black': UmaSkill('Festival Rhythm', 1, 26, RaceDistance.long),
  'grass-wonder': UmaSkill('Meadow Surge', 2, 20, RaceDistance.medium),
  'curren-chan': UmaSkill('Spotlight Sprint', 4, 22, RaceDistance.sprint),
  'fuji-kiseki': UmaSkill('Final Flourish', 0, 19, RaceDistance.mile),
  'gold-city': UmaSkill('Golden Hour', 2, 19, RaceDistance.sprint),
  'ines-fujin': UmaSkill('Tailwind Charge', 3, 19, RaceDistance.mile),
  'matikanetannhauser': UmaSkill('Steady Song', 1, 22, RaceDistance.medium),
};
