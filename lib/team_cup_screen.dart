// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'aptitudes.dart';
import 'race_screen.dart';
import 'races.dart';
import 'rules.dart';
import 'skills.dart';
import 'store.dart';
import 'stride_ui.dart';
import 'team_cup.dart';

class TeamCupScreen extends StatefulWidget {
  const TeamCupScreen({
    super.key,
    required this.store,
    required this.team,
    required this.stats,
  });

  final GameStore store;
  final List<String> team;
  final Map<String, GameRow> stats;

  @override
  State<TeamCupScreen> createState() => _TeamCupScreenState();
}

class _TeamCupScreenState extends State<TeamCupScreen> {
  final _scroll = ScrollController();
  late final _lineup = [...widget.team];
  late Future<int?> _savedBest = widget.store.cupBestScore();
  CupDivision _division = CupDivision.classic;
  String? _finalRunner;
  RaceDistance _excluded = RaceDistance.medium;
  CupResult? _result;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _assign(int leg, String id) {
    setState(() {
      final previous = _lineup.indexOf(id);
      _lineup[previous] = _lineup[leg];
      _lineup[leg] = id;
    });
  }

  Future<void> _race() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final result = await widget.store.enterStarterCup(
        [
          ..._lineup,
          if (_division == CupDivision.grand) _finalRunner ?? _lineup.last,
        ],
        division: _division,
        excluded: _excluded,
      );
      if (mounted) {
        setState(() {
          _result = result;
          _savedBest = Future.value(result.bestScore);
        });
        if (_scroll.hasClients) _scroll.jumpTo(0);
        await _watch(result);
      }
    } catch (error) {
      if (mounted)
        setState(
          () => _error = error is StateError
              ? error.message.toString()
              : 'Could not save this cup. Try again.',
        );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String _time(int ms) => '${(ms / 1000).toStringAsFixed(2)} s';

  Future<void> _watch(CupResult result) => Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => RaceReplay.cup(
        title: _division == CupDivision.classic
            ? 'Starter Cup'
            : _division.label,
        heats: [for (final leg in result.legs) leg.heat],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Starter Cup')),
    body: ListView(
      controller: _scroll,
      padding: const EdgeInsets.all(16),
      children: [
        StrideBanner(
          title: 'Starter Cup',
          caption: 'Team races',
          icon: Icons.emoji_events_outlined,
          accent: strideAmber,
          footer: FutureBuilder<int?>(
            future: _savedBest,
            builder: (context, snapshot) {
              final best = _result?.bestScore ?? snapshot.data;
              return Text(
                best == null
                    ? '${_division.legs} legs · 3 Umas'
                    : 'Best team score · $best / ${_division.maximumScore}',
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        CupDivisionPicker(
          division: _division,
          onChanged: (division) {
            if (_busy || division == _division) return;
            setState(() {
              _division = division;
              _result = null;
              _error = null;
              _savedBest = widget.store.cupBestScore(division: division);
            });
          },
        ),
        const SizedBox(height: 12),
        if (_result case final CupResult result) _scorecard(result),
        if (_lineup.length != starterCupCourses.length)
          const Text(
            'Equip an active Uma and two bench Umas in Stable to enter the cup.',
          )
        else ...[
          if (_division == CupDivision.classic)
            DropdownButtonFormField<RaceDistance>(
              initialValue: _excluded,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Cup distances'),
              items: [
                for (final omitted in RaceDistance.values)
                  DropdownMenuItem(
                    value: omitted,
                    child: Text(
                      starterCupCoursesFor(
                        omitted,
                      ).map(cupDistanceLabel).join(' · '),
                    ),
                  ),
              ],
              onChanged: _busy
                  ? null
                  : (value) {
                      if (value == null) return;
                      setState(() {
                        _excluded = value;
                        _result = null;
                        _error = null;
                      });
                    },
            ),
          const SizedBox(height: 12),
          for (final (index, course) in _division.courses(_excluded).indexed)
            CupLegCard(
              leg: index + 1,
              course: course,
              runner: index < _lineup.length
                  ? _lineup[index]
                  : _finalRunner ?? _lineup.last,
              team: widget.team,
              stats: widget.stats,
              onChanged: _busy
                  ? null
                  : (id) {
                      if (index < _lineup.length) {
                        _assign(index, id);
                      } else {
                        setState(() => _finalRunner = id);
                      }
                    },
            ),
          if (_error case final String error) Text(error),
          FilledButton.icon(
            onPressed: _busy ? null : _race,
            icon: const Icon(Icons.flag_outlined),
            label: Text(
              _busy
                  ? 'Racing…'
                  : _result == null
                  ? 'Enter cup'
                  : 'Race again',
            ),
          ),
        ],
      ],
    ),
  );

  Widget _scorecard(CupResult result) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              result.summary.won ? 'Starter Cup won!' : 'Cup results',
              style: theme.textTheme.titleLarge,
            ),
            if (result.summary.won)
              const Text('Each runner earns the Starter Cup badge.'),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _watch(result),
              icon: const Icon(Icons.replay),
              label: const Text('Watch heats'),
            ),
            const SizedBox(height: 8),
            for (final standing in result.summary.standings)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(standing.name),
                trailing: StridePill(
                  '${standing.points} pts',
                  color: standing.player ? strideAmber : strideMint,
                ),
              ),
            const Divider(),
            for (final leg in result.legs)
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(
                  '${cupDistanceLabel(leg.heat.course)} · ${umaById(leg.umaId).name}',
                ),
                subtitle: Text(_legDetails(leg)),
              ),
          ],
        ),
      ),
    );
  }

  String _legDetails(CupLeg leg) {
    final player = leg.heat.finish.singleWhere((lane) => lane.player);
    final time = (player.time * 1000).round();
    final delta = leg.previousMs == null ? null : time - leg.previousMs!;
    return [
      'Place ${leg.heat.place} · ${_time(time)} · Best ${_time(leg.bestMs)}',
      if (delta != null)
        delta == 0
            ? 'Matched last time'
            : '${_time(delta.abs())} ${delta < 0 ? 'faster' : 'slower'} than last time',
      if (leg.heat.coachingTip case final String tip) 'Coach · $tip',
    ].join('\n');
  }
}

