// Keep compatibility with Flutter releases before Material moved packages.
// ignore: deprecated_member_use
import 'package:flutter/material.dart';

const strideMint = Color(0xff9ee3bb);
const strideAmber = Color(0xffffcc83);
const strideInk = Color(0xff101b19);
const stridePanel = Color(0xff1a2925);
const strideLine = Color(0xff30443d);
const strideText = Color(0xfff0f7ef);
const strideMuted = Color(0xffaebfb7);

const statSymbols = [
  (Icons.speed_rounded, Color(0xff84d7ff)),
  (Icons.favorite_rounded, Color(0xffff9caa)),
  (Icons.bolt_rounded, strideAmber),
  (Icons.local_fire_department_rounded, Color(0xffff996e)),
  (Icons.lightbulb_rounded, Color(0xffccb3ff)),
];

class StrideTabs<T> extends StatelessWidget {
  const StrideTabs({
    super.key,
    required this.options,
    required this.icons,
    required this.selected,
    required this.onChanged,
  });

  final Map<T, String> options;
  final Map<T, IconData> icons;
  final T selected;
  final ValueChanged<T> onChanged;

  @override
  Widget build(BuildContext context) => SegmentedButton<T>(
    showSelectedIcon: false,
    selected: {selected},
    onSelectionChanged: (values) => onChanged(values.single),
    segments: [
      for (final option in options.entries)
        ButtonSegment(
          value: option.key,
          label: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 6),
              Icon(icons[option.key], size: 19),
              const SizedBox(height: 2),
              Text(option.value, textAlign: TextAlign.center),
              const SizedBox(height: 6),
            ],
          ),
        ),
    ],
  );
}

ThemeData strideTheme() {
  final scheme =
      ColorScheme.fromSeed(
        seedColor: strideMint,
        brightness: Brightness.dark,
      ).copyWith(
        primary: strideAmber,
        onPrimary: const Color(0xff292010),
        secondary: strideMint,
        onSecondary: strideInk,
        surface: strideInk,
        onSurface: strideText,
        onSurfaceVariant: strideMuted,
        primaryContainer: const Color(0xff294237),
        onPrimaryContainer: strideText,
        secondaryContainer: const Color(0xff2a473b),
        onSecondaryContainer: strideMint,
        surfaceContainerLow: stridePanel,
        surfaceContainer: const Color(0xff20342d),
        outline: const Color(0xff789086),
        outlineVariant: strideLine,
        surfaceTint: Colors.transparent,
      );
  final base = ThemeData(colorScheme: scheme, useMaterial3: true);
  final type = base.textTheme;
  return base.copyWith(
    scaffoldBackgroundColor: strideInk,
    textTheme: type.copyWith(
      headlineMedium: type.headlineMedium?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -1,
      ),
      headlineSmall: type.headlineSmall?.copyWith(
        fontWeight: FontWeight.w800,
        letterSpacing: -.55,
      ),
      titleLarge: type.titleLarge?.copyWith(
        fontWeight: FontWeight.w700,
        letterSpacing: -.35,
      ),
      titleMedium: type.titleMedium?.copyWith(fontWeight: FontWeight.w700),
    ),
    cardTheme: CardThemeData(
      color: stridePanel,
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: const BorderSide(color: strideLine),
      ),
    ),
    appBarTheme: const AppBarTheme(
      backgroundColor: strideInk,
      foregroundColor: strideText,
      elevation: 0,
      scrolledUnderElevation: 0,
      titleSpacing: 18,
      titleTextStyle: TextStyle(
        color: strideText,
        fontSize: 23,
        letterSpacing: -.65,
        fontWeight: FontWeight.w800,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      elevation: 0,
      height: 66,
      backgroundColor: const Color(0xff15221e),
      indicatorColor: const Color(0xff304b3d),
      iconTheme: WidgetStateProperty.resolveWith(
        (states) => IconThemeData(
          color: states.contains(WidgetState.selected)
              ? strideMint
              : strideMuted,
        ),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          color: states.contains(WidgetState.selected)
              ? strideMint
              : strideMuted,
          fontSize: 11,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w700
              : FontWeight.w500,
        ),
      ),
    ),
    progressIndicatorTheme: const ProgressIndicatorThemeData(
      color: strideMint,
      linearTrackColor: strideLine,
      linearMinHeight: 6,
      borderRadius: BorderRadius.all(Radius.circular(20)),
    ),
    inputDecorationTheme: InputDecorationThemeData(
      filled: true,
      fillColor: stridePanel,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(14),
        borderSide: const BorderSide(color: strideLine),
      ),
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(44, 44),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: stridePanel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
    ),
  );
}

