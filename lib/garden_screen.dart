import 'dart:async';

// Keep compatibility with Flutter releases before Material moved packages.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'garden.dart';
import 'rules.dart';
import 'stride_ui.dart';

class BondGauge extends StatelessWidget {
  const BondGauge({super.key, required this.steps, this.halfRemainder = 0});
  final int steps, halfRemainder;

  @override
  Widget build(BuildContext context) {
    final level = bondLevel(steps);
    final atMax = level == bondTargets.length;
    final start = level == 0 ? 0 : bondTargets[level - 1];
    final end = atMax ? bondTargets.last : bondTargets[level];
    final remaining = halfRemainder == 0
        ? strideNumber(end - steps)
        : '${strideNumber(end - steps - 1)}.5';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Bond $level / 5 · +${bondXpPercent[level]}% permanent XP'),
        const SizedBox(height: 4),
        LinearProgressIndicator(
          value: atMax
              ? 1
              : (steps + halfRemainder / 2 - start) / (end - start),
          semanticsLabel: 'Bond progress',
        ),
        if (!atMax)
          Text(
            '$remaining bond steps to Bond ${level + 1}. Active Umas earn 1 per step and benched Umas earn ½.',
            style: const TextStyle(color: strideMuted),
          ),
      ],
    );
  }
}

class GardenPanel extends StatefulWidget {
  const GardenPanel({
    super.key,
    required this.stock,
    required this.plants,
    required this.teamBoosts,
    this.stepsToFind = walkingFindInterval,
    required this.busy,
    required this.onPlant,
    required this.onHarvest,
    required this.onFeed,
  });
  final Map<Crop, int> stock;
  final List<GardenPlant> plants;
  final Map<String, int> teamBoosts;
  final int stepsToFind;
  final bool busy;
  final void Function(int, Crop) onPlant;
  final ValueChanged<GardenPlant> onHarvest;
  final ValueChanged<Crop> onFeed;

  @override
  State<GardenPanel> createState() => _GardenPanelState();
}

class _GardenPanelState extends State<GardenPanel> {
  late final Timer _clock;
  bool _inventory = false;

  @override
  void initState() {
    super.initState();
    _clock = Timer.periodic(const Duration(seconds: 15), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _clock.cancel();
    super.dispose();
  }

  String _remaining(Duration time) {
    final minutes = (time.inSeconds + 59) ~/ 60;
    if (minutes < 60) return '$minutes min remaining';
    return '${minutes ~/ 60}h ${minutes % 60}m remaining';
  }

  Widget _art(Crop crop) => Image.asset(
    'assets/garden/${crop.name}.png',
    width: 52,
    height: 52,
    excludeFromSemantics: true,
  );

  String _effect(Crop crop) => switch (crop) {
    Crop.honey =>
      '${crop.effect}. Tokai Teio gets ${strideNumber(crop.trainingXpFor('tokai-teio'))} base XP at the boosted rate.',
    Crop.ogurisLightSnack =>
      '${crop.effect}. Oguri Cap gets ${strideNumber(crop.trainingXpFor('oguri-cap'))} base XP at the boosted rate.',
    _ => crop.effect,
  };

  Future<void> _pickCrop(int slot) async {
    final missing = lightSnackIngredients
        .where((crop) => (widget.stock[crop] ?? 0) < 1)
        .map((crop) => crop.label)
        .join(', ');
    final crop = await showModalBottomSheet<Crop>(
      context: context,
      useSafeArea: true,
      builder: (context) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(12),
        children: [
          ListTile(title: Text('Choose what to make in slot $slot')),
          for (final crop in Crop.values)
            if (crop != Crop.ogurisLightSnack)
              ListTile(
                leading: _art(crop),
                title: Text(crop.label),
                subtitle: Text('${crop.growTime.inHours}h · ${_effect(crop)}'),
                onTap: () => Navigator.pop(context, crop),
              ),
          ListTile(
            leading: _art(Crop.ogurisLightSnack),
            title: Text(Crop.ogurisLightSnack.label),
            subtitle: Text(
              'Takes 2 hours and uses 1 of each of the 7 other garden items.\n'
              '${_effect(Crop.ogurisLightSnack)}\n'
              '${missing.isEmpty ? 'Ingredients ready' : 'Missing $missing'}',
            ),
            onTap: missing.isEmpty
                ? () => Navigator.pop(context, Crop.ogurisLightSnack)
                : null,
          ),
        ],
      ),
    );
    if (mounted && crop != null && !widget.busy) widget.onPlant(slot, crop);
  }

