import 'dart:async';
import 'package:flutter/foundation.dart';
// Keep compatibility with Flutter releases before Material moved packages.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'online_screen.dart';
import 'garden.dart';
import 'career_screen.dart';
import 'garden_screen.dart';
import 'race_screen.dart';
import 'races.dart';
import 'rules.dart';
import 'steps.dart';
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
  Map<Crop, int> _gardenStock = {};
  List<GardenPlant> _gardenPlants = [];
  Crop? _raceFood;
  int _streak = 0, _screen = 0;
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
    final plots = await store.garden();
    final owned = {
      for (final row in await store.db.query('Uma')) row['id'] as String: row,
    };
    _now = now;
    _player = player;
    _day = day;
    _streak = streak;
    _raceAttempts = attempts;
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
        rejected = rejected || result.rejected;
      }
    } catch (error) {
      failure = error;
    }
    await _showLevels(events);
    if (failure != null) throw failure;
    if (rejected)
      _error =
          'Skipped an unusually large step increase. Check your health data and sync again later.';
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
              subtitle:
                  '+${event.points} upgrade points · Spend them in Collection',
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
      builder: (_) => _Reveal(
        title: 'Recruitment gate',
        pages: [
          (
            color: _rarityColor(uma.rarity),
            title: uma.name,
            subtitle: 'New Uma unlocked',
          ),
        ],
      ),
    );
  });

  Color _rarityColor(Rarity rarity) => switch (rarity) {
    Rarity.r => const Color(0xffe6a483),
    Rarity.sr => const Color(0xffa7c7df),
    Rarity.ssr => strideAmber,
  };

  void _details(Uma uma) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (context) => StatefulBuilder(
          builder: (context, update) {
            final current = _owned[uma.id];
            final points = current?['points'] as int? ?? 0;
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
                  Text(
                    uma.rarity.name.toUpperCase(),
                    style: TextStyle(
                      color: _rarityColor(uma.rarity),
                      fontSize: 24,
                    ),
                  ),
                  Text(
                    current == null
                        ? 'Unowned · Base stats'
                        : 'Level ${current['level']} · $points upgrade points',
                  ),
                  Text('Power ${power(stats)} · Rank ${rank(power(stats))}'),
                  if (current != null) ...[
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
                    if (current != null)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton(
                          onPressed: points == 0 || stats[i] >= uma.statCap
                              ? null
                              : () async {
                                  await _run(
                                    () => _store!.upgradeStat(
                                      uma.id,
                                      statKeys[i],
                                    ),
                                  );
                                  if (context.mounted) update(() {});
                                },
                          child: Text('+1 ${statKeys[i].toUpperCase()}'),
                        ),
                      ),
                  ],
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _home() {
    final theme = Theme.of(context);
    final uma = umaById(_player['active'] as String);
    final owned = _owned[uma.id]!;
    final level = owned['level'] as int;
    final xp = (owned['xp_quarters'] as int) ~/ 4;
    final steps = _day['steps'] as int;
    final entries = dailyRaceLimit - _raceAttempts.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StrideBanner(
          title: uma.name,
          caption: 'Active Uma',
          illustrated: uma.artAsset == null,
          showPageBackground: uma.artAsset != null,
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
                  value: (xp / xpNeeded).clamp(0, 1).toDouble(),
                  backgroundColor: Colors.black54,
                ),
              ),
              const SizedBox(height: 6),
              Text('${strideNumber(xp)} / ${strideNumber(xpNeeded)} XP'),
              const SizedBox(height: 8),
              FilledButton.tonal(
                onPressed: () => _details(uma),
                child: const Text('Stats & upgrades'),
              ),
            ],
          ),
        ),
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
                  DropdownMenuItem(value: id, child: Text(umaById(id).name)),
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
            locked == 0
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
            trailing: StridePill(
              uma.rarity.name.toUpperCase(),
              color: _rarityColor(uma.rarity),
            ),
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
      for (final (label, progress, goal) in [
        ('Walk 3,000 steps', _day['steps'] as int, 3000),
        ('Walk 6,000 steps', _day['steps'] as int, 6000),
        ('Walk 10,000 steps', _day['steps'] as int, 10000),
        ('Level up Umas twice', _day['levels'] as int, 2),
        ('Earn 5 Uma levels', _day['levels'] as int, 5),
        ('Enter a daily race', _raceAttempts.length, 1),
        ('Enter 3 daily races', _raceAttempts.length, 3),
      ])
        Card(
          child: ListTile(
            title: Text(label),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  LinearProgressIndicator(
                    value: (progress / goal).clamp(0, 1).toDouble(),
                    semanticsLabel: label,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    progress >= goal
                        ? 'Complete'
                        : '${strideNumber(progress)} / ${strideNumber(goal)}',
                  ),
                ],
              ),
            ),
          ),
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
                    }),
            ),
          ),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final ready = _player.isNotEmpty && _owned.isNotEmpty;
    final homeArt = ready && _screen == 0
        ? umaById(_player['active'] as String).artAsset
        : null;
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
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (homeArt != null)
              IgnorePointer(
                child: FractionallySizedBox(
                  alignment: Alignment.topRight,
                  widthFactor: .72,
                  child: Opacity(
                    opacity: .8,
                    child: Image.asset(
                      homeArt,
                      alignment: Alignment.topRight,
                      fit: BoxFit.contain,
                      excludeFromSemantics: true,
                    ),
                  ),
                ),
              ),
            Column(
              children: [
                if (_busy) const LinearProgressIndicator(),
                if (_debug) const Text('DEBUG SAVE'),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.all(12),
                    child: Text(_error!),
                  ),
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
