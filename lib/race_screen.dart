// Keep compatibility with Flutter releases before Material moved packages.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'aptitudes.dart';
import 'garden.dart';
import 'races.dart';
import 'skills.dart';
import 'stride_ui.dart';

class RaceMenu extends StatelessWidget {
  const RaceMenu({
    super.key,
    required this.umaName,
    required this.power,
    required this.aptitudes,
    required this.attempts,
    required this.busy,
    required this.food,
    required this.foodStock,
    required this.onFood,
    required this.onEnter,
    required this.onDistance,
    this.distance,
  });

  final String umaName;
  final int power;
  final List<AptitudeGrade> aptitudes;
  final List<
    ({RaceTier tier, String umaName, String places, RaceDistance? distance})
  >
  attempts;
  final bool busy;
  final Crop? food;
  final Map<Crop, int> foodStock;
  final ValueChanged<Crop?> onFood;
  final ValueChanged<RaceTier> onEnter;
  final RaceDistance? distance;
  final ValueChanged<RaceDistance?> onDistance;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final remaining = dailyRaceLimit - attempts.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StrideBanner(
          title: '$remaining of $dailyRaceLimit left',
          caption: 'Daily entries',
          icon: Icons.flag_outlined,
          accent: strideAmber,
          footer: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  StridePill(umaName),
                  StridePill('${strideNumber(power)} power', icon: Icons.bolt),
                ],
              ),
              const SizedBox(height: 8),
              const Text(
                'Entries reset at local midnight.',
                style: TextStyle(color: strideMuted),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<Crop>(
          key: ValueKey(food),
          initialValue: food,
          isExpanded: true,
          hint: const Text('No food'),
          decoration: const InputDecoration(labelText: 'Food for next race'),
          items: [
            const DropdownMenuItem<Crop>(value: null, child: Text('No food')),
            for (final entry in foodStock.entries)
              DropdownMenuItem(
                value: entry.key,
                child: Text(
                  '${entry.key.label} · +${entry.key.racePercent}% stats (${entry.value})',
                ),
              ),
          ],
          onChanged: busy || remaining <= 0 ? null : onFood,
        ),
        const SizedBox(height: 14),
        DropdownButtonFormField<String>(
          key: ValueKey(distance),
          initialValue: distance?.name ?? 'original',
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Race distance'),
          items: [
            const DropdownMenuItem(
              value: 'original',
              child: Text('Original courses'),
            ),
            for (final option in RaceDistance.values)
              DropdownMenuItem(value: option.name, child: Text(option.title)),
          ],
          onChanged: busy
              ? null
              : (value) => onDistance(
                  value == null || value == 'original'
                      ? null
                      : RaceDistance.values.byName(value),
                ),
        ),
        const SizedBox(height: 12),
        Text('Choose an event', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final (tier, courses) in RaceTier.values.map(
          (tier) => (tier, tier.coursesFor(distance)),
        ))
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          tier.label,
                          style: theme.textTheme.titleMedium,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          tier.difficulty,
                          textAlign: TextAlign.end,
                          style: TextStyle(
                            color: _tierColor(tier),
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    courses.length == 1
                        ? '${courses.single.meters} m · ${tier.recommendedPower} suggested power'
                        : '3 heats · Win all 3 · ${tier.recommendedPower} suggested power',
                  ),
                  const SizedBox(height: 8),
                  if (courses.length == 1)
                    _AptitudeSummary(
                      fit: RaceAptitude.forCourse(
                        aptitudes,
                        courses.single.meters,
                      ),
                    )
                  else
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      expandedCrossAxisAlignment: CrossAxisAlignment.start,
                      title: const Text('Aptitudes by heat'),
                      children: [
                        for (final course in courses)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: _AptitudeSummary(
                              fit: RaceAptitude.forCourse(
                                aptitudes,
                                course.meters,
                              ),
                              course: course,
                            ),
                          ),
                      ],
                    ),
                  const SizedBox(height: 8),
                  Text(
                    'Win reward · ${raceRewardLabel(advertisedReward(tier))}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Align(
                    alignment: Alignment.centerRight,
                    child: FilledButton.tonal(
                      onPressed: busy || remaining <= 0
                          ? null
                          : () => onEnter(tier),
                      child: Text(
                        tier == RaceTier.tripleCrown
                            ? 'Enter series'
                            : 'Enter race',
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (attempts.isNotEmpty)
          Card(
            child: ExpansionTile(
              title: Text('Today’s results (${attempts.length})'),
              children: [
                for (final attempt in attempts)
                  ListTile(
                    leading: const Icon(Icons.flag_outlined),
                    title: Text(
                      [
                        attempt.tier.label,
                        if (attempt.distance case final RaceDistance variant)
                          variant.title,
                      ].join(' · '),
                    ),
                    subtitle: Text(
                      '${attempt.umaName} · Finished ${attempt.places}',
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _AptitudeSummary extends StatelessWidget {
  const _AptitudeSummary({required this.fit, this.course});

  final RaceAptitude fit;
  final RaceCourse? course;

  @override
  Widget build(BuildContext context) {
    final percent = ((fit.factor - 1) * 100).toStringAsFixed(1);
    final sign = fit.factor > 1 ? '+' : '';
    final effect = fit.factor == 1
        ? 'Neutral'
        : '$sign$percent% racing ability';
    final color = fit.factor < 1 ? const Color(0xffffb49d) : strideMint;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (course case final RaceCourse heat)
          Text('${heat.name} · ${heat.meters} m'),
        Wrap(
          spacing: 6,
          runSpacing: 4,
          children: [
            StridePill('Turf ${fit.turf.label}'),
            StridePill(
              '${Aptitude.values[fit.distance.index + 1].label} ${fit.grade.label}',
            ),
            StridePill(effect, color: color),
          ],
        ),
      ],
    );
  }
}

Color _tierColor(RaceTier tier) => switch (tier) {
  RaceTier.preOp => strideMint,
  RaceTier.g3 => const Color(0xff9ed5ff),
  RaceTier.g2 => const Color(0xffd5bef5),
  RaceTier.g1 => strideAmber,
  RaceTier.tripleCrown => const Color(0xffffa6a8),
};

class RaceReplay extends StatefulWidget {
  const RaceReplay({super.key, required this.result});
  final RaceResult result;

  @override
  State<RaceReplay> createState() => _RaceReplayState();
}

class _RaceReplayState extends State<RaceReplay> {
  int _heat = 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final result = widget.result;
    final heat = result.heats[_heat];
    final last = _heat == result.heats.length - 1;
    final slowest = heat.finish.last.time;
    final lanes = [...heat.finish]
      ..sort(
        (a, b) => a.player
            ? (b.player ? 0 : -1)
            : (b.player ? 1 : a.name.compareTo(b.name)),
      );
    final won = result.heats.every((heat) => heat.place == 1);

    return Scaffold(
      appBar: AppBar(title: Text(result.tier.label)),
      body: TweenAnimationBuilder<double>(
        key: ValueKey(_heat),
        tween: Tween(begin: 0, end: 1),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 2200),
        builder: (context, progress, _) {
          final finished = progress >= 1;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (result.heats.length > 1)
                Text('Heat ${_heat + 1} of ${result.heats.length}'),
              Text(heat.course.name, style: theme.textTheme.headlineMedium),
              Text('${heat.course.meters} m'),
              if (heat.aptitude case final RaceAptitude fit)
                _AptitudeSummary(fit: fit),
              const SizedBox(height: 20),
              for (final lane in lanes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              lane.name,
                              style: TextStyle(
                                fontWeight: lane.player
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                              ),
                            ),
                          ),
                          if (finished)
                            Text('${lane.time.toStringAsFixed(2)} s'),
                        ],
                      ),
                      const SizedBox(height: 4),
                      LinearProgressIndicator(
                        minHeight: 8,
                        borderRadius: BorderRadius.circular(5),
                        value: (progress * slowest / lane.time)
                            .clamp(0, 1)
                            .toDouble(),
                        color: lane.player
                            ? theme.colorScheme.primary
                            : theme.colorScheme.outline,
                        semanticsLabel: '${lane.name} race progress',
                      ),
                    ],
                  ),
                ),
              if (finished) ...[
                const SizedBox(height: 8),
                Text(
                  'Place ${heat.place} of ${heat.finish.length}',
                  style: theme.textTheme.headlineSmall,
                ),
                if (heat.skill case final skill?)
                  Text('${skill.name} activated · ${skill.description}'),
                if (heat.coachingTip case final String tip)
                  Card(
                    child: ListTile(
                      leading: const StrideIcon(Icons.flag_outlined),
                      title: const Text('Race coach'),
                      subtitle: Text(tip),
                    ),
                  ),
                if (last)
                  Text(
                    result.rewards.isNotEmpty
                        ? 'Earned ${raceRewardLabel(result.rewards)}'
                        : won
                        ? 'Winning stats are already at their caps.'
                        : 'Win the event to earn its stat reward.',
                  ),
                const SizedBox(height: 18),
                FilledButton(
                  onPressed: last
                      ? () => Navigator.pop(context)
                      : () => setState(() => _heat++),
                  child: Text(last ? 'Done' : 'Next heat'),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
