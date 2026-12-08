import 'dart:async';

// Keep compatibility with Flutter releases before Material moved packages.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'garden.dart';
import 'stride_ui.dart';

class BondGauge extends StatelessWidget {
  const BondGauge({super.key, required this.steps});
  final int steps;

  @override
  Widget build(BuildContext context) {
    final level = bondLevel(steps);
    final atMax = level == bondTargets.length;
    final start = level == 0 ? 0 : bondTargets[level - 1];
    final end = atMax ? bondTargets.last : bondTargets[level];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Bond $level / 5 · +${bondXpPercent[level]}% permanent XP'),
        const SizedBox(height: 4),
        LinearProgressIndicator(
          value: atMax ? 1 : (steps - start) / (end - start),
          semanticsLabel: 'Bond progress',
        ),
        if (!atMax)
          Text(
            '${strideNumber(end - steps)} active training steps to Bond ${level + 1}',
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
    required this.umaName,
    required this.carrotQuarters,
    required this.busy,
    required this.onPlant,
    required this.onHarvest,
    required this.onFeed,
  });
  final Map<Crop, int> stock;
  final List<GardenPlant> plants;
  final String umaName;
  final int carrotQuarters;
  final bool busy;
  final void Function(int, Crop) onPlant;
  final ValueChanged<GardenPlant> onHarvest;
  final ValueChanged<Crop> onFeed;

  @override
  State<GardenPanel> createState() => _GardenPanelState();
}

class _GardenPanelState extends State<GardenPanel> {
  late final Timer _clock;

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

  String _effect(Crop crop) => crop == Crop.honey
      ? '${crop.effect}. Tokai Teio gets ${strideNumber(crop.trainingXpFor('tokai-teio'))} base XP at the boosted rate.'
      : crop.effect;

  Future<void> _pickCrop(int slot) async {
    final crop = await showModalBottomSheet<Crop>(
      context: context,
      useSafeArea: true,
      builder: (context) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.all(12),
        children: [
          ListTile(title: Text('Plant in slot $slot')),
          for (final crop in Crop.values)
            ListTile(
              leading: _art(crop),
              title: Text(crop.label),
              subtitle: Text('${crop.growTime.inHours}h · ${_effect(crop)}'),
              onTap: () => Navigator.pop(context, crop),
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
    return Card(
      child: ListTile(
        leading: _art(plant.crop),
        title: Text(plant.crop.label),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(ready ? 'Ready to harvest' : _remaining(left)),
            if (ready)
              TextButton(
                onPressed: widget.busy ? null : () => widget.onHarvest(plant),
                child: const Text('Harvest'),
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
        const SizedBox(height: 16),
        Text('Harvested items', style: Theme.of(context).textTheme.titleLarge),
        if (widget.carrotQuarters > 0)
          Text(
            '${widget.umaName} · ${strideNumber((widget.carrotQuarters / 4).ceil())} boosted base XP left',
          ),
        for (final crop in Crop.values)
          Card(
            child: ListTile(
              leading: _art(crop),
              title: Text('${crop.label} · ${widget.stock[crop] ?? 0} stored'),
              subtitle: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(_effect(crop)),
                  if (crop.isTrainingFood)
                    TextButton(
                      onPressed:
                          widget.busy ||
                              (widget.stock[crop] ?? 0) == 0 ||
                              widget.carrotQuarters > 0
                          ? null
                          : () => widget.onFeed(crop),
                      child: Text('Feed ${widget.umaName}'),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}
