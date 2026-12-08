import 'dart:async';
import 'package:flutter/foundation.dart';
// Keep compatibility with Flutter releases before Material moved packages.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'online_screen.dart';
import 'garden.dart';
import 'aptitudes.dart';
import 'missions.dart';
import 'recruit_reveal.dart';
import 'career_screen.dart';
import 'garden_screen.dart';
import 'race_screen.dart';
import 'races.dart';
import 'rules.dart';
import 'steps.dart';
import 'skills.dart';
import 'step_calendar.dart';
import 'stride_ui.dart';
import 'store.dart';

void main() => runApp(
  MaterialApp(
    title: 'Carrot Stride',
    debugShowCheckedModeBanner: false,
    theme: strideTheme(),
    home: const Game(),
  ),
);

class Game extends StatefulWidget {
  const Game({super.key});
  @override
  State<Game> createState() => _GameState();
}

class _GameState extends State<Game> with WidgetsBindingObserver {
  final _source = StepSource();
  GameStore? _store;
  GameRow _player = {}, _day = {};
  Map<String, GameRow> _owned = {};
  List<GameRow> _raceAttempts = [];
  Set<String> _claimedMissions = {};
  Map<Crop, int> _gardenStock = {};
  List<GardenPlant> _gardenPlants = [];
  Crop? _raceFood;
  int _streak = 0, _screen = 0;
  String _homeSlot = 'active';
  bool _debug = false, _busy = false;
  String? _error;
  DateTime _now = DateTime.now();
  Timer? _timer;
  static const _labels = [
    'Home',
    'Races',
    'Stable',
    'Recruit',
    'Garden',
    'Missions',
    'Settings',
  ];
  static const _icons = [
    Icons.home_outlined,
    Icons.flag_outlined,
    Icons.groups_outlined,
    Icons.auto_awesome_outlined,
    Icons.local_florist_outlined,
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _run(() async {
        _store = await GameStore.open(false);
        await _refresh();
        if (_player['health_connected'] == 1) await _sync();
      }),
    );
    _timer = Timer.periodic(const Duration(minutes: 2), (_) {
      if (_player['health_connected'] == 1 &&
          !_debug &&
          WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(_run(_sync));
      } else if (_store != null &&
          !_busy &&
          dayKey(_now) != dayKey(DateTime.now())) {
        unawaited(_run(() async {}));
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && _store != null) {
      unawaited(
        _run(() async {
          if (!_debug && _player['health_connected'] == 1) await _sync();
        }),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    super.dispose();
  }

  Future<void> _refresh() async {
    final store = _store;
    if (store == null) return;
    final now = DateTime.now();
    final player = await store.player(store.db);
    final day = await store.log(store.db, dayKey(now));
    final streak = await store.streak(store.db, now);
    final attempts = await store.racesOn(store.db, now);
    final claimedMissions = await store.claimedMissions(store.db, dayKey(now));
    final plots = await store.garden();
    final owned = {
      for (final row in await store.db.query('Uma')) row['id'] as String: row,
    };
    _now = now;
    _player = player;
    _day = day;
    _streak = streak;
    _raceAttempts = attempts;
    _claimedMissions = claimedMissions;
    _gardenStock = plots.stock;
    _gardenPlants = plots.plants;
    if (_raceFood != null && _stock(_raceFood!) == 0) _raceFood = null;
    _owned = owned;
  }

  Future<void> _run(Future<void> Function() action) async {
    if (_busy || !mounted) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await action();
    } catch (error) {
      _error = error.toString();
    } finally {
      try {
        await _refresh();
      } catch (error) {
        _error ??= error.toString();
      }
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _sync() async {
    final store = _store!;
    final now = DateTime.now();
    final events = <LevelEvent>[];
    final finds = <Crop, int>{};
    var rejected = false;
    Object? failure;
    try {
      for (var offset = -6; offset <= 0; offset++) {
        final day = calendarDay(now, offset);
        if (dayKey(day).compareTo(_player['created_day'] as String) < 0)
          continue;
        final total = await _source.read(day, now);
        if (total == null) continue;
        final sample = offset == 0 ? now : calendarDay(day, 1);
        final result = await store.credit(day, total, sample);
        events.addAll(result.events);
        for (final entry in result.finds.entries) {
          finds.update(
            entry.key,
            (quantity) => quantity + entry.value,
            ifAbsent: () => entry.value,
          );
        }
        rejected = rejected || result.rejected;
      }
    } catch (error) {
      failure = error;
    }
    await _showLevels(events);
    _showWalkingFinds(finds);
    if (failure != null) throw failure;
    if (rejected)
      _error =
          'Skipped an unusually large step increase. Check your health data and sync again later.';
  }

  void _showWalkingFinds(Map<Crop, int> finds) {
    if (!mounted || finds.isEmpty) return;
    final items = finds.entries
        .map((entry) => '${entry.value} × ${entry.key.label}')
        .join(', ');
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Walking finds · $items')));
  }

  Future<void> _showLevels(List<LevelEvent> events) async {
    if (events.isEmpty || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (context) => _Reveal(
        title: 'Training results',
        pages: [
          for (final event in events)
            (
              color: Colors.teal,
              title: '${event.name} · Lv. ${event.level}',
              subtitle: event.gains.isEmpty
                  ? 'All training stats are at their caps'
                  : raceRewardLabel(event.gains),
            ),
        ],
      ),
    );
  }

  Future<void> _openGate() => _run(() async {
    final uma = await _store!.openGate(DateTime.now());
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => RecruitReveal(uma: uma),
    );
  });

  Color _rarityColor(Rarity rarity) => switch (rarity) {
    Rarity.r => const Color(0xffc1cbd2),
    Rarity.sr => strideAmber,
    Rarity.ssr => const Color(0xffb59aff),
  };

  Widget _rarityBadge(Rarity rarity) => rarity == Rarity.ssr
      ? DecoratedBox(
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              colors: [
                Color(0xffff8fa5),
                Color(0xffffdc71),
                Color(0xff9aef9e),
                Color(0xff7cdefe),
                Color(0xffb59aff),
              ],
            ),
            borderRadius: BorderRadius.circular(20),
          ),
          child: const Padding(
            padding: EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Text(
              'SSR',
              style: TextStyle(
                color: Colors.black,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        )
      : StridePill(rarity.name.toUpperCase(), color: _rarityColor(rarity));

  void _details(Uma uma) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => StatefulBuilder(
          builder: (context, update) {
            final current = _owned[uma.id];
            final activeFocus = current == null
                ? null
                : TrainingFocus.fromRow(current);
            final queuedFocus = current?['training_next'] as String?;
            final selectedFocus = queuedFocus == null
                ? activeFocus
                : TrainingFocus.values.byName(queuedFocus);
            final grades = aptitudeGrades(
              uma.id,
              current?['aptitude_grades'] as String?,
            );
            final marks = current == null
                ? 0
                : aptitudeMarksAvailable(uma.id, current);
            final earned = current == null
                ? 0
                : aptitudeMarksEarned(
                    current['level'] as int,
                    current['milestone_half_steps'] as int,
                  );
            final stats = [
              for (var i = 0; i < statKeys.length; i++)
                current?[statKeys[i]] as int? ?? uma.base[i],
            ];
            return Scaffold(
              appBar: AppBar(title: Text(uma.name)),
              body: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  if (uma.artAsset case final String art) ...[
                    Center(child: _UmaArt(art, width: 140, height: 210)),
                    const SizedBox(height: 16),
                  ],
                  Align(
                    alignment: Alignment.centerLeft,
                    child: _rarityBadge(uma.rarity),
                  ),
                  Text(
                    current == null
                        ? 'Unowned · Base stats'
                        : 'Level ${current['level']}',
                  ),
                  Text('Power ${power(stats)} · Rank ${rank(power(stats))}'),
                  const SizedBox(height: 12),
                  Text(
                    'Race aptitudes',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const Text(
                    'Higher Turf and matching distance grades improve daily race performance.',
                  ),
                  if (current != null) ...[
                    Text(
                      '$marks of ${aptitudeMilestones.length} upgrade marks available',
                    ),
                    if (earned < aptitudeMilestones.length)
                      Text(
                        'Next mark at level ${aptitudeMilestones[earned].level} and '
                        '${strideNumber(aptitudeMilestones[earned].steps)} career steps',
                      ),
                  ],
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final (index, aptitude) in Aptitude.values.indexed)
                        if (current != null &&
                            marks > 0 &&
                            canRaiseAptitude(grades, aptitude))
                          ActionChip(
                            label: Text(
                              '${aptitude.label} ${grades[index].label} → ${AptitudeGrade.values[grades[index].index + 1].label}',
                            ),
                            onPressed: () async {
                              await _run(
                                () => _store!.upgradeAptitude(uma.id, aptitude),
                              );
                              if (context.mounted) update(() {});
                            },
                          )
                        else
                          StridePill(
                            '${aptitude.label} ${grades[index].label}',
                          ),
                    ],
                  ),
                  ExpansionTile(
                    tilePadding: EdgeInsets.zero,
                    expandedCrossAxisAlignment: CrossAxisAlignment.start,
                    title: const Text('How aptitude upgrades work'),
                    children: [
                      const Text(
                        'Grades go from G to A. Spend one upgrade mark to raise a grade by one letter. '
                        'When a mark is available, tap a grade with an arrow to upgrade it.',
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'Each Uma earns four marks by reaching both the required level and career step total. '
                        'Active Umas earn one career step per step walked. Benched Umas earn half.',
                      ),
                      const SizedBox(height: 8),
                      for (final goal in aptitudeMilestones)
                        Text(
                          'Level ${goal.level} · ${strideNumber(goal.steps)} career steps',
                        ),
                      const SizedBox(height: 8),
                      const Text(
                        'Only one distance can reach A. Turf can also reach A and applies to all daily races.',
                      ),
                    ],
                  ),
                  if (umaSkills[uma.id] case final skill?) ...[
                    const SizedBox(height: 12),
                    Text(
                      skill.name,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(skill.description),
                    Text(
                      bondLevel(current?['bond_steps'] as int? ?? 0) >=
                              skillBondLevel
                          ? 'Unlocked · Daily races'
                          : 'Unlock at Bond $skillBondLevel',
                    ),
                  ],
                  if (current != null && selectedFocus != null) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<TrainingFocus>(
                      isExpanded: true,
                      key: ValueKey((
                        current['training_focus'],
                        current['training_next'],
                      )),
                      initialValue: selectedFocus,
                      decoration: const InputDecoration(
                        labelText: 'Training focus',
                      ),
                      items: [
                        for (final focus in TrainingFocus.values)
                          DropdownMenuItem(
                            value: focus,
                            child: Text(
                              '${focus.label} · ${strideNumber(focus.xp)} XP',
                            ),
                          ),
                      ],
                      onChanged: (focus) async {
                        if (focus == null) return;
                        await _run(() async {
                          if (!_debug && _player['health_connected'] == 1)
                            await _sync();
                          await _store!.setTrainingFocus(uma.id, focus);
                        });
                        if (context.mounted) update(() {});
                      },
                    ),
                    const SizedBox(height: 8),
                    if (queuedFocus != null)
                      Text(
                        '${activeFocus!.label} finishes this level before ${selectedFocus.label} starts.',
                      ),
                    Text(
                      'Each ${selectedFocus.label} level adds ${selectedFocus.points} stat points total, split across the five stats.',
                    ),
                    const SizedBox(height: 4),
                    const Text('Average gains per level'),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (var i = 0; i < statKeys.length; i++)
                          StridePill(
                            '${statKeys[i].toUpperCase()} +${(selectedFocus.points * selectedFocus.weights[i] / 100).toStringAsFixed(1)}',
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Once a stat reaches its cap, its points go to other stats.',
                    ),
                    const SizedBox(height: 12),
                    BondGauge(steps: current['bond_steps'] as int),
                    const SizedBox(height: 12),
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.emoji_events_outlined),
                      label: const Text('Career & trophies'),
                      onPressed: () async {
                        final trophies = await _store!.careerTrophies(uma.id);
                        if (!context.mounted) return;
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => CareerScreen(
                              name: uma.name,
                              halfSteps: current['milestone_half_steps'] as int,
                              trophies: trophies,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                  for (var i = 0; i < statKeys.length; i++) ...[
                    const SizedBox(height: 18),
                    Text(
                      '${statKeys[i].toUpperCase()}  ${stats[i]} / ${uma.statCap}',
                    ),
                    LinearProgressIndicator(value: stats[i] / uma.statCap),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _homeTeam() {
    final slots = [
      for (final slot in ['active', 'bench1', 'bench2'])
        if (_player[slot] is String) slot,
    ];
    final selected = slots.contains(_homeSlot) ? _homeSlot : 'active';
    final index = slots.indexOf(selected);
    final uma = umaById(_player[selected] as String);
    final owned = _owned[uma.id]!;
    final level = owned['level'] as int;
    final xp = (owned['xp_quarters'] as int) ~/ 4;
    final focus = TrainingFocus.fromRow(owned);
    final queued = owned['training_next'] as String?;
    var drag = 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (slots.length > 1) ...[
          Wrap(
            spacing: 6,
            runSpacing: 4,
            children: [
              for (final slot in slots)
                ChoiceChip(
                  label: Text(switch (slot) {
                    'active' => 'Active',
                    'bench1' => 'Bench 1',
                    _ => 'Bench 2',
                  }),
                  selected: selected == slot,
                  onSelected: (_) => setState(() => _homeSlot = slot),
                ),
            ],
          ),
          const SizedBox(height: 8),
        ],
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragStart: slots.length < 2 ? null : (_) => drag = 0,
          onHorizontalDragUpdate: slots.length < 2
              ? null
              : (details) => drag += details.delta.dx,
          onHorizontalDragEnd: slots.length < 2
              ? null
              : (_) {
                  if (drag.abs() < 30) return;
                  final next = (index + (drag < 0 ? 1 : -1)).clamp(
                    0,
                    slots.length - 1,
                  );
                  setState(() => _homeSlot = slots[next]);
                },
          child: StrideBanner(
            title: uma.name,
            caption: selected == 'active'
                ? 'Active Uma · 100% XP'
                : 'Benched Uma · 25% XP',
            illustrated: uma.artAsset == null,
            characterArt: uma.artAsset,
            accent: strideAmber,
            footer: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    StridePill('Level $level', color: strideAmber),
                    StridePill(
                      'Bond ${bondLevel(owned['bond_steps'] as int)} / 5',
                      icon: Icons.favorite_border,
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: 170,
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
                FilledButton.tonal(
                  onPressed: () => _details(uma),
                  child: const Text('Stats & training'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _home() {
    final theme = Theme.of(context);
    final steps = _day['steps'] as int;
    final entries = dailyRaceLimit - _raceAttempts.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _homeTeam(),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    const StrideIcon(Icons.directions_walk, size: 44),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Today’s steps',
                            style: theme.textTheme.labelLarge?.copyWith(
                              color: strideMuted,
                            ),
                          ),
                          Text(
                            strideNumber(steps),
                            style: theme.textTheme.headlineSmall,
                          ),
                        ],
                      ),
                    ),
                    const Text(
                      '10,000 goal',
                      style: TextStyle(color: strideMuted),
                    ),
                  ],
                ),
                const SizedBox(height: 13),
                LinearProgressIndicator(
                  value: (steps / 10000).clamp(0, 1).toDouble(),
                ),
                const SizedBox(height: 9),
                Text(
                  '${strideNumber(_player['lifetime'] as int)} lifetime steps',
                  style: const TextStyle(color: strideMuted),
                ),
                if (steps >= 10000 &&
                    !_claimedMissions.contains(DailyMission.walk10000.name))
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _run(
                            () => _store!.claimMission(
                              DailyMission.walk10000,
                              DateTime.now(),
                            ),
                          ),
                    child: const Text('Claim 10,000-step reward'),
                  ),
                if (steps >= 30000)
                  const Text(
                    'Daily XP limit reached. Steps still count toward gates.',
                  ),
                if (!_debug) ...[
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : () => _run(_connectOrSync),
                    icon: const Icon(Icons.sync),
                    label: Text(
                      _player['health_connected'] == 1
                          ? 'Sync steps'
                          : 'Connect health data',
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: const StrideIcon(Icons.calendar_month_outlined),
            title: const Text('Step calendar'),
            subtitle: const Text('Daily totals by month'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => StepCalendar(
                  today: DateTime.now(),
                  started: DateTime.parse(_player['created_day'] as String),
                  readMonth: _store!.stepsInMonth,
                ),
              ),
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: const StrideIcon(Icons.flag_outlined, color: strideAmber),
            title: const Text('Daily races'),
            subtitle: Text('$entries of $dailyRaceLimit entries left'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => setState(() => _screen = 1),
          ),
        ),
        Card(
          child: ListTile(
            leading: const StrideIcon(Icons.checklist),
            title: const Text('Missions'),
            subtitle: Text('$_streak-day walking streak'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => setState(() => _screen = 5),
          ),
        ),
      ],
    );
  }

  int _stock(Crop crop) => _gardenStock[crop] ?? 0;

  Widget _garden() {
    final id = _player['active'] as String;
    return GardenPanel(
      stock: _gardenStock,
      plants: _gardenPlants,
      umaName: umaById(id).name,
      stepsToFind:
          walkingFindInterval -
          (_player['lifetime'] as int) % walkingFindInterval,
      carrotQuarters: _owned[id]!['carrot_quarters'] as int,
      busy: _busy,
      onPlant: (slot, crop) =>
          _run(() => _store!.plant(slot, crop, DateTime.now())),
      onHarvest: (plant) => _run(() => _store!.harvest(plant, DateTime.now())),
      onFeed: (crop) => _run(() => _store!.feedTrainingFood(id, crop)),
    );
  }

  Widget _races() {
    final uma = umaById(_player['active'] as String);
    final owned = _owned[uma.id]!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: _busy || _debug
              ? null
              : () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          OnlineRaceScreen(umaName: uma.name, store: _store!),
                    ),
                  );
                  if (mounted) await _run(() async {});
                },
          icon: const Icon(Icons.people_outline),
          label: const Text('Race a friend'),
        ),
        const SizedBox(height: 10),
        RaceMenu(
          umaName: uma.name,
          aptitudes: aptitudeGrades(
            uma.id,
            owned['aptitude_grades'] as String?,
          ),
          power: power([for (final stat in statKeys) owned[stat] as int]),
          attempts: [
            for (final attempt in _raceAttempts)
              (
                tier: RaceTier.values.byName(attempt['tier'] as String),
                umaName: umaById(attempt['uma_id'] as String).name,
                places: (attempt['places'] as String).replaceAll(',', ' → '),
              ),
          ],
          busy: _busy,
          food: _raceFood,
          foodStock: {
            for (final crop in Crop.values)
              if (!crop.isTrainingFood && _stock(crop) > 0) crop: _stock(crop),
          },
          onFood: (crop) => setState(() => _raceFood = crop),
          onEnter: (tier) => _run(() async {
            final result = await _store!.enterRace(
              tier,
              DateTime.now(),
              food: _raceFood,
            );
            _raceFood = null;
            if (!mounted) return;
            await Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => RaceReplay(result: result),
              ),
            );
          }),
        ),
      ],
    );
  }

  Widget _stable() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Team', style: Theme.of(context).textTheme.titleLarge),
      const SizedBox(height: 12),
      _team(),
      const SizedBox(height: 10),
      Text('Collection', style: Theme.of(context).textTheme.titleLarge),
      _collection(),
    ],
  );

  Future<void> _connectOrSync() async {
    if (_player['health_connected'] != 1) {
      await _source.connect();
      await _store!.db.update('Player', {'health_connected': 1});
      await _refresh();
    }
    await _sync();
  }

  Widget _team() => Column(
    children: [
      for (final slot in ['active', 'bench1', 'bench2'])
        Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: DropdownButtonFormField<String>(
            isExpanded: true,
            key: ValueKey('$slot-${_player[slot]}'),
            initialValue: _player[slot] as String? ?? '',
            decoration: InputDecoration(
              labelText: switch (slot) {
                'active' => 'Active · 100% XP',
                'bench1' => 'Bench 1 · 25% XP',
                _ => 'Bench 2 · 25% XP',
              },
            ),
            items: [
              if (slot != 'active')
                const DropdownMenuItem(value: '', child: Text('Empty')),
              for (final id in _owned.keys)
                if (slot == 'active' || id != _player['active'])
                  DropdownMenuItem(
                    value: id,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            umaById(id).name,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _rarityBadge(umaById(id).rarity),
                      ],
                    ),
                  ),
            ],
            onChanged: _busy
                ? null
                : (id) => _run(() async {
                    if (!_debug && _player['health_connected'] == 1)
                      await _sync();
                    await _store!.assign(slot, id == '' ? null : id);
                  }),
          ),
        ),
    ],
  );

  Widget _recruit() {
    final gates = _player['gates'] as int;
    final starter = nextStarterRecruit(_owned.keys);
    final lifetime = _player['lifetime'] as int;
    final remaining = gateInterval - lifetime % gateInterval;
    final locked = catalog
        .where((uma) => !uma.retired && !_owned.containsKey(uma.id))
        .length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StrideBanner(
          title: '$gates ${gates == 1 ? 'gate' : 'gates'} available',
          caption: 'Recruitment',
          icon: Icons.door_front_door_outlined,
          accent: strideAmber,
          footer: Text(
            starter != null
                ? 'Next guaranteed recruit · ${starter.name}'
                : locked == 0
                ? 'Your stable is complete.'
                : '$locked Umas left to recruit',
          ),
        ),
        const SizedBox(height: 14),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(17),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Next gate',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  '${strideNumber(remaining)} steps to go',
                  style: const TextStyle(color: strideMuted),
                ),
                const SizedBox(height: 11),
                LinearProgressIndicator(
                  value: (lifetime % gateInterval) / gateInterval,
                ),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed: _busy || gates == 0 || locked == 0
                      ? null
                      : _openGate,
                  icon: const Icon(Icons.key_outlined),
                  label: const Text('Open 1 gate'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _collection() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 9),
        child: Text(
          '${_owned.length} of ${catalog.where((uma) => !uma.retired || _owned.containsKey(uma.id)).length} collected',
          style: const TextStyle(color: strideMuted),
        ),
      ),
      for (final uma in catalog.where(
        (uma) => !uma.retired || _owned.containsKey(uma.id),
      ))
        Card(
          child: ListTile(
            leading: uma.artAsset != null
                ? _UmaArt(uma.artAsset!, width: 40, height: 48)
                : StrideIcon(
                    _owned.containsKey(uma.id)
                        ? Icons.badge_outlined
                        : Icons.lock_outline,
                    color: _rarityColor(uma.rarity),
                  ),
            title: Text(uma.name),
            subtitle: Text(
              _owned.containsKey(uma.id)
                  ? 'Level ${_owned[uma.id]!['level']}'
                  : 'Locked',
            ),
            trailing: _rarityBadge(uma.rarity),
            onTap: () => _details(uma),
          ),
        ),
    ],
  );

  Widget _missions() => Column(
    children: [
      ListTile(
        title: Text('$_streak-day streak'),
        subtitle: const Text('Reach 10,000 steps daily to keep your streak.'),
      ),
      for (final mission in DailyMission.values)
        Builder(
          builder: (context) {
            final progress = mission.progress(_day, _raceAttempts.length);
            final claimed = _claimedMissions.contains(mission.name);
            final complete = progress >= mission.goal;
            return Card(
              child: ListTile(
                title: Text(mission.label),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      LinearProgressIndicator(
                        value: (progress / mission.goal).clamp(0, 1).toDouble(),
                        semanticsLabel: mission.label,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        claimed
                            ? 'Reward claimed'
                            : '${strideNumber(progress.clamp(0, mission.goal))} / ${strideNumber(mission.goal)}',
                      ),
                      Text(mission.reward),
                      if (complete && !claimed)
                        FilledButton.tonal(
                          onPressed: _busy
                              ? null
                              : () => _run(
                                  () => _store!.claimMission(
                                    mission,
                                    DateTime.now(),
                                  ),
                                ),
                          child: const Text('Claim reward'),
                        ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
    ],
  );

  Widget _settings() => Column(
    children: [
      if (!_debug)
        ListTile(
          title: const Text('Health data'),
          subtitle: const Text('Step totals stay on this device.'),
          trailing: TextButton(
            onPressed: _busy
                ? null
                : () => _run(() async {
                    await _source.connect();
                    await _store!.db.update('Player', {'health_connected': 1});
                    await _refresh();
                    await _sync();
                  }),
            child: const Text('Connect'),
          ),
        ),
      if (kDebugMode)
        SwitchListTile(
          title: const Text('Debug Mode'),
          subtitle: const Text('Uses a separate local save'),
          value: _debug,
          onChanged: _busy
              ? null
              : (value) => _run(() async {
                  final next = await GameStore.open(value);
                  final old = _store!;
                  _store = next;
                  _debug = value;
                  await old.close();
                }),
        ),
      if (_debug)
        for (final steps in [1000, 5000, 10000])
          ListTile(
            title: Text('Add $steps fake steps'),
            trailing: IconButton(
              icon: const Icon(Icons.add_circle_outline),
              onPressed: _busy
                  ? null
                  : () => _run(() async {
                      final now = DateTime.now();
                      final day = await _store!.log(_store!.db, dayKey(now));
                      final result = await _store!.credit(
                        now,
                        (day['steps'] as int) + steps,
                        now,
                        debug: true,
                      );
                      await _showLevels(result.events);
                      _showWalkingFinds(result.finds);
                    }),
            ),
          ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final ready = _player.isNotEmpty && _owned.isNotEmpty;
    return Scaffold(
      appBar: AppBar(
        title: Text(_screen == 0 ? 'Carrot Stride' : _labels[_screen]),
        leading: _screen >= _icons.length
            ? BackButton(onPressed: () => setState(() => _screen = 0))
            : null,
        actions: [
          if (ready)
            Center(
              child: StridePill(
                '${_player['gates']} gates',
                color: strideAmber,
                icon: Icons.key_outlined,
              ),
            ),
          if (ready)
            IconButton(
              icon: const Icon(Icons.settings_outlined),
              tooltip: 'Settings',
              onPressed: () => setState(() => _screen = 6),
            ),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            if (_busy) const LinearProgressIndicator(),
            if (_debug) const Text('DEBUG SAVE'),
            if (_error != null)
              Padding(padding: const EdgeInsets.all(12), child: Text(_error!)),
            if (ready)
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                  children: [
                    switch (_screen) {
                      0 => _home(),
                      1 => _races(),
                      2 => _stable(),
                      3 => _recruit(),
                      4 => _garden(),
                      5 => _missions(),
                      _ => _settings(),
                    },
                  ],
                ),
              ),
          ],
        ),
      ),
      bottomNavigationBar: ready
          ? NavigationBar(
              selectedIndex: _screen < _icons.length ? _screen : 0,
              onDestinationSelected: (index) => setState(() => _screen = index),
              labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
              destinations: [
                for (var i = 0; i < _icons.length; i++)
                  NavigationDestination(
                    icon: Icon(_icons[i]),
                    label: _labels[i],
                  ),
              ],
            )
          : null,
    );
  }
}

class _UmaArt extends StatelessWidget {
  const _UmaArt(this.asset, {required this.width, required this.height});

  final String asset;
  final double width, height;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(12),
    child: Image.asset(
      asset,
      width: width,
      height: height,
      fit: BoxFit.contain,
      cacheHeight: (height * MediaQuery.devicePixelRatioOf(context)).round(),
      excludeFromSemantics: true,
    ),
  );
}

class _Reveal extends StatefulWidget {
  const _Reveal({required this.title, required this.pages});
  final String title;
  final List<({Color color, String title, String subtitle})> pages;

  @override
  State<_Reveal> createState() => _RevealState();
}

class _RevealState extends State<_Reveal> {
  int index = 0;
  @override
  Widget build(BuildContext context) {
    final page = widget.pages[index];
    final last = index == widget.pages.length - 1;
    return AlertDialog(
      title: Text(widget.title),
      content: AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        transitionBuilder: (child, animation) => FadeTransition(
          opacity: animation,
          child: ScaleTransition(scale: animation, child: child),
        ),
        child: Column(
          key: ValueKey(index),
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.stars, size: 58, color: page.color),
            Text(
              page.title,
              textAlign: TextAlign.center,
              style: TextStyle(color: page.color, fontWeight: FontWeight.bold),
            ),
            Text(page.subtitle, textAlign: TextAlign.center),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Close'),
        ),
        if (!last)
          FilledButton(
            onPressed: () => setState(() => index++),
            child: Text('Next · ${index + 1}/${widget.pages.length}'),
          ),
      ],
    );
  }
}
