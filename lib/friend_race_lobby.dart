// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'online_race.dart';
import 'race_track.dart';
import 'races.dart';
import 'rules.dart';
import 'skills.dart';
import 'stride_ui.dart';

class FriendRaceLobby extends StatelessWidget {
  const FriendRaceLobby({
    super.key,
    required this.code,
    required this.result,
    required this.room,
    required this.reconnecting,
    required this.unavailable,
    required this.playOnFinish,
    required this.onCopy,
    required this.onStart,
    required this.onLeave,
  });

  final String code;
  final OnlineResult result;
  final bool room, reconnecting, unavailable, playOnFinish;
  final VoidCallback onCopy;
  final VoidCallback? onStart, onLeave;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final distance = RaceDistance.forMeters(result.meters);
    final guest = result.guest;
    final host = result.role == 'host';
    final finished = result.winner != null && guest != null;
    final closed = result.cancelled || unavailable;
    final title = switch ((closed, finished, guest != null, host)) {
      (true, _, _, _) => 'Room closed',
      (_, true, _, _) => 'Head-to-head',
      (_, _, false, _) => 'Waiting for your friend',
      (_, _, _, true) => 'Both runners ready',
      _ => 'Waiting for the host',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        StrideBanner(
          title: title,
          caption: '${distance.title} · ${strideNumber(result.meters)} m',
          icon: Icons.flag_outlined,
          accent: strideAmber,
        ),
        const SizedBox(height: 12),
        if (finished)
          _FriendRaceReplay(
            key: ValueKey(code),
            result: result,
            guest: guest,
            playOnOpen: playOnFinish,
          )
        else ...[
          if (!closed && host && guest == null)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Room code', style: theme.textTheme.labelLarge),
                    const SizedBox(height: 4),
                    SelectableText(code, style: theme.textTheme.titleLarge),
                    TextButton.icon(
                      onPressed: onCopy,
                      icon: const Icon(Icons.copy_outlined),
                      label: const Text('Copy room code'),
                    ),
                  ],
                ),
              ),
            ),
          _RacerCard(
            runner: result.host,
            lane: 0,
            label: host ? 'You · Host' : 'Host',
          ),
          if (guest != null)
            _RacerCard(
              runner: guest,
              lane: 1,
              label: host ? 'Guest' : 'You · Guest',
            )
          else if (!closed)
            const Card(
              child: ListTile(
                leading: StrideIcon(Icons.person_add_alt_1_outlined),
                title: Text('Open spot'),
                subtitle: Text('Your friend can join with the room code.'),
              ),
            ),
          if (reconnecting)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('Connection interrupted. Reconnecting…'),
            ),
          if (room && host && !closed) ...[
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: guest == null ? null : onStart,
              icon: const Icon(Icons.flag_outlined),
              label: const Text('Start race'),
            ),
          ],
        ],
        const SizedBox(height: 8),
        TextButton.icon(
          icon: const Icon(Icons.exit_to_app, size: 18),
          onPressed: onLeave,
          label: Text(
            finished || closed
                ? 'Back to friend races'
                : !room
                ? 'Leave invite'
                : host
                ? 'Close room'
                : 'Leave room',
          ),
        ),
      ],
    );
  }
}

class _RacerCard extends StatelessWidget {
  const _RacerCard({
    required this.runner,
    required this.lane,
    required this.label,
    this.showTime = false,
  });

