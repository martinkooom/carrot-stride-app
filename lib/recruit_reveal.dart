import 'dart:math' as math;

// ignore: deprecated_member_use
import 'package:flutter/material.dart';

import 'rules.dart';
import 'stride_ui.dart';

const _silver = Color(0xffc1cbd2);
const _gold = Color(0xffffcc5e);
const _rainbow = [
  Color(0xffff779b),
  Color(0xffffdb6e),
  Color(0xff9aef9e),
  Color(0xff7cdefe),
  Color(0xffb59aff),
  Color(0xffff779b),
];

class RecruitReveal extends StatelessWidget {
  const RecruitReveal({super.key, required this.uma});

  final Uma uma;

  @override
  Widget build(BuildContext context) {
    final reducedMotion = MediaQuery.disableAnimationsOf(context);
    return AlertDialog(
      scrollable: true,
      title: const Text('Recruitment gate'),
      content: TweenAnimationBuilder<double>(
        tween: Tween(begin: reducedMotion ? 1 : 0, end: 1),
        duration: reducedMotion
            ? Duration.zero
            : const Duration(milliseconds: 2800),
        builder: (context, progress, _) {
          final gold = uma.rarity != Rarity.r && progress >= .30;
          final rainbow = uma.rarity == Rarity.ssr && progress >= .49;
          final color = rainbow ? _rainbow[3] : (gold ? _gold : _silver);
          final spectrum = rainbow ? _rainbow : [color];
          final opening = Curves.easeInOutCubic.transform(
            ((progress - .52) / .24).clamp(0, 1).toDouble(),
          );
          final reveal = Curves.easeOutCubic.transform(
            ((progress - .69) / .24).clamp(0, 1).toDouble(),
          );
          final flareStart = rainbow ? .49 : (gold ? .30 : .59);
          final impact = ((progress - flareStart) / .28).clamp(0, 1).toDouble();
          final emblem = Icon(
            Icons.workspace_premium_outlined,
            color: color,
            size: 72,
          );
          return Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(15),
                child: SizedBox(
                  width: 240,
                  height: 176,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: rainbow
                              ? SweepGradient(
                                  colors: [
                                    for (final hue in spectrum)
                                      Color.lerp(
                                        const Color(0xff15221e),
                                        hue,
                                        .40,
                                      )!,
                                  ],
                                )
                              : RadialGradient(
                                  colors: [
                                    color.withValues(alpha: .70),
                                    const Color(0xff15221e),
                                  ],
                                ),
                        ),
                        child: Opacity(
                          opacity: reveal,
                          child: Transform.scale(
                            scale:
                                .55 +
                                reveal * .45 +
                                math.sin(reveal * math.pi) * .19,
                            child: rainbow
                                ? ShaderMask(
                                    blendMode: BlendMode.srcIn,
                                    shaderCallback: LinearGradient(
                                      colors: _rainbow,
                                    ).createShader,
                                    child: emblem,
                                  )
                                : emblem,
                          ),
                        ),
                      ),
                      Row(
                        children: [
                          for (final side in [-1, 1])
                            Expanded(
                              child: FractionalTranslation(
                                translation: Offset(side * opening, 0),
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    color: const Color(0xff263c34),
                                    border: Border.all(
                                      color: color.withValues(alpha: .70),
                                      width: 2,
                                    ),
                                  ),
                                  child: Center(
                                    child: Icon(
                                      Icons.shield_outlined,
                                      size: 52,
                                      color: color,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      IgnorePointer(
                        child: CustomPaint(
                          painter: _GateLight(
                            color: color,
                            spectrum: spectrum,
                            charge: progress < .57 ? progress / .57 : 0,
                            impact: impact,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Stack(
                alignment: Alignment.center,
                children: [
                  Opacity(
                    opacity: reveal,
                    child: Column(
                      children: [
                        if (rainbow)
                          DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(colors: _rainbow),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 4,
                              ),
                              child: Text(
                                'SSR',
                                style: TextStyle(
                                  color: Colors.black,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                          )
                        else
                          StridePill(
                            uma.rarity.name.toUpperCase(),
                            color: color,
                          ),
                        const SizedBox(height: 6),
                        Text(
                          uma.name,
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const Text('New Uma unlocked'),
                      ],
                    ),
                  ),
                  if (reveal == 0)
                    Text(
                      progress < .52 ? 'Charging the gate…' : 'Opening gate…',
                    ),
                ],
              ),
            ],
          );
        },
      ),
      actions: [
        TextButton.icon(
          icon: const Icon(Icons.close, size: 18),
          onPressed: () => Navigator.pop(context),
          label: const Text('Close'),
        ),
      ],
    );
  }
}

class _GateLight extends CustomPainter {
  const _GateLight({
    required this.color,
    required this.spectrum,
    required this.charge,
    required this.impact,
  });

  final Color color;
  final List<Color> spectrum;
  final double charge, impact;

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final paint = Paint()..strokeCap = StrokeCap.round;

    if (charge > 0) {
      final glow = Rect.fromCenter(
        center: center,
        width: 20 + charge * 38,
        height: size.height,
      );
      paint.shader = LinearGradient(
        colors: [
          color.withValues(alpha: 0),
          color.withValues(alpha: charge * .66),
          color.withValues(alpha: 0),
        ],
      ).createShader(glow);
      canvas.drawRect(glow, paint);
      paint
        ..shader = null
        ..color = Color.lerp(
          color,
          Colors.white,
          charge * .75,
        )!.withValues(alpha: charge)
        ..strokeWidth = 1 + charge * 3;
      canvas.drawLine(
        Offset(center.dx, 5),
        Offset(center.dx, size.height - 5),
        paint,
      );
    }

    if (impact <= 0 || impact >= 1) return;
    final fade = 1 - impact;
    final extent = size.longestSide * Curves.easeOutCubic.transform(impact);
    final flare = Rect.fromCircle(center: center, radius: 32 + extent * .55);
    paint.shader = RadialGradient(
      colors: [
        Colors.white.withValues(alpha: fade * fade * .78),
        color.withValues(alpha: fade * .40),
        color.withValues(alpha: 0),
      ],
    ).createShader(flare);
    canvas.drawRect(Offset.zero & size, paint);
    paint
      ..shader = null
      ..color = color.withValues(alpha: fade * .74)
      ..strokeWidth = 2
      ..style = PaintingStyle.stroke;
    final ringRadius = 16 + extent * .59;
    if (spectrum.length > 1) {
      paint.shader = SweepGradient(
        colors: [for (final hue in spectrum) hue.withValues(alpha: fade)],
      ).createShader(Rect.fromCircle(center: center, radius: ringRadius));
    }
    canvas.drawCircle(center, ringRadius, paint);
    paint
      ..shader = null
      ..style = PaintingStyle.fill;
    for (var i = 0; i < 22; i++) {
      final angle = math.pi * 2 * i / 22;
      final direction = Offset(math.cos(angle), math.sin(angle));
      final distance = 14 + extent * (.38 + i % 4 * .12);
      final tip = center + direction * distance;
      paint
        ..color = Color.lerp(
          spectrum[i % spectrum.length],
          Colors.white,
          i % 3 == 0 ? .8 : .24,
        )!.withValues(alpha: fade)
        ..strokeWidth = 1.5 + fade * (i.isEven ? 2 : 1);
      canvas.drawLine(tip - direction * (6 + fade * 12), tip, paint);
    }
  }

  @override
  bool shouldRepaint(_GateLight oldDelegate) =>
      charge != oldDelegate.charge ||
      impact != oldDelegate.impact ||
      color != oldDelegate.color;
}