String strideNumber(int value) => value.toString().replaceAllMapped(
  RegExp(r'\B(?=(\d{3})+(?!\d))'),
  (_) => ',',
);

class StridePill extends StatelessWidget {
  const StridePill(this.text, {super.key, this.icon, this.color = strideMint});
  final String text;
  final IconData? icon;
  final Color color;
  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(50),
      border: Border.all(color: color.withValues(alpha: .28)),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, color: color, size: 15),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                color: color,
                fontWeight: FontWeight.w700,
                fontSize: 12,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

class StrideIcon extends StatelessWidget {
  const StrideIcon(
    this.icon, {
    super.key,
    this.color = strideMint,
    this.size = 42,
  });
  final IconData icon;
  final Color color;
  final double size;
  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color.withValues(alpha: .12),
      borderRadius: BorderRadius.circular(size / 3.4),
    ),
    alignment: Alignment.center,
    child: Icon(icon, size: size * .5, color: color),
  );
}

class StrideBanner extends StatelessWidget {
  const StrideBanner({
    super.key,
    required this.title,
    required this.caption,
    this.icon,
    this.illustrated = false,
    this.characterArt,
    this.accent = strideMint,
    this.footer,
  });
  final String title, caption;
  final IconData? icon;
  final bool illustrated;
  final Color accent;
  final Widget? footer;
  final String? characterArt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(23),
      child: Stack(
        children: [
          const Positioned.fill(child: ColoredBox(color: Color(0xff20372f))),
          if (characterArt case final String asset)
            Positioned.fill(
              child: Padding(
                padding: const EdgeInsets.all(8),
                child: FractionallySizedBox(
                  alignment: Alignment.centerRight,
                  widthFactor: .48,
                  child: Image.asset(
                    asset,
                    fit: BoxFit.contain,
                    alignment: Alignment.centerRight,
                    excludeFromSemantics: true,
                  ),
                ),
              ),
            ),
          if (illustrated)
            Positioned.fill(
              child: Image.asset(
                'assets/suncrest-hero.png',
                fit: BoxFit.cover,
                alignment: const Alignment(.45, -.1),
                excludeFromSemantics: true,
                errorBuilder: (_, _, _) => const SizedBox.shrink(),
              ),
            ),
          if (!illustrated && icon != null)
            Positioned(
              right: -10,
              top: -18,
              child: Icon(
                icon,
                size: 138,
                color: accent.withValues(alpha: .14),
              ),
            ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  stops: const [0, .54, 1],
                  colors: [
                    const Color(0xff10221d).withValues(
                      alpha: illustrated || characterArt != null ? .93 : .66,
                    ),
                    const Color(
                      0xff10221d,
                    ).withValues(alpha: illustrated ? .65 : .12),
                    const Color(0xff10221d).withValues(alpha: .04),
                  ],
                ),
                border: Border.all(color: const Color(0xff405b4e)),
                borderRadius: BorderRadius.circular(23),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(19),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  caption,
                  style: TextStyle(
                    color: accent,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                FractionallySizedBox(
                  widthFactor: illustrated || characterArt != null ? .82 : 1,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    title,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      color: strideText,
                    ),
                  ),
                ),
                if (footer != null) ...[const SizedBox(height: 13), footer!],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