class CupDivisionPicker extends StatelessWidget {
  const CupDivisionPicker({
    super.key,
    required this.division,
    required this.onChanged,
  });

  final CupDivision division;
  final ValueChanged<CupDivision> onChanged;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      StrideTabs(
        selected: division,
        options: {for (final item in CupDivision.values) item: item.label},
        icons: const {
          CupDivision.classic: Icons.military_tech_outlined,
          CupDivision.grand: Icons.emoji_events_outlined,
        },
        onChanged: onChanged,
      ),
      const SizedBox(height: 8),
      Text(
        division == CupDivision.classic
            ? 'Pick three distances and assign one Uma to each. First place earns 4 points.'
            : 'Race all four distances against stronger rivals. One Uma runs twice.',
      ),
    ],
  );
}

class CupLegCard extends StatelessWidget {
  const CupLegCard({
    super.key,
    required this.leg,
    required this.course,
    required this.runner,
    required this.team,
    required this.stats,
    required this.onChanged,
  });

  final int leg;
  final RaceCourse course;
  final String runner;
  final List<String> team;
  final Map<String, GameRow> stats;
  final ValueChanged<String>? onChanged;

  @override
  Widget build(BuildContext context) {
    final fit = RaceAptitude.forCourse(
      aptitudeGrades(runner, stats[runner]?['aptitude_grades'] as String?),
      course.meters,
    );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                StridePill(
                  'Leg $leg',
                  color: strideAmber,
                  icon: Icons.flag_outlined,
                ),
                Text(
                  course.name,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              '${cupDistanceLabel(course)} · ${strideNumber(course.meters)} m · Grade ${fit.grade.label}',
            ),
            const SizedBox(height: 9),
            DropdownButtonFormField<String>(
              key: ValueKey((leg, runner)),
              initialValue: runner,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Runner'),
              items: [
                for (final id in team)
                  DropdownMenuItem(
                    value: id,
                    child: Text(
                      umaById(id).name,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
              ],
              onChanged: onChanged == null
                  ? null
                  : (id) {
                      if (id != null) onChanged!(id);
                    },
            ),
          ],
        ),
      ),
    );
  }
}
