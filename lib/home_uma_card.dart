// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'garden.dart';
import 'rules.dart';
import 'stride_ui.dart';

class HomeUmaCard extends StatelessWidget {
  const HomeUmaCard({
    super.key,
    required this.uma,
    required this.progress,
    required this.active,
    required this.onTraining,
  });

  final Uma uma;
  final Map<String, Object?> progress;
  final bool active;
  final VoidCallback onTraining;

  @override
  Widget build(BuildContext context) {
    final level = progress['level'] as int;
    final xp = (progress['xp_quarters'] as int) ~/ 4;
    final focus = TrainingFocus.fromRow(progress);
    final queued = progress['training_next'] as String?;
    final totalPower = power(statKeys.map((stat) => progress[stat] as int));
    return StrideBanner(
      title: uma.name,
      caption: active ? 'Active Uma · 100% XP' : 'Benched Uma · 50% XP',
      illustrated: uma.artAsset == null,
      characterArt: uma.artAsset,
      accent: strideAmber,
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              StridePill(
                'Rank ${rank(totalPower)}',
                icon: Icons.military_tech_outlined,
                color: strideAmber,
              ),
              StridePill(
                '${strideNumber(totalPower)} power',
                icon: Icons.bolt_outlined,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Level $level · Bond ${bondLevel(progress['bond_steps'] as int)} / 5',
          ),
          const SizedBox(height: 9),
          SizedBox(
            width: 172,
            child: LinearProgressIndicator(
              value: (xp / focus.xp).clamp(0, 1).toDouble(),
              backgroundColor: Colors.black54,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            '${focus.label} · ${strideNumber(xp)} / ${strideNumber(focus.xp)} XP',
          ),
          if (queued != null)
            Text(
              '${TrainingFocus.values.byName(queued).label} starts after this level',
            ),
          const SizedBox(height: 8),
          FilledButton.tonalIcon(
            icon: const Icon(Icons.fitness_center, size: 18),
            onPressed: onTraining,
            label: const Text('Stats & training'),
          ),
        ],
      ),
    );
  }
}
