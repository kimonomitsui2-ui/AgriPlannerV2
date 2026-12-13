import 'package:flutter/material.dart';

/// Fixed brand colours: never inherit `colorScheme.primary` (green).
const Color kPinkHogColor = Color(0xFFF48FB1);
const Color kPinkHogSnout = Color(0xFFFFF0F5);
const Color kHogDark = Color(0xFF3E2723);

/// Brand mark: a hog/pog head drawn with primitives so it scales cleanly and
/// needs no image asset. Material Icons ships no pig glyph, so this replaces
/// the former generic pet icon on the login and dashboard brand surfaces.
///
/// Recognizable pig cues at small sizes (32–64 px):
///   - broad snout disc low on the face, lighter tone
///   - two nostril dots on the snout
///   - floppy ears sweeping outward from the top of the head
///   - small round eyes above the snout
class HogIcon extends StatelessWidget {
  final double size;

  const HogIcon({super.key, this.size = 32});

  @override
  Widget build(BuildContext context) {
    // Fixed-size box keeps the mark square in stretchy/constrained layouts.
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _HogPainter()),
    );
  }
}

/// Compact piglet mark: rounder head, smaller round ears and a shorter snout.
class PigletIcon extends StatelessWidget {
  final double size;

  const PigletIcon({super.key, this.size = 32});

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _PigletPainter()),
    );
  }
}

class _HogPainter extends CustomPainter {
  const _HogPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Fixed warm tones — a pig is pink, with contrast so the snout reads.
    final fill = Paint()..color = kPinkHogColor;

    // ---------- Floppy ears (hog, not rabbit) ----------
    // Broad ears that start at the top of the head and sweep out then down,
    // hanging beside the face instead of perking up.
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.28, h * 0.13)
        ..quadraticBezierTo(w * 0.06, h * 0.11, w * 0.02, h * 0.26)
        ..quadraticBezierTo(w * 0.05, h * 0.42, w * 0.22, h * 0.44)
        ..quadraticBezierTo(w * 0.30, h * 0.38, w * 0.34, h * 0.28)
        ..close(),
      fill,
    );
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.72, h * 0.13)
        ..quadraticBezierTo(w * 0.94, h * 0.11, w * 0.98, h * 0.26)
        ..quadraticBezierTo(w * 0.95, h * 0.42, w * 0.78, h * 0.44)
        ..quadraticBezierTo(w * 0.70, h * 0.38, w * 0.66, h * 0.28)
        ..close(),
      fill,
    );

    // ---------- Head ----------
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.50, h * 0.50),
        width: w * 0.90,
        height: h * 0.76,
      ),
      fill,
    );

    // ---------- Snout (the key "pig" cue) ----------
    // Broad, soft oval low on the face, in pig-pink so it reads at a glance.
    final snout = Paint()..color = kPinkHogSnout;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.50, h * 0.68),
        width: w * 0.52,
        height: h * 0.30,
      ),
      snout,
    );

    // ---------- Nostrils ----------
    final nostril = Paint()..color = kHogDark;
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.39, h * 0.68),
        width: w * 0.065,
        height: h * 0.09,
      ),
      nostril,
    );
    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.61, h * 0.68),
        width: w * 0.065,
        height: h * 0.09,
      ),
      nostril,
    );

    // ---------- Eyes ----------
    final eye = Paint()..color = kHogDark;
    canvas.drawCircle(Offset(w * 0.30, h * 0.42), w * 0.04, eye);
    canvas.drawCircle(Offset(w * 0.70, h * 0.42), w * 0.04, eye);
  }

  @override
  bool shouldRepaint(_HogPainter oldDelegate) => false;
}

class _PigletPainter extends CustomPainter {
  const _PigletPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final fill = Paint()..color = kPinkHogColor;

    canvas.drawCircle(Offset(w * 0.22, h * 0.36), w * 0.12, fill);
    canvas.drawCircle(Offset(w * 0.78, h * 0.36), w * 0.12, fill);
    canvas.drawCircle(Offset(w * 0.50, h * 0.52), w * 0.34, fill);

    canvas.drawOval(
      Rect.fromCenter(
        center: Offset(w * 0.50, h * 0.64),
        width: w * 0.30,
        height: h * 0.18,
      ),
      Paint()..color = kPinkHogSnout,
    );

    final dark = Paint()..color = kHogDark;
    canvas.drawCircle(Offset(w * 0.30, h * 0.43), w * 0.035, dark);
    canvas.drawCircle(Offset(w * 0.70, h * 0.43), w * 0.035, dark);
    canvas.drawCircle(Offset(w * 0.45, h * 0.64), w * 0.025, dark);
    canvas.drawCircle(Offset(w * 0.55, h * 0.64), w * 0.025, dark);
  }

  @override
  bool shouldRepaint(_PigletPainter oldDelegate) => false;
}