  final OnlineRunner runner;
  final int lane;
  final String label;
  final bool showTime;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = raceLaneColor(lane);
    final art = catalog
        .where((uma) => uma.id == runner.umaId)
        .firstOrNull
        ?.artAsset;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          children: [
            if (art != null)
              SizedBox(
                width: 48,
                height: 60,
                child: Image.asset(
                  art,
                  fit: BoxFit.contain,
                  excludeFromSemantics: true,
                ),
              )
            else
              StrideIcon(Icons.directions_run, color: accent, size: 48),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.labelMedium?.copyWith(color: accent),
                  ),
                  Text(
                    runner.nickname ?? runner.name,
                    style: theme.textTheme.titleMedium,
                  ),
                  if (runner.nickname != null) Text(runner.name),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      StridePill(onlineStyles[runner.style] ?? runner.style),
                      if (runner.apple) const StridePill('Apple +10%'),
                      if (runner.milliseconds case final int milliseconds
                          when showTime)
                        StridePill(
                          '${(milliseconds / 1000).toStringAsFixed(3)} s',
                          color: accent,
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _FriendRaceReplay extends StatefulWidget {
  const _FriendRaceReplay({
    super.key,
    required this.result,
    required this.guest,
    required this.playOnOpen,
  });

  final OnlineResult result;
  final OnlineRunner guest;
  final bool playOnOpen;

  @override
  State<_FriendRaceReplay> createState() => _FriendRaceReplayState();
}

class _FriendRaceReplayState extends State<_FriendRaceReplay> {
  late bool _playing = widget.playOnOpen;
  int _playthrough = 0;

  @override
  Widget build(BuildContext context) {
    final result = widget.result;
    final guest = widget.guest;
    final host = result.host;
    final isHost = result.role == 'host';
    final distance = RaceDistance.forMeters(result.meters);
    final course = RaceCourse(
      'Friend race',
      result.meters,
      0,
      distance.weights,
    );
    final lanes = [
      (name: host.name, player: isHost, time: host.milliseconds! / 1000),
      (name: guest.name, player: !isHost, time: guest.milliseconds! / 1000),
    ];
    final slowest = lanes[0].time > lanes[1].time
        ? lanes[0].time
        : lanes[1].time;
    const countdown = 2.4;
    const total = 7.6;
    final animate = _playing && !MediaQuery.disableAnimationsOf(context);
    final title = result.winner == 'tie'
        ? 'It’s a tie!'
        : result.winner == result.role
        ? 'You won!'
        : '${isHost ? guest.nickname ?? guest.name : host.nickname ?? host.name} won!';
    return TweenAnimationBuilder<double>(
      key: ValueKey((_playthrough, animate)),
      tween: Tween(begin: animate ? 0 : total, end: total),
      duration: animate ? const Duration(milliseconds: 7600) : Duration.zero,
      builder: (context, seconds, _) {
        final finished = seconds >= total;
        final progress = ((seconds - countdown) / (total - countdown)).clamp(
          0.0,
          1.0,
        );
        final countdownText = seconds < countdown
            ? ((countdown - seconds) / .8).ceil().toString()
            : seconds < countdown + .45
            ? 'GO!'
            : null;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Stack(
              alignment: Alignment.center,
              children: [
                RaceTrack(
                  course: course,
                  lanes: lanes,
                  elapsed: progress * slowest,
                ),
                if (countdownText != null)
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: const Color(0xee13241d),
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: strideAmber),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 20,
                        vertical: 6,
                      ),
                      child: Text(
                        countdownText,
                        style: Theme.of(context).textTheme.headlineMedium
                            ?.copyWith(
                              color: strideAmber,
                              fontWeight: FontWeight.w900,
                            ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            if (finished)
              Text(title, style: Theme.of(context).textTheme.headlineSmall)
            else
              Align(
                alignment: Alignment.centerRight,
                child: TextButton.icon(
                  icon: const Icon(Icons.skip_next, size: 18),
                  onPressed: () => setState(() => _playing = false),
                  label: const Text('Skip animation'),
                ),
              ),
            _RacerCard(
              runner: host,
              lane: 0,
              label: isHost ? 'You · Host' : 'Host',
              showTime: finished,
            ),
            _RacerCard(
              runner: guest,
              lane: 1,
              label: isHost ? 'Guest' : 'You · Guest',
              showTime: finished,
            ),
            if (finished && !MediaQuery.disableAnimationsOf(context))
              OutlinedButton.icon(
                onPressed: () => setState(() {
                  _playing = true;
                  _playthrough++;
                }),
                icon: const Icon(Icons.replay),
                label: const Text('Replay race'),
              ),
          ],
        );
      },
    );
  }
}
