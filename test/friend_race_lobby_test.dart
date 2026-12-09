// ignore: deprecated_member_use
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:carrot_stride/friend_race_lobby.dart';
import 'package:carrot_stride/online_race.dart';
import 'package:carrot_stride/stride_ui.dart';

const OnlineRunner host = (
  name: 'Haru Urara',
  nickname: 'MountainWalker',
  umaId: 'haru-urara',
  style: 'steady',
  milliseconds: null,
  apple: false,
);
const OnlineRunner guest = (
  name: 'Matikanetannhauser',
  nickname: 'LongDistanceSprinter',
  umaId: 'matikanetannhauser',
  style: 'closer',
  milliseconds: null,
  apple: true,
);

OnlineRunner atTime(OnlineRunner runner, int time) => (
  name: runner.name,
  nickname: runner.nickname,
  umaId: runner.umaId,
  style: runner.style,
  milliseconds: time,
  apple: runner.apple,
);

Widget lobby({
  String role = 'host',
  OnlineRunner hostRunner = host,
  OnlineRunner? guestRunner,
  String? winner,
  bool play = false,
  VoidCallback? start,
}) => MaterialApp(
  theme: strideTheme(),
  builder: (context, child) => MediaQuery(
    data: MediaQuery.of(
      context,
    ).copyWith(textScaler: const TextScaler.linear(1.35)),
    child: child!,
  ),
  home: Scaffold(
    body: ListView(
      padding: const EdgeInsets.all(16),
      children: [
        FriendRaceLobby(
          code: 'ABCDEF2345',
          result: (
            role: role,
            meters: 1600,
            host: hostRunner,
            guest: guestRunner,
            winner: winner,
            cancelled: false,
          ),
          room: true,
          reconnecting: false,
          unavailable: false,
          playOnFinish: play,
          onCopy: () {},
          onStart: start,
          onLeave: () {},
        ),
      ],
    ),
  ),
);

void main() {
  testWidgets(
    'only a host with a guest can start, and the room shows both profiles',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(320, 780));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      var started = false;
      await tester.pumpWidget(lobby(start: () => started = true));
      expect(find.text('Copy room code'), findsOneWidget);
      final start = find.widgetWithText(FilledButton, 'Start race');
      expect(tester.widget<FilledButton>(start).onPressed, isNull);

      await tester.pumpWidget(
        lobby(guestRunner: guest, start: () => started = true),
      );
      await tester.pumpAndSettle();
      expect(find.text('MountainWalker'), findsOneWidget);
      expect(find.text('Haru Urara'), findsOneWidget);
      expect(find.text('LongDistanceSprinter'), findsOneWidget);
      expect(find.text('Matikanetannhauser'), findsOneWidget);
      await tester.ensureVisible(start);
      await tester.pumpAndSettle();
      await tester.tap(start);
      expect(started, isTrue);

      await tester.pumpWidget(
        lobby(
          role: 'guest',
          guestRunner: guest,
          start: () => fail('Guest must not start'),
        ),
      );
      await tester.pumpAndSettle();
      expect(start, findsNothing);
      expect(find.text('Waiting for the host'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('race plays a countdown before revealing the shared result', (
    tester,
  ) async {
    await tester.pumpWidget(
      lobby(
        hostRunner: atTime(host, 98500),
        guestRunner: atTime(guest, 102320),
        winner: 'host',
        play: true,
      ),
    );
    expect(find.text('3'), findsOneWidget);
    expect(find.text('You won!'), findsNothing);
    await tester.pump(const Duration(seconds: 8));
    expect(find.text('You won!'), findsOneWidget);
    expect(find.text('98.500 s'), findsOneWidget);
    expect(find.text('102.320 s'), findsOneWidget);
    expect(find.text('Replay race'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
