// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:hugeicons/hugeicons.dart';

const blue = Color(0xff224cde);
const ink = Color(0xff11213a);
const muted = Color(0xff52637a);
const canvas = Color(0xfff4f6fa);
const surface = Color(0xffeff3fa);
const line = Color(0xffdfe6f1);
const navy = Color(0xff10264d);
const accent = Color(0xff9bf4d0);

ThemeData truthTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: blue,
    primary: blue,
    surface: Colors.white,
    onSurface: ink,
    onSurfaceVariant: muted,
  );
  const inputShape = OutlineInputBorder(
    borderRadius: BorderRadius.all(Radius.circular(14)),
    borderSide: BorderSide(color: line),
  );
  final theme = ThemeData(useMaterial3: true, colorScheme: scheme);
  return theme.copyWith(
    scaffoldBackgroundColor: canvas,
    textTheme: theme.textTheme.apply(bodyColor: ink, displayColor: ink),
    appBarTheme: const AppBarTheme(
      backgroundColor: canvas,
      foregroundColor: ink,
      scrolledUnderElevation: 0,
      centerTitle: false,
    ),
    navigationBarTheme: NavigationBarThemeData(
      height: 68,
      backgroundColor: Colors.white,
      elevation: 0,
      indicatorColor: const Color(0xffe6edff),
      indicatorShape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
      ),
      labelTextStyle: WidgetStateProperty.resolveWith(
        (states) => TextStyle(
          fontSize: 11,
          fontWeight: states.contains(WidgetState.selected)
              ? FontWeight.w800
              : FontWeight.w600,
          color: states.contains(WidgetState.selected) ? blue : muted,
        ),
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: Colors.white,
      border: inputShape,
      enabledBorder: inputShape,
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.all(Radius.circular(14)),
        borderSide: BorderSide(color: blue, width: 1.5),
      ),
      hintStyle: TextStyle(color: muted),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size(48, 48),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(13)),
        textStyle: const TextStyle(fontWeight: FontWeight.w700),
      ),
    ),
    chipTheme: theme.chipTheme.copyWith(
      backgroundColor: Colors.white,
      selectedColor: const Color(0xffe6edff),
      side: const BorderSide(color: line),
      labelStyle: const TextStyle(color: ink, fontWeight: FontWeight.w600),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: blue,
      foregroundColor: Colors.white,
      elevation: 2,
      extendedTextStyle: TextStyle(fontWeight: FontWeight.w700),
    ),
    cardTheme: const CardThemeData(
      elevation: 0,
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(18)),
        side: BorderSide(color: line),
      ),
    ),
  );
}

class IconTile extends StatelessWidget {
  const IconTile(this.icon, {super.key, this.color = blue, this.size = 42});
  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: color.withValues(alpha: .10),
      borderRadius: BorderRadius.circular(13),
    ),
    child: Icon(icon, size: size * .51, color: color),
  );
}

class DemoLabel extends StatelessWidget {
  const DemoLabel(this.label, {super.key});
  final String label;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Row(
      children: [
        const Icon(Icons.cloud_off_outlined, color: muted, size: 16),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            label,
            style: const TextStyle(
              color: muted,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );
}

class VerificationArtwork extends StatelessWidget {
  const VerificationArtwork({super.key});

  @override
  Widget build(BuildContext context) => const IgnorePointer(
    child: ExcludeSemantics(
      child: CustomPaint(
        painter: _VerificationRings(),
        child: SizedBox(
          width: 165,
          height: 165,
          child: Align(
            alignment: Alignment(.18, -.05),
            child: Icon(Icons.verified_user_outlined, color: accent, size: 43),
          ),
        ),
      ),
    ),
  );
}

class _VerificationRings extends CustomPainter {
  const _VerificationRings();

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * .57, size.height * .48);
    final outline = Paint()
      ..color = accent.withValues(alpha: .20)
      ..style = PaintingStyle.stroke;
    final fill = Paint()..color = accent.withValues(alpha: .08);
    canvas.drawCircle(center, 37, fill);
    for (final radius in [37.0, 53.0, 70.0]) {
      canvas.drawCircle(center, radius, outline);
    }
    final points = Paint()..color = accent;
    canvas.drawCircle(center + const Offset(44, -29), 3, points);
    canvas.drawCircle(center + const Offset(-24, 47), 2, points);
    canvas.drawCircle(center + const Offset(59, 37), 2, points);
  }

  @override
  bool shouldRepaint(_VerificationRings oldDelegate) => false;
}

class StatusTag extends StatelessWidget {
  const StatusTag(this.label, {super.key, required this.color, this.icon});
  final String label;
  final Color color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: color.withValues(alpha: .09),
      borderRadius: BorderRadius.circular(9),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, color: color, size: 14),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              style: TextStyle(
                color: color,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    ),
  );
}

enum NavigationIcon {
  home(HugeIcons.strokeRoundedHome01),
  alerts(HugeIcons.strokeRoundedShield01),
  debates(HugeIcons.strokeRoundedBubbleChat),
  polls(HugeIcons.strokeRoundedChartColumn),
  bot(HugeIcons.strokeRoundedRobot01),
  profile(HugeIcons.strokeRoundedUser);

  const NavigationIcon(this.icon);
  final List<List<dynamic>> icon;

  NavigationDestination destination(String label) => NavigationDestination(
    icon: HugeIcon(icon: icon, color: muted, size: 23, strokeWidth: 1.65),
    selectedIcon: HugeIcon(icon: icon, color: blue, size: 23, strokeWidth: 2.2),
    label: label,
  );
}
