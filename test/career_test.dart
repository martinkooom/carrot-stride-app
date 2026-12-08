import 'package:carrot_stride/career.dart';
import 'package:carrot_stride/races.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('active earns one step and each bench earns exactly half', () {
    expect(milestoneHalfSteps(1, active: true), 2);
    expect(milestoneHalfSteps(1, active: false), 1);
    expect(milestoneHalfSteps(35000, active: false), 35000);
    expect(walkingMilestones, [
      10000,
      50000,
      75000,
      100000,
      250000,
      500000,
      750000,
      1000000,
    ]);
  });
  test('trophies are granted for G3, G2, G1 and a full Triple Crown win', () {
    for (final tier in [RaceTier.g3, RaceTier.g2, RaceTier.g1]) {
      expect(earnsCareerTrophy(tier, [1]), isTrue);
      expect(earnsCareerTrophy(tier, [2]), isFalse);
    }
    expect(earnsCareerTrophy(RaceTier.preOp, [1]), isFalse);
    expect(earnsCareerTrophy(RaceTier.tripleCrown, [1, 1, 1]), isTrue);
    expect(earnsCareerTrophy(RaceTier.tripleCrown, [1, 1, 2]), isFalse);
    expect(earnsCareerTrophy(RaceTier.tripleCrown, [1]), isFalse);
  });
}
