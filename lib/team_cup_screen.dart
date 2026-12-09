// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'rules.dart';
import 'skills.dart';
import 'store.dart';
import 'stride_ui.dart';
import 'team_cup.dart';

class TeamCupScreen extends StatefulWidget {
  const TeamCupScreen({super.key, required this.store, required this.team});

  final GameStore store;
  final List<String> team;

  @override
  State<TeamCupScreen> createState() => _TeamCupScreenState();
}

class _TeamCupScreenState extends State<TeamCupScreen> {
  final _scroll = ScrollController();
  late final _lineup = [...widget.team];
  late Future<int?> _savedBest = widget.store.cupBestScore();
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
        List.of(_lineup),
        excluded: _excluded,
      );
      if (mounted) {
        setState(() {
          _result = result;
          _savedBest = Future.value(result.bestScore);
        });
        if (_scroll.hasClients) _scroll.jumpTo(0);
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
                    ? 'Choose three distances'
                    : 'Best team score · $best / 12',
              );
            },
          ),
        ),
        const SizedBox(height: 12),
        if (_result case final CupResult result) _scorecard(result),
        if (_lineup.length != starterCupCourses.length)
          const Text(
            'Equip an active Uma and two bench Umas in Stable to enter the cup.',
          )
        else ...[
          const Text(
            'Assign one Uma to each leg. Finishing 1st through 4th earns 4, 3, 2, or 1 point.',
          ),
          const SizedBox(height: 12),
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
          for (final (index, course) in starterCupCoursesFor(_excluded).indexed)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: DropdownButtonFormField<String>(
                  key: ValueKey((index, _lineup[index])),
                  initialValue: _lineup[index],
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText:
                        '${cupDistanceLabel(course)} · ${strideNumber(course.meters)} m',
                  ),
                  items: [
                    for (final id in widget.team)
                      DropdownMenuItem(
                        value: id,
                        child: Text(
                          umaById(id).name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _busy
                      ? null
                      : (id) {
                          if (id != null) _assign(index, id);
                        },
                ),
              ),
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
