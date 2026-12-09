import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'races.dart';
import 'skills.dart';
import 'stride_ui.dart';

const _laneColors = [
  strideAmber,
  Color(0xff9ed5ff),
  Color(0xffe6aef4),
  Color(0xffa4efbd),
  Color(0xffff9a92),
  Color(0xfff0eee3),
];

Color raceLaneColor(int index) => _laneColors[index % _laneColors.length];

class RaceTrack extends StatelessWidget {
  const RaceTrack({
    super.key,
    required this.course,
    required this.lanes,
    required this.elapsed,
  });

  final RaceCourse course;
  final List<RaceLane> lanes;
  final double elapsed;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(20),
    child: AspectRatio(
      aspectRatio: 360 / 220,
      child: Semantics(
        image: true,
        label: '${course.name} animated turf track',
        child: CustomPaint(
          painter: _CoursePainter(
            distance: RaceDistance.forMeters(course.meters),
            lanes: lanes,
            elapsed: elapsed,
          ),
        ),
      ),
    ),
  );
}

class _CoursePainter extends CustomPainter {
  const _CoursePainter({
    required this.distance,
    required this.lanes,
    required this.elapsed,
  });

  final RaceDistance distance;
  final List<RaceLane> lanes;
  final double elapsed;

  static const _center = Offset(180, 110);
  static const _outerX = 155.0;
  static const _outerY = 76.0;
  static const _innerX = 113.0;
  static const _innerY = 34.0;

  Rect _oval(double x, double y) =>
      Rect.fromCenter(center: _center, width: x * 2, height: y * 2);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(size.width / 360, size.height / 220);
    const frame = Rect.fromLTWH(0, 0, 360, 220);
    final paint = Paint();
    final accent = switch (distance) {
      RaceDistance.sprint => const Color(0xfff0a563),
      RaceDistance.mile => const Color(0xffa8dc87),
      RaceDistance.medium => const Color(0xff82cef1),
      RaceDistance.long => const Color(0xffc7a5ff),
    };
    paint.shader = const LinearGradient(
      begin: Alignment.topLeft,
      end: Alignment.bottomRight,
      colors: [Color(0xff1f473c), Color(0xff102721)],
    ).createShader(frame);
    canvas.drawRect(frame, paint);
    paint.shader = null;

    for (final (x, y) in const [
      (20.0, 38.0),
      (43.0, 24.0),
      (65.0, 18.0),
      (310.0, 24.0),
      (335.0, 38.0),
      (337.0, 182.0),
      (312.0, 197.0),
      (51.0, 199.0),
      (24.0, 182.0),
    ]) {
      canvas.drawCircle(
        Offset(x + 2, y + 3),
        9,
        paint..color = const Color(0xff102b23),
      );
      canvas.drawCircle(
        Offset(x, y),
        8,
        paint..color = const Color(0xff3d7454),
      );
      canvas.drawCircle(
        Offset(x - 2, y - 2),
        4,
        paint..color = const Color(0xff598a60),
      );
    }

    final outer = _oval(_outerX, _outerY);
    final inner = _oval(_innerX, _innerY);
    canvas.drawOval(
      _oval(_outerX + 6, _outerY + 6).shift(const Offset(0, 4)),
      paint..color = const Color(0xff0f211c),
    );
    canvas.drawOval(
      _oval(_outerX + 4, _outerY + 4),
      paint..color = const Color(0xffb98a5d),
    );
    paint.shader = const LinearGradient(
      begin: Alignment.topCenter,
      end: Alignment.bottomCenter,
      colors: [Color(0xff668450), Color(0xff395d3b)],
    ).createShader(outer);
    canvas.drawOval(outer, paint);
    paint.shader = null;

    for (var lane = 1; lane < lanes.length; lane++) {
      final offset = 42 * lane / lanes.length;
      canvas.drawOval(
        _oval(_outerX - offset, _outerY - offset),
        paint
          ..color = const Color(0xffe6e1bf).withValues(alpha: .48)
          ..style = PaintingStyle.stroke
          ..strokeWidth = .9,
      );
    }
    canvas.drawOval(
      inner,
      paint
        ..style = PaintingStyle.fill
        ..color = const Color(0xff1c452f),
    );
    canvas.save();
    canvas.clipPath(Path()..addOval(inner));
    for (var x = 56.0; x < 305; x += 22) {
      canvas.drawRect(
        Rect.fromLTWH(x, 74, 11, 72),
        paint..color = const Color(0xff28543a),
      );
    }
    canvas.restore();
    canvas.drawOval(
      inner,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..color = const Color(0xffa6a377),
    );
    paint.style = PaintingStyle.fill;

    // The stand and finish stripe give the runners fixed landmarks.
    final stand = RRect.fromRectAndRadius(
      const Rect.fromLTWH(123, 10, 114, 18),
      const Radius.circular(5),
    );
    canvas.drawRRect(stand, paint..color = const Color(0xff162f29));
    for (var i = 0; i < 9; i++) {
      canvas.drawRect(
        Rect.fromLTWH(128 + i * 12, 14, 8, 8),
        paint..color = i.isEven ? accent : const Color(0xffd7d4a9),
      );
    }
    for (var row = 0; row < 8; row++) {
      for (var col = 0; col < 2; col++) {
        canvas.drawRect(
          Rect.fromLTWH(176 + col * 4, 144 + row * 5.25, 4, 5.25),
          paint
            ..color = (row + col).isEven
                ? const Color(0xffeee9d0)
                : const Color(0xff26392c),
        );
      }
    }
    for (final x in [166.0, 194.0]) {
      canvas.drawLine(
        Offset(x, 186),
        Offset(x, 207),
        paint
          ..color = const Color(0xffddd8b3)
          ..strokeWidth = 2,
      );
      canvas.drawPath(
        Path()
          ..moveTo(x, 186)
          ..lineTo(x + 10, 189)
          ..lineTo(x, 194)
          ..close(),
        paint..color = accent,
      );
    }

    final laps =
        distance == RaceDistance.medium || distance == RaceDistance.long
        ? 2
        : 1;
    for (final (index, lane) in lanes.indexed) {
      final offset = 42 * (index + .5) / lanes.length;
      final progress = (elapsed / lane.time).clamp(0, 1);
      final angle = math.pi / 2 + math.pi * 2 * progress * laps;
      final position =
          _center +
          Offset(
            math.cos(angle) * (_outerX - offset),
            math.sin(angle) * (_outerY - offset),
          );
      final radius = math.min(
        lane.player ? 6.7 : 5.7,
        42 / lanes.length * (lane.player ? .62 : .48),
      );
      final color = raceLaneColor(index);
      canvas.drawCircle(
        position.translate(1, 2),
        radius + 1,
        paint..color = const Color(0xff14291f),
      );
      if (lane.player && progress < 1) {
        canvas.drawCircle(
          position,
          radius + 3,
          paint..color = color.withValues(alpha: .28),
        );
      }
      canvas.drawCircle(position, radius, paint..color = color);
      canvas.drawCircle(
        position.translate(-1.5, -1.5),
        1.5,
        paint..color = Colors.white.withValues(alpha: .65),
      );
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_CoursePainter oldDelegate) =>
      distance != oldDelegate.distance ||
      lanes != oldDelegate.lanes ||
      elapsed != oldDelegate.elapsed;
}
