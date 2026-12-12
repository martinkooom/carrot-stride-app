import 'dart:async';

import 'package:flutter/foundation.dart';
// Keep compatibility with Flutter releases before Material moved packages.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'online_screen.dart';
import 'app_updates.dart';
import 'leaderboard_screen.dart';
import 'team_cup_screen.dart';
import 'garden.dart';
import 'aptitudes.dart';
import 'missions.dart';
import 'recruit_reveal.dart';
import 'career_screen.dart';
import 'garden_screen.dart';
import 'home_uma_card.dart';
import 'race_screen.dart';
import 'races.dart';
import 'rules.dart';
import 'steps.dart';
import 'skills.dart';
import 'step_calendar.dart';
import 'stride_ui.dart';
import 'store.dart';
import 'uma_needs.dart';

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
  StepMode get _stepMode =>
      StepMode.values[_player['health_connected'] as int? ?? 0];
  bool get _hasStepTracking => !_debug && _stepMode != StepMode.none;
  GameStore? _store;
  GameRow _player = {}, _day = {};
  Map<String, GameRow> _owned = {};
  List<GameRow> _raceAttempts = [];
  Set<String> _claimedMissions = {};
  final _umaNeeds = ValueNotifier<Map<String, UmaNeedProgress>>({});
  Map<Crop, int> _gardenStock = {};
  List<GardenPlant> _gardenPlants = [];
  Crop? _raceFood;
  int _streak = 0, _screen = 0;
  String _homeSlot = 'active';
  bool _collectionTab = false, _showLocked = false, _friendTab = false;
  bool _debug = false, _busy = false;
  String? _error;
  ApkUpdate? _update;
  DateTime? _lastUpdateCheck;
  bool _checkingUpdate = false;
  String? _updateStatus;
  String? _installedVersion;
  String? _promptedUpdateVersion;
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
        if (_hasStepTracking) await _sync();
      }),
    );
    unawaited(_checkForUpdate());
    _timer = Timer.periodic(const Duration(minutes: 2), (_) {
      if (_hasStepTracking &&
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
    if (state == AppLifecycleState.resumed) unawaited(_checkForUpdate());
    if (state == AppLifecycleState.resumed && _store != null) {
      unawaited(
        _run(() async {
          if (_hasStepTracking) await _sync();
        }),
      );
    }
  }

  Future<void> _checkForUpdate({bool manual = false}) async {
    if (!mounted ||
        _checkingUpdate ||
        defaultTargetPlatform != TargetPlatform.android)
      return;
    final now = DateTime.now();
    if (!manual &&
        _lastUpdateCheck != null &&
        now.difference(_lastUpdateCheck!) < const Duration(hours: 6))
      return;
    _lastUpdateCheck = now;
    setState(() {
      _checkingUpdate = true;
      _updateStatus = null;
    });
    try {
      final installed = _installedVersion ??= await installedAndroidVersion();
      if (installed == null)
        throw StateError('Could not read the app version.');
      _update = await checkForApkUpdate(installed);
      if (manual && _update == null)
        _updateStatus = 'You have the latest version.';
    } catch (_) {
      if (manual) _updateStatus = 'Could not check for updates. Try again.';
    } finally {
      if (mounted) {
        setState(() => _checkingUpdate = false);
        if (!manual) unawaited(_maybeShowUpdatePrompt());
      }
    }
  }

  Future<void> _maybeShowUpdatePrompt() async {
    final update = _update;
    if (!mounted ||
        update == null ||
        _busy ||
        _screen != 0 ||
        _promptedUpdateVersion == update.version ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    _promptedUpdateVersion = update.version;
    final download = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        icon: const Icon(Icons.system_update_outlined),
        title: Text('Update to v${update.version}'),
        content: const Text(
          'Download the latest Carrot Stride APK, then confirm the update in Android. Your progress stays on this device.',
        ),
        actions: [
          TextButton.icon(
            icon: const Icon(Icons.schedule, size: 18),
            onPressed: () => Navigator.pop(context, false),
            label: const Text('Later'),
          ),
          FilledButton.icon(
            icon: const Icon(Icons.download_rounded, size: 18),
            onPressed: () => Navigator.pop(context, true),
            label: const Text('Download update'),
          ),
        ],
      ),
    );
    if (mounted && download == true) await _downloadUpdate(update);
  }

  Future<void> _downloadUpdate(ApkUpdate update) async {
    try {
      await openApkUpdate(update);
    } catch (_) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Could not open the APK download.')),
      );
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _umaNeeds.dispose();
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
    final umaNeeds = await store.umaNeedsOn(now);
    final plots = await store.garden();
    final owned = {
      for (final row in await store.db.query('Uma')) row['id'] as String: row,
    };
    if (!mounted) return;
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
    _umaNeeds.value = umaNeeds;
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
      if (mounted) {
        setState(() => _busy = false);
        unawaited(_maybeShowUpdatePrompt());
      }
    }
  }

  Future<void> _sync({bool resumePhone = true}) async {
    final store = _store!;
    final now = DateTime.now();
    final events = <LevelEvent>[];
    final finds = <Crop, int>{};
    var rejected = false;
    Object? failure;
    try {
      final phone = _stepMode == StepMode.phone
          ? await _source.phoneTotals(resume: resumePhone)
          : null;
      for (var offset = -6; offset <= 0; offset++) {
        final day = calendarDay(now, offset);
        if (dayKey(day).compareTo(_player['created_day'] as String) < 0)
          continue;
        final total = phone == null
            ? await _source.read(day, now)
            : phone[dayKey(day)];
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
      _error = 'Skipped an unusually large step increase. Sync again later.';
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

  void _details(Uma uma, {bool training = false}) {
    var section = training ? 'training' : 'overview';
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
            final skill = umaSkills[uma.id];
            return Scaffold(
              appBar: AppBar(title: Text(uma.name)),
              body: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  if (uma.artAsset case final String art) ...[
                    Center(child: _UmaArt(art, width: 96, height: 144)),
                    const SizedBox(height: 8),
                  ],
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      _rarityBadge(uma.rarity),
                      StridePill(
                        current == null
                            ? 'Unowned'
                            : 'Level ${current['level']}',
                      ),
                      StridePill(
                        'Power ${power(stats)} · Rank ${rank(power(stats))}',
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  StrideTabs(
                    icons: const {
                      'overview': Icons.insights,
                      'training': Icons.fitness_center,
                      'aptitudes': Icons.track_changes,
                    },
                    options: {
                      'overview': 'Overview',
                      if (current != null) 'training': 'Training',
                      'aptitudes': 'Aptitudes',
                    },
                    selected: section,
                    onChanged: (value) => update(() => section = value),
                  ),
                  const SizedBox(height: 12),
                  if (section == 'aptitudes') ...[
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
                                  () =>
                                      _store!.upgradeAptitude(uma.id, aptitude),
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
                  ],
                  if (section == 'overview' && skill != null)
                    Card(
                      child: ListTile(
                        leading: const StrideIcon(Icons.auto_awesome_outlined),
                        title: Text(skill.name),
                        subtitle: Text(
                          '${skill.description}\n${bondLevel(current?['bond_steps'] as int? ?? 0) >= skillBondLevel ? 'Unlocked · Daily races' : 'Unlock at Bond $skillBondLevel'}',
                        ),
                      ),
                    ),
                  if (section == 'training' &&
                      current != null &&
                      selectedFocus != null) ...[
                    DropdownButtonFormField<TrainingFocus>(
                      isExpanded: true,
                      key: ValueKey((
                        current['training_focus'],
                        current['training_next'],
                      )),
                      initialValue: selectedFocus,
                      decoration: const InputDecoration(
                        labelText: 'Training focus',
                        prefixIcon: Icon(Icons.fitness_center),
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
                          if (_hasStepTracking) await _sync();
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
                            icon: statSymbols[i].$1,
                            color: statSymbols[i].$2,
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Once a stat reaches its cap, its points go to other stats.',
                    ),
                    const SizedBox(height: 12),
                    BondGauge(
                      steps: current['bond_steps'] as int,
                      halfRemainder: current['bond_half_remainder'] as int,
                    ),
                  ],
                  if (section == 'overview' && current != null) ...[
                    const SizedBox(height: 12),
                    AnimatedBuilder(
                      animation: _umaNeeds,
                      builder: (_, _) => _umaNeedCard(
                        uma,
                        onClaimed: () {
                          if (context.mounted) update(() {});
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.tonalIcon(
                      icon: const Icon(Icons.emoji_events_outlined),
                      label: const Text('Career & trophies'),
                      onPressed: () async {
                        final trophies = await _store!.careerTrophies(uma.id);
                        final cupBadge = await _store!.hasCupBadge(uma.id);
                        if (!context.mounted) return;
                        await Navigator.of(context).push(
                          MaterialPageRoute<void>(
                            builder: (_) => CareerScreen(
                              name: uma.name,
                              halfSteps: current['milestone_half_steps'] as int,
                              trophies: trophies,
                              cupBadge: cupBadge,
                            ),
                          ),
                        );
                      },
                    ),
                  ],
                  if (section == 'overview')
                    for (var i = 0; i < statKeys.length; i++) ...[
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Icon(
                            statSymbols[i].$1,
                            color: statSymbols[i].$2,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              '${statKeys[i].toUpperCase()}  ${stats[i]} / ${uma.statCap}',
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 5),
                      LinearProgressIndicator(
                        value: stats[i] / uma.statCap,
                        color: statSymbols[i].$2,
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

  Widget _umaNeedCard(Uma uma, {VoidCallback? onClaimed}) {
    final need = dailyUmaNeed(uma.id, _now);
    final entry = _umaNeeds.value[uma.id];
    final progress = entry?.progress ?? 0;
    final claimed = entry?.claimed ?? false;
    final complete = progress >= need.goal;
    final owned = _owned[uma.id]!;
    final currentBond =
        2 * (owned['bond_steps'] as int) +
        (owned['bond_half_remainder'] as int);
    final rewardHalfSteps = (2 * bondTargets.last - currentBond).clamp(
      0,
      2 * umaNeedBondReward,
    );
    final reward =
        '${strideNumber(rewardHalfSteps ~/ 2)}'
        '${rewardHalfSteps.isOdd ? '.5' : ''}';
    final day = _now;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(
                  switch (need) {
                    UmaNeed.walk => Icons.directions_walk,
                    UmaNeed.train => Icons.fitness_center,
                    UmaNeed.meal => Icons.restaurant,
                    UmaNeed.race => Icons.flag_rounded,
                  },
                  color: strideMint,
                  size: 21,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Daily need · ${need.title}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(need.instruction),
            if (need.goal > 1) ...[
              const SizedBox(height: 8),
              LinearProgressIndicator(value: progress / need.goal),
              const SizedBox(height: 4),
              Text(
                '${strideNumber(progress)} / ${strideNumber(need.goal)} steps',
              ),
            ],
            const SizedBox(height: 8),
            Text(
              claimed
                  ? 'Bond reward claimed'
                  : rewardHalfSteps == 0
                  ? 'Bond is maxed out'
                  : 'Reward · +$reward bond steps',
            ),
            if (!claimed && complete && rewardHalfSteps > 0) ...[
              const SizedBox(height: 8),
              FilledButton.tonalIcon(
                icon: const Icon(Icons.favorite_border, size: 18),
                onPressed: _busy
                    ? null
                    : () async {
                        await _run(() async {
                          final now = DateTime.now();
                          if (dayKey(now) != dayKey(day)) {
                            throw StateError('A new daily need is ready.');
                          }
                          await _store!.claimUmaNeed(uma.id, now);
                        });
                        onClaimed?.call();
                      },
                label: const Text('Claim bond'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _homeTeam() {
    final slots = [
      for (final slot in teamSlots)
        if (_player[slot] is String) slot,
    ];
    final selected = slots.contains(_homeSlot) ? _homeSlot : 'active';
    final index = slots.indexOf(selected);
    final uma = umaById(_player[selected] as String);
    final owned = _owned[uma.id]!;
    var drag = 0.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (slots.length > 1) ...[
          StrideTabs(
            icons: const {
              'active': Icons.star_outline,
              'bench1': Icons.looks_one_outlined,
              'bench2': Icons.looks_two_outlined,
            },
            selected: selected,
            onChanged: (slot) => setState(() => _homeSlot = slot),
            options: {
              for (final slot in slots)
                slot: switch (slot) {
                  'active' => 'Active',
                  'bench1' => 'Bench 1',
                  _ => 'Bench 2',
                },
            },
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
          child: HomeUmaCard(
            uma: uma,
            progress: owned,
            active: selected == 'active',
            onTraining: () => _details(uma, training: true),
          ),
        ),
        const SizedBox(height: 8),
        _umaNeedCard(uma),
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
        if (_update case final ApkUpdate update)
          Card(
            child: ListTile(
              leading: const StrideIcon(Icons.system_update_outlined),
              title: Text('Update v${update.version} available'),
              trailing: const Icon(Icons.download_outlined),
              onTap: () => _downloadUpdate(update),
            ),
          ),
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
                  TextButton.icon(
                    icon: const Icon(Icons.redeem, size: 18),
                    onPressed: _busy
                        ? null
                        : () => _run(
                            () => _store!.claimMission(
                              DailyMission.walk10000,
                              DateTime.now(),
                            ),
                          ),
                    label: const Text('Claim 10,000-step reward'),
                  ),
                if (steps >= 30000)
                  const Text(
                    'Daily XP limit reached. Steps still count toward gates.',
                  ),
                if (!_debug) ...[
                  const SizedBox(height: 12),
                  FilledButton.tonalIcon(
                    onPressed: _busy ? null : _connectOrSync,
                    icon: const Icon(Icons.sync),
                    label: Text(
                      _hasStepTracking ? 'Sync steps' : 'Set up step tracking',
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        Card(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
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
              const Divider(height: 1, indent: 16, endIndent: 16),
              ListTile(
                leading: const StrideIcon(
                  Icons.flag_outlined,
                  color: strideAmber,
                ),
                title: const Text('Daily races'),
                subtitle: Text('$entries of $dailyRaceLimit entries left'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => setState(() => _screen = 1),
              ),
              const Divider(height: 1, indent: 16, endIndent: 16),
              ListTile(
                leading: const StrideIcon(Icons.checklist),
                title: const Text('Missions'),
                subtitle: Text('$_streak-day walking streak'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => setState(() => _screen = 5),
              ),
              if (!_debug) ...[
                const Divider(height: 1, indent: 16, endIndent: 16),
                ListTile(
                  leading: const StrideIcon(Icons.leaderboard_outlined),
                  title: const Text('Leaderboard'),
                  subtitle: const Text('Lifetime steps and best Uma'),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _busy ? null : _openLeaderboard,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  int _stock(Crop crop) => _gardenStock[crop] ?? 0;

  void _openLeaderboard() {
    final ranked =
        [
          for (final entry in _owned.entries)
            (
              name: umaById(entry.key).name,
              level: entry.value['level'] as int,
              stats: {
                for (final stat in statKeys) stat: entry.value[stat] as int,
              },
              power: power([
                for (final stat in statKeys) entry.value[stat] as int,
              ]),
            ),
        ]..sort((a, b) {
          final byPower = b.power.compareTo(a.power);
          return byPower == 0 ? b.level.compareTo(a.level) : byPower;
        });
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => LeaderboardScreen(
          store: _store!,
          steps: _player['lifetime'] as int,
          bestUma: ranked.first,
        ),
      ),
    );
  }

  Widget _garden() {
    return GardenPanel(
      stock: _gardenStock,
      plants: _gardenPlants,
      teamBoosts: {
        for (final id in equippedUmaIds(_player))
          id: _owned[id]!['carrot_quarters'] as int,
      },
      stepsToFind:
          walkingFindInterval -
          (_player['lifetime'] as int) % walkingFindInterval,
      busy: _busy,
      onPlant: (slot, crop) =>
          _run(() => _store!.plant(slot, crop, DateTime.now())),
      onHarvest: (plant) => _run(() => _store!.harvest(plant, DateTime.now())),
      onFeed: (crop) => _run(() => _store!.feedTrainingFood(crop)),
    );
  }

  Widget _races() {
    final uma = umaById(_player['active'] as String);
    final owned = _owned[uma.id]!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StrideTabs(
          options: const {false: 'Daily races', true: 'Race a friend'},
          icons: const {false: Icons.flag_outlined, true: Icons.people_outline},
          selected: _friendTab,
          onChanged: (value) => setState(() => _friendTab = value),
        ),
        const SizedBox(height: 12),
        if (!_friendTab)
          Card(
            child: ListTile(
              leading: const StrideIcon(
                Icons.emoji_events_outlined,
                color: strideAmber,
              ),
              title: const Text('Starter Cup'),
              subtitle: const Text('Classic and Grand Circuit · Three Umas'),
              trailing: const Icon(Icons.chevron_right),
              onTap: _busy
                  ? null
                  : () async {
                      await Navigator.of(context).push(
                        MaterialPageRoute<void>(
                          builder: (_) => TeamCupScreen(
                            store: _store!,
                            team: equippedUmaIds(_player),
                            stats: _owned,
                          ),
                        ),
                      );
                      if (mounted) await _run(() async {});
                    },
            ),
          ),
        if (_friendTab)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Friend race rooms',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _debug
                        ? 'Switch to your main save to race online.'
                        : 'Host a room or join a friend with their code.',
                  ),
                  const SizedBox(height: 12),
                  FilledButton.icon(
                    onPressed: _busy || _debug
                        ? null
                        : () async {
                            await Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) =>
                                    OnlineRaceScreen(uma: uma, store: _store!),
                              ),
                            );
                            if (mounted) await _run(() async {});
                          },
                    icon: const Icon(Icons.people_outline),
                    label: const Text('Open friend races'),
                  ),
                ],
              ),
            ),
          )
        else
          RaceMenu(
            umaName: uma.name,
            day: _now,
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
                  distance: raceDistanceNames(attempt['distance'] as String?),
                  places: (attempt['places'] as String).replaceAll(',', ' → '),
                ),
            ],
            busy: _busy,
            food: _raceFood,
            foodStock: {
              for (final crop in Crop.values)
                if (!crop.isTrainingFood && _stock(crop) > 0)
                  crop: _stock(crop),
            },
            onFood: (crop) => setState(() => _raceFood = crop),
            onEnter: (tier) => _run(() async {
              final now = DateTime.now();
              if (dayKey(now) != dayKey(_now)) {
                throw StateError(
                  'The daily schedule just changed. Choose a race from the new schedule.',
                );
              }
              final result = await _store!.enterRace(
                tier,
                now,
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
      StrideTabs(
        options: const {false: 'Team', true: 'Collection'},
        icons: const {
          false: Icons.groups_outlined,
          true: Icons.collections_bookmark_outlined,
        },
        selected: _collectionTab,
        onChanged: (value) => setState(() => _collectionTab = value),
      ),
      const SizedBox(height: 12),
      if (_collectionTab) _collection() else _team(),
    ],
  );

  Future<void> _connectOrSync() async {
    if (_hasStepTracking) {
      await _run(_sync);
    } else {
      await _chooseStepSource();
    }
  }

  Future<void> _chooseStepSource() async {
    final mode = await showModalBottomSheet<StepMode>(
      context: context,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 12),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (defaultTargetPlatform == TargetPlatform.android)
                ListTile(
                  leading: const StrideIcon(Icons.directions_walk),
                  title: const Text('Phone sensor'),
                  subtitle: const Text('Count steps directly as you walk.'),
                  trailing: _stepMode == StepMode.phone
                      ? const Icon(Icons.check)
                      : null,
                  onTap: () => Navigator.pop(context, StepMode.phone),
                ),
              ListTile(
                leading: const StrideIcon(Icons.monitor_heart_outlined),
                title: Text(
                  defaultTargetPlatform == TargetPlatform.android
                      ? 'Health Connect'
                      : 'Apple Health',
                ),
                subtitle: const Text(
                  'Import steps already recorded by your health app.',
                ),
                trailing: _stepMode == StepMode.health
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.pop(context, StepMode.health),
              ),
              if (_hasStepTracking)
                ListTile(
                  leading: const StrideIcon(Icons.pause),
                  title: const Text('Pause tracking'),
                  onTap: () => Navigator.pop(context, StepMode.none),
                ),
            ],
          ),
        ),
      ),
    );
    if (mode == null || !mounted) return;
    await _run(() async {
      final store = _store!;
      if (mode == StepMode.phone) {
        final today = DateTime.now();
        final log = await store.log(store.db, dayKey(today));
        await _source.startPhone(today, log['steps'] as int);
      } else {
        if (mode == StepMode.health) await _source.connect();
        if (_stepMode == StepMode.phone) {
          await _sync(resumePhone: false);
          await _source.stopPhone();
        }
      }
      await store.db.update('Player', {'health_connected': mode.index});
      await _refresh();
      if (_hasStepTracking) await _sync();
    });
  }

  Widget _team() => Column(
    children: [
      for (final (index, slot) in teamSlots.indexed)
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
                        index == 0 ? 'Active Uma' : 'Bench $index',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    StridePill(index == 0 ? '100% XP' : '50% XP'),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  key: ValueKey('$slot-${_player[slot]}'),
                  initialValue: _player[slot] as String? ?? '',
                  decoration: const InputDecoration(labelText: 'Equipped Uma'),
                  items: [
                    if (index != 0)
                      const DropdownMenuItem(value: '', child: Text('Empty')),
                    for (final id in _owned.keys)
                      if (index == 0 || id != _player['active'])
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
                      : (id) => _run(() async {
                          if (_hasStepTracking) await _sync();
                          await _store!.assign(slot, id == '' ? null : id);
                        }),
                ),
                if (_player[slot] case final String id)
                  Align(
                    alignment: Alignment.centerRight,
                    child: TextButton.icon(
                      icon: const Icon(Icons.fitness_center, size: 18),
                      onPressed: () => _details(umaById(id), training: true),
                      label: const Text('Stats & training'),
                    ),
                  ),
              ],
            ),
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
    return StrideBanner(
      title: '$gates ${gates == 1 ? 'gate' : 'gates'} available',
      caption: 'Recruitment',
      icon: Icons.door_front_door_outlined,
      accent: strideAmber,
      footer: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (locked == 0)
            const Text('Your stable is complete.')
          else ...[
            Text('$locked Umas left to recruit'),
            const SizedBox(height: 12),
            Text('${strideNumber(remaining)} steps to the next gate'),
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: (lifetime % gateInterval) / gateInterval,
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _busy || gates == 0 ? null : _openGate,
              icon: const Icon(Icons.key_outlined),
              label: const Text('Open gate'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _collection() {
    final available = catalog.where(
      (uma) => !uma.retired || _owned.containsKey(uma.id),
    );
    final entries = available
        .where((uma) => _owned.containsKey(uma.id) != _showLocked)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LinearProgressIndicator(value: _owned.length / available.length),
        const SizedBox(height: 6),
        Text('${_owned.length} of ${available.length} collected'),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            ChoiceChip(
              label: const Text('Owned'),
              selected: !_showLocked,
              onSelected: (_) => setState(() => _showLocked = false),
            ),
            ChoiceChip(
              label: const Text('Locked'),
              selected: _showLocked,
              onSelected: (_) => setState(() => _showLocked = true),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (entries.isEmpty)
          const Text('Your collection is complete.')
        else
          Card(
            child: Column(
              children: [
                for (final (index, uma) in entries.indexed) ...[
                  if (index > 0)
                    const Divider(height: 1, indent: 16, endIndent: 16),
                  ListTile(
                    leading: uma.artAsset != null
                        ? _UmaArt(uma.artAsset!, width: 40, height: 48)
                        : StrideIcon(
                            _showLocked
                                ? Icons.lock_outline
                                : Icons.badge_outlined,
                            color: _rarityColor(uma.rarity),
                          ),
                    title: Text(uma.name),
                    subtitle: Text(
                      _showLocked
                          ? 'Locked'
                          : 'Level ${_owned[uma.id]!['level']}',
                    ),
                    trailing: _rarityBadge(uma.rarity),
                    onTap: () => _details(uma),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _missions() {
    final theme = Theme.of(context);
    final missions = [
      for (final mission in DailyMission.values)
        (
          mission: mission,
          progress: mission.progress(_day, _raceAttempts.length),
          claimed: _claimedMissions.contains(mission.name),
        ),
    ];
    final ready = missions.where(
      (row) => row.progress >= row.mission.goal && !row.claimed,
    );
    final ongoing = missions.where(
      (row) => row.progress < row.mission.goal && !row.claimed,
    );
    final claimed = missions.where((row) => row.claimed);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StrideBanner(
          title: '$_streak-day streak',
          caption: '${claimed.length} of ${missions.length} rewards claimed',
          icon: Icons.local_fire_department_outlined,
          footer: const Text('Walk 10,000 steps to keep your streak.'),
        ),
        for (final (title, rows) in [
          ('Ready to claim', ready),
          ('In progress', ongoing),
          ('Claimed', claimed),
        ])
          if (rows.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(title, style: theme.textTheme.titleMedium),
            const SizedBox(height: 6),
            Card(
              child: Column(
                children: [
                  for (final (index, row) in rows.indexed) ...[
                    if (index > 0)
                      const Divider(height: 1, indent: 16, endIndent: 16),
                    ListTile(
                      leading: StrideIcon(switch (row.mission.metric) {
                        'levels' => Icons.trending_up,
                        'races' => Icons.flag_outlined,
                        _ => Icons.directions_walk,
                      }, size: 34),
                      title: Text(row.mission.label),
                      subtitle: Padding(
                        padding: const EdgeInsets.only(top: 4, bottom: 4),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(row.mission.reward),
                            if (!row.claimed &&
                                row.progress < row.mission.goal) ...[
                              const SizedBox(height: 6),
                              LinearProgressIndicator(
                                value: row.progress / row.mission.goal,
                                semanticsLabel: row.mission.label,
                              ),
                              const SizedBox(height: 4),
                              Text(
                                '${strideNumber(row.progress)} / ${strideNumber(row.mission.goal)}',
                              ),
                            ],
                            if (!row.claimed &&
                                row.progress >= row.mission.goal)
                              FilledButton.tonalIcon(
                                icon: const Icon(Icons.redeem, size: 18),
                                onPressed: _busy
                                    ? null
                                    : () => _run(
                                        () => _store!.claimMission(
                                          row.mission,
                                          DateTime.now(),
                                        ),
                                      ),
                                label: Text(
                                  'Claim ${row.mission.label.toLowerCase()} reward',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                        ),
                      ),
                      trailing: row.claimed
                          ? const Icon(
                              Icons.check_circle_outline,
                              color: strideMint,
                            )
                          : null,
                    ),
                  ],
                ],
              ),
            ),
          ],
      ],
    );
  }

  Widget _settings() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (defaultTargetPlatform == TargetPlatform.android)
        Card(
          child: ListTile(
            leading: const StrideIcon(Icons.system_update_outlined),
            title: Text(
              _update == null
                  ? 'Check for updates'
                  : 'Download v${_update!.version}',
            ),
            subtitle: Text(
              [
                if (_installedVersion case final String version)
                  'Installed version $version',
                if (_updateStatus case final String status)
                  status
                else if (_checkingUpdate)
                  'Checking GitHub Releases…',
              ].join('\n'),
            ),
            onTap: _checkingUpdate
                ? null
                : () {
                    if (_update case final ApkUpdate update) {
                      _downloadUpdate(update);
                    } else {
                      _checkForUpdate(manual: true);
                    }
                  },
          ),
        ),
      if (!_debug)
        Card(
          child: ListTile(
            leading: const StrideIcon(Icons.directions_walk),
            title: const Text('Step tracking'),
            subtitle: Text(switch (_stepMode) {
              StepMode.none => 'Choose a step source',
              StepMode.phone => 'Phone sensor · Counts while the screen is off',
              StepMode.health =>
                defaultTargetPlatform == TargetPlatform.android
                    ? 'Health Connect'
                    : 'Apple Health',
            }),
            trailing: TextButton.icon(
              icon: const Icon(Icons.tune, size: 18),
              onPressed: _busy ? null : _chooseStepSource,
              label: const Text('Change'),
            ),
          ),
        ),
      if (kDebugMode)
        Card(
          child: SwitchListTile(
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
    final gates = _player['gates'] as int? ?? 0;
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
                '$gates ${gates == 1 ? 'gate' : 'gates'}',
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
                  key: PageStorageKey('screen-$_screen'),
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
        TextButton.icon(
          icon: const Icon(Icons.close, size: 18),
          onPressed: () => Navigator.pop(context),
          label: const Text('Close'),
        ),
        if (!last)
          FilledButton.icon(
            icon: const Icon(Icons.arrow_forward, size: 18),
            onPressed: () => setState(() => index++),
            label: Text('Next · ${index + 1}/${widget.pages.length}'),
          ),
      ],
    );
  }
}
