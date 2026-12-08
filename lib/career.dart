import 'races.dart';

const careerTiers = [
  RaceTier.g3,
  RaceTier.g2,
  RaceTier.g1,
  RaceTier.tripleCrown,
];
const walkingMilestones = [
  10000,
  50000,
  75000,
  100000,
  250000,
  500000,
  750000,
  1000000,
];

int milestoneHalfSteps(int steps, {required bool active}) =>
    active ? steps * 2 : steps;

bool earnsCareerTrophy(RaceTier tier, Iterable<int> placements) =>
    careerTiers.contains(tier) &&
    placements.length == tier.courses.length &&
    placements.every((place) => place == 1);
