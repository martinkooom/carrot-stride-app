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
    required this.plots,
    required this.umaName,
    required this.carrotQuarters,
    required this.busy,
    required this.onPlant,
    required this.onHarvest,
    required this.onFeed,
  });
  final Map<Crop, Map<String, Object?>> plots;
  final String umaName;
  final int carrotQuarters;
  final bool busy;
  final ValueChanged<Crop> onPlant, onHarvest, onFeed;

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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final readyCount = widget.plots.values.where((plot) {
      final time = plot['ready_ms'] as int?;
      return time != null && time <= now.millisecondsSinceEpoch;
    }).length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StrideBanner(
          title: readyCount == 0
              ? 'Grow treats'
              : '$readyCount ready to harvest',
          caption: 'Training food and race boosts',
          icon: Icons.local_florist_outlined,
        ),
        const SizedBox(height: 14),
        if (widget.carrotQuarters > 0)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              '${widget.umaName} · ${strideNumber((widget.carrotQuarters / 4).ceil())} boosted base XP left',
            ),
          ),
        for (final crop in Crop.values) ...[
          Builder(
            builder: (context) {
              final plot = widget.plots[crop];
              final stock = plot?['stock'] as int? ?? 0;
              final readyMs = plot?['ready_ms'] as int?;
              final left = readyMs == null
                  ? null
                  : DateTime.fromMillisecondsSinceEpoch(
                      readyMs,
                    ).difference(now);
              final ready = left != null && left <= Duration.zero;
              final (icon, accent) = switch (crop) {
                Crop.carrot => (Icons.spa_outlined, strideAmber),
                Crop.apple => (Icons.eco_outlined, const Color(0xffffa7a4)),
                Crop.mint => (Icons.local_florist_outlined, strideMint),
                Crop.carrotDrink => (Icons.local_drink_outlined, strideAmber),
                Crop.honey => (Icons.hive_outlined, strideAmber),
                Crop.strawberries => (
                  Icons.eco_outlined,
                  const Color(0xffffa7a4),
                ),
                Crop.blueberries => (
                  Icons.eco_outlined,
                  const Color(0xffb7bcff),
                ),
              };
              return Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          StrideIcon(icon, color: accent),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              crop.label,
                              style: theme.textTheme.titleMedium,
                            ),
                          ),
                          StridePill('$stock stored', color: accent),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(crop.effect),
                      if (crop == Crop.honey)
                        Text(
                          'Tokai Teio’s favorite · +50% XP for '
                          '${strideNumber(crop.trainingXpFor('tokai-teio'))} base XP',
                          style: TextStyle(color: accent),
                        ),
                      const SizedBox(height: 8),
                      Text(
                        left == null
                            ? 'Grows in ${crop.growTime.inHours} hours'
                            : ready
                            ? 'Ready to harvest'
                            : _remaining(left),
                      ),
                      if (left != null) ...[
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value:
                              (1 -
                                      left.inMilliseconds /
                                          crop.growTime.inMilliseconds)
                                  .clamp(0, 1)
                                  .toDouble(),
                          color: accent,
                          semanticsLabel: '${crop.label} growing progress',
                        ),
                      ],
                      const SizedBox(height: 8),
                      FilledButton.tonal(
                        onPressed: widget.busy
                            ? null
                            : left == null
                            ? () => widget.onPlant(crop)
                            : ready
                            ? () => widget.onHarvest(crop)
                            : null,
                        child: Text(
                          left == null
                              ? 'Plant'
                              : ready
                              ? 'Harvest'
                              : 'Growing',
                        ),
                      ),
                      if (crop.isTrainingFood)
                        OutlinedButton(
                          onPressed:
                              widget.busy ||
                                  stock == 0 ||
                                  widget.carrotQuarters > 0
                              ? null
                              : () => widget.onFeed(crop),
                          child: Text('Feed ${widget.umaName}'),
                        ),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ],
    );
  }
}
