// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'career.dart';
import 'races.dart';
import 'stride_ui.dart';

class CareerScreen extends StatelessWidget {
  const CareerScreen({
    super.key,
    required this.name,
    required this.halfSteps,
    required this.trophies,
    this.cupBadge = false,
  });

  final String name;
  final int halfSteps;
  final Set<RaceTier> trophies;
  final bool cupBadge;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final completed = walkingMilestones
        .where((steps) => halfSteps >= steps * 2)
        .length;
    final stepLabel =
        strideNumber(halfSteps ~/ 2) + (halfSteps.isOdd ? '.5' : '');
    return Scaffold(
      appBar: AppBar(title: Text('$name career')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          StrideBanner(
            title: '$stepLabel steps',
            caption: 'Career walking total',
            icon: Icons.directions_walk,
            footer: Text(
              '$completed of ${walkingMilestones.length} milestones',
            ),
          ),
          const SizedBox(height: 16),
          Text('Trophies', style: theme.textTheme.titleLarge),
          const SizedBox(height: 8),
          if (cupBadge)
            const Card(
              child: ListTile(
                leading: StrideIcon(
                  Icons.military_tech_outlined,
                  color: strideAmber,
                ),
                title: Text('Starter Cup Champion'),
                subtitle: Text('Won a team cup'),
              ),
            ),
          Card(
            child: Column(
              children: [
                for (final (index, tier) in careerTiers.indexed) ...[
                  if (index > 0)
                    const Divider(height: 1, indent: 16, endIndent: 16),
                  ListTile(
                    leading: StrideIcon(
                      trophies.contains(tier)
                          ? Icons.emoji_events
                          : Icons.emoji_events_outlined,
                      color: trophies.contains(tier)
                          ? strideAmber
                          : strideMuted,
                    ),
                    title: Text(
                      tier == RaceTier.tripleCrown
                          ? 'Triple Crown'
                          : tier.label,
                    ),
                    subtitle: Text(
                      trophies.contains(tier)
                          ? 'Earned'
                          : tier == RaceTier.tripleCrown
                          ? 'Win all three heats'
                          : 'Win a ${tier.label} race',
                    ),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text('Walking milestones', style: theme.textTheme.titleLarge),
          const Text(
            'Active Umas earn 1 step. Each bench Uma earns ½ step.',
            style: TextStyle(color: strideMuted),
          ),
          const SizedBox(height: 8),
          Card(
            child: Column(
              children: [
                for (final (index, steps) in walkingMilestones.indexed) ...[
                  if (index > 0)
                    const Divider(height: 1, indent: 16, endIndent: 16),
                  ListTile(
                    leading: StrideIcon(
                      halfSteps >= steps * 2
                          ? Icons.check_circle_outline
                          : Icons.flag_outlined,
                      color: halfSteps >= steps * 2 ? strideMint : strideMuted,
                    ),
                    title: Text('${strideNumber(steps)} steps'),
                    subtitle: Text(
                      halfSteps >= steps * 2
                          ? 'Reached'
                          : '$stepLabel / ${strideNumber(steps)}',
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
