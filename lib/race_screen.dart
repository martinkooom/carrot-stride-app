// Keep compatibility with Flutter releases before Material moved packages.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'aptitudes.dart';
import 'garden.dart';
import 'races.dart';
import 'race_track.dart';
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
    required this.day,
  });

  final String umaName;
  final int power;
  final List<AptitudeGrade> aptitudes;
  final List<({RaceTier tier, String umaName, String places, String distance})>
  attempts;
  final bool busy;
  final Crop? food;
  final Map<Crop, int> foodStock;
  final ValueChanged<Crop?> onFood;
  final ValueChanged<RaceTier> onEnter;
  final DateTime day;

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
                'Entries and courses reset at local midnight.',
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
          decoration: const InputDecoration(
            labelText: 'Food for next race',
            prefixIcon: Icon(Icons.restaurant_outlined),
          ),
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
        const SizedBox(height: 12),
        Text('Choose an event', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        for (final (tier, courses) in RaceTier.values.map(
          (tier) => (tier, tier.coursesOn(day)),
        ))
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Icon(
                        switch (tier) {
                          RaceTier.preOp => Icons.flag_outlined,
                          RaceTier.g3 => Icons.looks_3_outlined,
                          RaceTier.g2 => Icons.looks_two_outlined,
                          RaceTier.g1 => Icons.looks_one_outlined,
                          RaceTier.tripleCrown => Icons.emoji_events_rounded,
                        },
                        color: _tierColor(tier),
                        size: 22,
                      ),
                      Text(tier.label, style: theme.textTheme.titleMedium),
                      StridePill(tier.difficulty, color: _tierColor(tier)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    courses.length == 1
                        ? '${courses.single.meters} m · ${tier.recommendedPower} suggested power'
                        : '${courses.map((course) => RaceDistance.forMeters(course.meters).title).join(' / ')} · Win all 3',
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
                    for (final course in courses)
                      DecoratedBox(
                        decoration: const BoxDecoration(
                          border: Border(top: BorderSide(color: strideLine)),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(vertical: 7),
                          child: _AptitudeSummary(
                            fit: RaceAptitude.forCourse(
                              aptitudes,
                              course.meters,
                            ),
                            course: course,
                          ),
                        ),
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
                    child: FilledButton.tonalIcon(
                      icon: const Icon(Icons.sports_score, size: 18),
                      onPressed: busy || remaining <= 0
                          ? null
                          : () => onEnter(tier),
                      label: Text(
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
                        if (attempt.distance.isNotEmpty) attempt.distance,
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
            StridePill('Turf ${fit.turf.label}', icon: Icons.grass),
            StridePill(
              '${Aptitude.values[fit.distance.index + 1].label} ${fit.grade.label}',
            ),
            StridePill(
              effect,
              color: color,
              icon: fit.factor < 1
                  ? Icons.trending_down
                  : fit.factor == 1
                  ? Icons.trending_flat
                  : Icons.trending_up,
            ),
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
  RaceReplay({super.key, required RaceResult result})
    : title = result.tier.label,
      heats = result.heats,
      rewards = result.rewards;

  const RaceReplay.cup({super.key, required this.title, required this.heats})
    : rewards = null;

  final String title;
  final List<RaceHeat> heats;
  final Map<String, int>? rewards;

  @override
  State<RaceReplay> createState() => _RaceReplayState();
}

class _RaceReplayState extends State<RaceReplay> {
  int _heat = 0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heat = widget.heats[_heat];
    final last = _heat == widget.heats.length - 1;
    final slowest = heat.finish.last.time;
    final lanes = [...heat.finish]
      ..sort(
        (a, b) => a.player
            ? (b.player ? 0 : -1)
            : (b.player ? 1 : a.name.compareTo(b.name)),
      );
    final won = widget.heats.every((heat) => heat.place == 1);

    return Scaffold(
      appBar: AppBar(title: Text(widget.title)),
      body: TweenAnimationBuilder<double>(
        key: ValueKey(_heat),
        tween: Tween(begin: 0, end: 1),
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 5100),
        builder: (context, progress, _) {
          final finished = progress >= 1;
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              if (widget.heats.length > 1)
                Text('Heat ${_heat + 1} of ${widget.heats.length}'),
              Text(heat.course.name, style: theme.textTheme.headlineMedium),
              Text(
                '${RaceDistance.forMeters(heat.course.meters).title} · ${strideNumber(heat.course.meters)} m',
              ),
              if (heat.aptitude case final RaceAptitude fit)
                _AptitudeSummary(fit: fit),
              const SizedBox(height: 12),
              RaceTrack(
                course: heat.course,
                lanes: lanes,
                elapsed: progress * slowest,
              ),
              const SizedBox(height: 12),
              for (final (index, lane) in lanes.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: Icon(
                              Icons.circle,
                              size: 12,
                              color: raceLaneColor(index),
                            ),
                          ),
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
                if (last && widget.rewards != null)
                  Text(
                    widget.rewards!.isNotEmpty
                        ? 'Earned ${raceRewardLabel(widget.rewards!)}'
                        : won
                        ? 'Winning stats are already at their caps.'
                        : 'Win the event to earn its stat reward.',
                  ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  icon: const Icon(Icons.arrow_forward, size: 18),
                  onPressed: last
                      ? () => Navigator.pop(context)
                      : () => setState(() => _heat++),
                  label: Text(last ? 'Done' : 'Next heat'),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}
