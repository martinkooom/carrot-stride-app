// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'stride_ui.dart';

class StepCalendar extends StatefulWidget {
  const StepCalendar({
    super.key,
    required this.today,
    required this.started,
    required this.readMonth,
  });
  final DateTime today, started;
  final Future<Map<int, int>> Function(DateTime month) readMonth;

  @override
  State<StepCalendar> createState() => _StepCalendarState();
}

class _StepCalendarState extends State<StepCalendar> {
  late DateTime _month = DateTime(widget.today.year, widget.today.month);
  late Future<Map<int, int>> _steps = widget.readMonth(_month);

  void _move(int delta) {
    setState(() {
      _month = DateTime(_month.year, _month.month + delta);
      _steps = widget.readMonth(_month);
    });
  }

  @override
  Widget build(BuildContext context) {
    final locale = MaterialLocalizations.of(context);
    final first = DateTime(widget.started.year, widget.started.month);
    final last = DateTime(widget.today.year, widget.today.month);
    final count = DateUtils.getDaysInMonth(_month.year, _month.month);
    final offset = DateUtils.firstDayOffset(_month.year, _month.month, locale);
    return Scaffold(
      appBar: AppBar(title: const Text('Step calendar')),
      body: ListView(
        padding: const EdgeInsets.all(14),
        children: [
          Card(
            child: Row(
              children: [
                IconButton(
                  tooltip: 'Previous month',
                  onPressed: _month.isAfter(first) ? () => _move(-1) : null,
                  icon: const Icon(Icons.chevron_left),
                ),
                Expanded(
                  child: Text(
                    locale.formatMonthYear(_month),
                    textAlign: TextAlign.center,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                IconButton(
                  tooltip: 'Next month',
                  onPressed: _month.isBefore(last) ? () => _move(1) : null,
                  icon: const Icon(Icons.chevron_right),
                ),
              ],
            ),
          ),
          FutureBuilder<Map<int, int>>(
            future: _steps,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done)
                return const LinearProgressIndicator();
              if (snapshot.hasError)
                return FilledButton.tonalIcon(
                  icon: const Icon(Icons.refresh, size: 18),
                  onPressed: () => _move(0),
                  label: const Text('Retry calendar'),
                );
              final totals = snapshot.data ?? const <int, int>{};
              final total = totals.values.fold(0, (a, b) => a + b);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  StrideBanner(
                    title: '${strideNumber(total)} steps',
                    caption: 'Month total',
                    icon: Icons.directions_walk,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      for (var i = 0; i < 7; i++)
                        Expanded(
                          child: Text(
                            locale.narrowWeekdays[(i +
                                    locale.firstDayOfWeekIndex) %
                                7],
                            textAlign: TextAlign.center,
                            style: const TextStyle(color: strideMuted),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  GridView.builder(
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    gridDelegate:
                        const SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: 7,
                          crossAxisSpacing: 4,
                          mainAxisSpacing: 4,
                          mainAxisExtent: 53,
                        ),
                    itemCount: offset + count,
                    itemBuilder: (context, i) {
                      final day = i - offset + 1;
                      if (day < 1) return const SizedBox.shrink();
                      final steps = totals[day];
                      final date = DateTime(_month.year, _month.month, day);
                      final isToday = DateUtils.isSameDay(widget.today, date);
                      return Semantics(
                        label:
                            '${locale.formatFullDate(date)}, ${steps == null ? 'no steps logged' : '${strideNumber(steps)} steps'}',
                        excludeSemantics: true,
                        child: Tooltip(
                          message: steps == null
                              ? 'No steps logged'
                              : '${strideNumber(steps)} steps',
                          child: Container(
                            padding: const EdgeInsets.all(3),
                            decoration: BoxDecoration(
                              color: steps == null ? strideInk : stridePanel,
                              border: Border.all(
                                color: isToday ? strideAmber : strideLine,
                              ),
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text('$day'),
                                  ),
                                ),
                                Expanded(
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: Text(
                                      steps == null ? '–' : strideNumber(steps),
                                      style: TextStyle(
                                        color: steps == null
                                            ? strideMuted
                                            : strideMint,
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    '– means no steps were logged that day.',
                    style: TextStyle(color: strideMuted),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
