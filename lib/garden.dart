import 'dart:math';

enum Crop {
  carrot(
    'Carrots',
    Duration(hours: 6),
    '+50% XP for the next 1,000 base XP',
    0,
  ),
  apple(
    'Apples',
    Duration(hours: 12),
    '+10% stats for one daily or friend race',
    10,
  ),
  mint('Mint Candy', Duration(hours: 18), '+30% stats for one daily race', 30);

  const Crop(this.label, this.growTime, this.effect, this.racePercent);
  final String label, effect;
  final Duration growTime;
  final int racePercent;
}

const carrotBaseXp = 1000;
const bondTargets = [6000, 18000, 40000, 75000, 120000];
const bondXpPercent = [0, 2, 5, 8, 11, 15];

int bondLevel(int steps) =>
    bondTargets.where((target) => steps >= target).length;

typedef TrainingBonus = ({
  int xpQuarters,
  int remainder,
  int bondSteps,
  int carrotQuarters,
});

TrainingBonus walkingBonus({
  required int steps,
  required bool active,
  required int bondSteps,
  required int carrotQuarters,
  required int remainder,
}) {
  final rate = active ? 4 : 1;
  var left = steps;
  var scaledXp = remainder;
  var nextBond = bondSteps;
  var carrotLeft = carrotQuarters;
  while (left > 0) {
    final level = bondLevel(nextBond);
    final interval = active && level < bondTargets.length
        ? min(left, bondTargets[level] - nextBond)
        : left;
    final base = interval * rate;
    final carrot = min(base, carrotLeft);
    scaledXp += base * (100 + bondXpPercent[level]) + carrot * 50;
    carrotLeft -= carrot;
    if (active) nextBond = min(bondTargets.last, nextBond + interval);
    left -= interval;
  }
  return (
    xpQuarters: scaledXp ~/ 100,
    remainder: scaledXp % 100,
    bondSteps: nextBond,
    carrotQuarters: carrotLeft,
  );
}