  Widget _plantCard(GardenPlant plant, DateTime now) {
    final left = DateTime.fromMillisecondsSinceEpoch(
      plant.readyMs,
    ).difference(now);
    final ready = left <= Duration.zero;
    final isSnack = plant.crop == Crop.ogurisLightSnack;
    return Card(
      child: ListTile(
        leading: _art(plant.crop),
        title: Text(plant.crop.label),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              isSnack
                  ? (ready ? 'Ready to serve' : 'Cooking · ${_remaining(left)}')
                  : (ready ? 'Ready to harvest' : _remaining(left)),
            ),
            if (ready)
              TextButton.icon(
                icon: const Icon(Icons.shopping_basket_outlined, size: 18),
                onPressed: widget.busy ? null : () => widget.onHarvest(plant),
                label: Text(isSnack ? 'Collect' : 'Harvest'),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final ready = widget.plants
        .where((plant) => plant.readyMs <= now.millisecondsSinceEpoch)
        .length;
    final bySlot = {
      for (final plant in widget.plants)
        if (plant.slot case final int slot) slot: plant,
    };
    final previous = widget.plants.where((plant) => plant.slot == null);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StrideTabs(
          options: const {false: 'Plots', true: 'Inventory'},
          icons: const {false: Icons.grass, true: Icons.inventory_2_outlined},
          selected: _inventory,
          onChanged: (value) => setState(() => _inventory = value),
        ),
        const SizedBox(height: 12),
        if (!_inventory) ...[
          StrideBanner(
            title: ready == 0 ? 'Grow treats' : '$ready ready to harvest',
            caption: '${bySlot.length} of $gardenSlotCount planting slots used',
            icon: Icons.local_florist_outlined,
          ),
          const SizedBox(height: 12),
          for (var slot = 1; slot <= gardenSlotCount; slot++)
            if (bySlot[slot] case final GardenPlant plant)
              _plantCard(plant, now)
            else
              Card(
                child: ListTile(
                  leading: const Icon(Icons.add),
                  title: Text('Plant in slot $slot'),
                  subtitle: const Text('Empty'),
                  onTap: widget.busy ? null : () => _pickCrop(slot),
                ),
              ),
          if (previous.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Crops from your previous garden',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            for (final plant in previous) _plantCard(plant, now),
          ],
        ] else ...[
          Card(
            child: ListTile(
              leading: const StrideIcon(Icons.directions_walk_outlined),
              title: const Text('Next walking find'),
              subtitle: Text('${strideNumber(widget.stepsToFind)} steps to go'),
            ),
          ),
          if (widget.teamBoosts.values.any((remaining) => remaining > 0))
            Card(
              child: ExpansionTile(
                initiallyExpanded: true,
                title: const Text('Active training boosts'),
                children: [
                  for (final entry in widget.teamBoosts.entries)
                    if (entry.value > 0)
                      ListTile(
                        dense: true,
                        title: Text(umaById(entry.key).name),
                        subtitle: Text(
                          '${strideNumber((entry.value / 4).ceil())} boosted base XP left',
                        ),
                      ),
                ],
              ),
            ),
          const Padding(
            padding: EdgeInsets.only(bottom: 10),
            child: Text(
              'One serving of training food feeds the equipped team.',
            ),
          ),
          if (!widget.stock.values.any((quantity) => quantity > 0))
            const Text(
              'Harvest a crop or bring back a walking find to fill your inventory.',
            ),
          for (final crop in Crop.values)
            if ((widget.stock[crop] ?? 0) > 0)
              Card(
                child: ListTile(
                  leading: _art(crop),
                  title: Text(
                    '${crop.label} · ${widget.stock[crop] ?? 0} stored',
                  ),
                  subtitle: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(_effect(crop)),
                      if (crop.isTrainingFood)
                        TextButton.icon(
                          icon: const Icon(Icons.restaurant, size: 18),
                          onPressed:
                              widget.busy ||
                                  (widget.stock[crop] ?? 0) == 0 ||
                                  !widget.teamBoosts.entries.any(
                                    (entry) =>
                                        crop.sharedBoostQuarters(
                                          entry.key,
                                          entry.value,
                                        ) >
                                        entry.value,
                                  )
                              ? null
                              : () => widget.onFeed(crop),
                          label: const Text('Feed team'),
                        ),
                    ],
                  ),
                ),
              ),
        ],
      ],
    );
  }
}
