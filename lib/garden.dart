import 'dart:math';

enum Crop {
  carrot(
    'Carrots',
    Duration(hours: 6),
    '+50% XP for the next 1,000 base XP',
    trainingXp: 1000,
  ),
  apple(
    'Apples',
    Duration(hours: 12),
    '+10% stats for one daily or friend race',
    racePercent: 10,
  ),
  mint(
    'Mint Candy',
    Duration(hours: 18),
    '+30% stats for one daily race',
    racePercent: 30,
  ),
  carrotDrink(
    'Carrot Drink',
    Duration(hours: 10),
    '+50% XP for the next 1,600 base XP',
    trainingXp: 1600,
  ),
  honey(
    'Honey',
    Duration(hours: 12),
    '+50% XP for the next 1,200 base XP',
    trainingXp: 1200,
  ),
  strawberries(
    'Strawberries',
    Duration(hours: 8),
    '+15% stats for one daily race',
    racePercent: 15,
  ),
  blueberries(
    'Blueberries',
    Duration(hours: 14),
    '+22% stats for one daily race',
    racePercent: 22,
  ),
  ogurisLightSnack(
    'Oguri’s Light Snack',
    Duration(hours: 2),
    '+50% XP for the next 3,000 base XP',
    trainingXp: 3000,
  );

  const Crop(
    this.label,
    this.growTime,
    this.effect, {
    this.racePercent = 0,
    this.trainingXp = 0,
  });
  final String label, effect;
  final Duration growTime;
  final int racePercent, trainingXp;

  bool get isTrainingFood => trainingXp > 0;

  int trainingXpFor(String umaId) => switch ((this, umaId)) {
    (Crop.honey, 'tokai-teio') => 2400,
    (Crop.ogurisLightSnack, 'oguri-cap') => 4000,
    _ => trainingXp,
  };

  int sharedBoostQuarters(String umaId, int remaining) =>
      max(remaining, trainingXpFor(umaId) * 4);
}

const lightSnackIngredients = [
  Crop.carrot,
  Crop.apple,
  Crop.mint,
  Crop.carrotDrink,
  Crop.honey,
  Crop.strawberries,
  Crop.blueberries,
];

const bondTargets = [6000, 18000, 40000, 75000, 120000];
const gardenSlotCount = 4;
const walkingFindInterval = 5000;

Map<Crop, int> walkingFinds(int before, int after, int bias, Random random) {
  const favorites = [
    Crop.carrotDrink,
    Crop.apple,
    Crop.carrot,
    Crop.strawberries,
    Crop.blueberries,
  ];
  final pool = [...lightSnackIngredients, favorites[bias], favorites[bias]];
  final found = <Crop, int>{};
  final count = after ~/ walkingFindInterval - before ~/ walkingFindInterval;
  for (var i = 0; i < count; i++) {
    final crop = pool[random.nextInt(pool.length)];
    found.update(crop, (quantity) => quantity + 1, ifAbsent: () => 1);
  }
  return found;
}

typedef GardenPlant = ({Crop crop, int readyMs, int? slot});
const bondXpPercent = [0, 2, 5, 8, 11, 15];

int bondLevel(int steps) =>
    bondTargets.where((target) => steps >= target).length;

typedef TrainingBonus = ({
  int xpQuarters,
  int remainder,
  int bondSteps,
  int bondHalfRemainder,
  int carrotQuarters,
});

TrainingBonus walkingBonus({
  required int steps,
  required bool active,
  required int bondSteps,
  int bondHalfRemainder = 0,
  required int carrotQuarters,
  required int remainder,
}) {
  final rate = active ? 4 : 2;
  final bondRate = active ? 2 : 1;
  var left = steps;
  var scaledXp = remainder;
  var nextBond = bondSteps * 2 + bondHalfRemainder;
  var carrotLeft = carrotQuarters;
  while (left > 0) {
    final level = bondLevel(nextBond ~/ 2);
    final interval = level < bondTargets.length
        ? min(
            left,
            (bondTargets[level] * 2 - nextBond + bondRate - 1) ~/ bondRate,
          )
        : left;
    final base = interval * rate;
    final carrot = min(base, carrotLeft);
    scaledXp += base * (100 + bondXpPercent[level]) + carrot * 50;
    carrotLeft -= carrot;
    nextBond = min(bondTargets.last * 2, nextBond + interval * bondRate);
    left -= interval;
  }
  return (
    xpQuarters: scaledXp ~/ 100,
    remainder: scaledXp % 100,
    bondSteps: nextBond ~/ 2,
    bondHalfRemainder: nextBond % 2,
    carrotQuarters: carrotLeft,
  );
}
