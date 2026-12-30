import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/aspect.dart';
import '../models/body_position.dart';
import '../models/celestial_body_definition.dart';
import '../models/house_cusps.dart';
import '../providers/chart_provider.dart';
import 'label_layout.dart';

// ── Coordinate helpers ───────────────────────────────────────────────────
//
// Convention: the Ascendant is at the 9-o'clock position (left), or 0° Aries
// when the place, and so the Ascendant, is unknown.
// Ecliptic longitude increases counterclockwise on screen.
//
//   canvas angle = π - (L - L_left) × π/180
//
// Verification with 0° Aries on the left:
//   L=0   (Aries)     → angle π     → LEFT   (9 o'clock) ✓
//   L=90  (Cancer)    → angle π/2   → BOTTOM (6 o'clock) ✓
//   L=180 (Libra)     → angle 0     → RIGHT  (3 o'clock) ✓
//   L=270 (Capricorn) → angle -π/2  → TOP   (12 o'clock) ✓

// ── Zodiac data ───────────────────────────────────────────────────────────

const List<String> _kSignGlyphs = [
  '♈', '♉', '♊', '♋', '♌', '♍',
  '♎', '♏', '♐', '♑', '♒', '♓',
];

// Traditional elemental colors (semi-transparent fills for zodiac segments).
const List<Color> _kSignColors = [
  Color(0x33FF6633), // Aries   – fire
  Color(0x3366AA44), // Taurus  – earth
  Color(0x3366BBDD), // Gemini  – air
  Color(0x334466CC), // Cancer  – water
  Color(0x33FF6633), // Leo     – fire
  Color(0x3366AA44), // Virgo   – earth
  Color(0x3366BBDD), // Libra   – air
  Color(0x334466CC), // Scorpio – water
  Color(0x33FF6633), // Sagittarius – fire
  Color(0x3366AA44), // Capricorn   – earth
  Color(0x3366BBDD), // Aquarius    – air
  Color(0x334466CC), // Pisces      – water
];

// ── Painter ───────────────────────────────────────────────────────────────

class WheelPainter extends CustomPainter {
  final ChartState chartState;

  const WheelPainter(this.chartState);

  /// Canvas angle of an ecliptic longitude.
  double _angle(double longitude) =>
      math.pi -
      (longitude - (chartState.houses?.ascendant ?? 0)) * math.pi / 180.0;

  Offset _lonToOffset(Offset center, double r, double longitude) {
    final a = _angle(longitude);
    return Offset(center.dx + r * math.cos(a), center.dy + r * math.sin(a));
  }

  @override
  void paint(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final cy = size.height / 2;
    final center = Offset(cx, cy);
    final outerR = math.min(cx, cy) - 6;

    // Radii as fractions of outerR.
    final rOuter = outerR;
    final rTickOuter = outerR * 0.97;
    final rZodiacOuter = outerR * 0.88;
    final rZodiacInner = outerR * 0.72;
    final rBodyLine = outerR * 0.68;    // where the "pointer" tick sits
    final rGlyph = outerR * 0.60;      // glyph centre radius
    final houses = chartState.houses;
    final rHouse = outerR * 0.50;      // outer edge of the house numbers
    // Aspect circle; shrinks to make room for the house numbers.
    final rAspect = outerR * (houses == null ? 0.48 : 0.43);

    // ── Background ─────────────────────────────────────────────────────
    final bgPaint = Paint()..color = const Color(0xFF0D1B2A);
    canvas.drawCircle(center, rOuter, bgPaint);

    // ── Zodiac ring ────────────────────────────────────────────────────
    _drawZodiacRing(canvas, center, rZodiacOuter, rZodiacInner);

    // ── Degree tick marks in the outer band (rTickOuter → rZodiacOuter) ─
    _drawDegreeMarks(canvas, center, rTickOuter, rZodiacOuter);

    // ── Sign glyphs ────────────────────────────────────────────────────
    _drawSignGlyphs(canvas, center,
        (rZodiacOuter + rTickOuter) / 2, rZodiacOuter, rZodiacInner);

    // ── Reference circles ──────────────────────────────────────────────
    final ringPaint = Paint()
      ..color = const Color(0xFF334466)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0;
    canvas.drawCircle(center, rOuter, ringPaint);
    canvas.drawCircle(center, rZodiacOuter, ringPaint);
    canvas.drawCircle(center, rZodiacInner, ringPaint);
    canvas.drawCircle(center, rAspect,
        Paint()..color = const Color(0xFF223355)..style = PaintingStyle.stroke..strokeWidth = 0.5);

    // ── Houses ─────────────────────────────────────────────────────────
    if (houses != null) {
      canvas.drawCircle(center, rHouse, Paint()
        ..color = const Color(0xFF223355)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.5);
      _drawHouses(canvas, center, houses,
          rCusp: rZodiacInner,
          rNumber: (rHouse + rAspect) / 2,
          rInner: rAspect,
          rLabel: (rOuter + rZodiacOuter) / 2);
    }

    // ── Aspect lines ───────────────────────────────────────────────────
    if (chartState.positions.isNotEmpty) {
      _drawAspectLines(canvas, center, rAspect, chartState.positions,
          chartState.aspects);
    }

    // ── Bodies ─────────────────────────────────────────────────────────
    _drawBodies(canvas, center, rZodiacInner, rBodyLine, rGlyph);
  }

  // ── Houses ────────────────────────────────────────────────────────────

  void _drawHouses(Canvas canvas, Offset center, HouseCusps houses,
      {required double rCusp,
      required double rNumber,
      required double rInner,
      required double rLabel}) {
    final cuspPaint = Paint()
      ..color = const Color(0xFF3F5577)
      ..strokeWidth = 0.8;
    for (int i = 0; i < 12; i++) {
      canvas.drawLine(_lonToOffset(center, rInner, houses.cusps[i]),
          _lonToOffset(center, rCusp, houses.cusps[i]), cuspPaint);
      _drawCenteredText(
          canvas,
          _lonToOffset(center, rNumber, houses.middleOf(i)),
          '${i + 1}',
          const TextStyle(color: Color(0xFF8899BB), fontSize: 9));
    }

    // The four angles, drawn from the chart's own values.
    const color = Color(0xFFE8C872);
    final anglePaint = Paint()
      ..color = color
      ..strokeWidth = 1.4;
    for (final (label, lon) in [
      ('AC', houses.ascendant),
      ('DC', houses.ascendant + 180),
      ('MC', houses.midheaven),
      ('IC', houses.midheaven + 180),
    ]) {
      canvas.drawLine(_lonToOffset(center, rInner, lon),
          _lonToOffset(center, rCusp, lon), anglePaint);
      final at = _lonToOffset(center, rLabel, lon);
      canvas.drawCircle(at, 9, Paint()..color = const Color(0xFF0D1B2A));
      _drawCenteredText(canvas, at, label,
          const TextStyle(
              color: color, fontSize: 10, fontWeight: FontWeight.w700));
    }
  }

  // ── Zodiac ring segments ──────────────────────────────────────────────

  void _drawZodiacRing(
      Canvas canvas, Offset center, double rOuter, double rInner) {
    final rect = Rect.fromCircle(center: center, radius: rOuter);
    final innerRect = Rect.fromCircle(center: center, radius: rInner);
    for (int i = 0; i < 12; i++) {
      // Segment fill
      final fillPaint = Paint()
        ..color = _kSignColors[i]
        ..style = PaintingStyle.fill;
      final path = Path()
        ..arcTo(rect, _startAngle(i), -math.pi / 6, false)
        ..arcTo(innerRect, _startAngle(i + 1), math.pi / 6, false)
        ..close();
      canvas.drawPath(path, fillPaint);

      // Radial divider at each 30° boundary
      final divPaint = Paint()
        ..color = const Color(0xFF334466)
        ..strokeWidth = 0.8;
      final pOuter = _lonToOffset(center, rOuter, i * 30.0);
      final pInner = _lonToOffset(center, rInner, i * 30.0);
      canvas.drawLine(pOuter, pInner, divPaint);
    }
  }

  double _startAngle(int signIndex) => _angle(signIndex * 30.0);

  // ── Degree ticks ──────────────────────────────────────────────────────

  void _drawDegreeMarks(
      Canvas canvas, Offset center, double rOuter, double rZodiacOuter) {
    for (int deg = 0; deg < 360; deg++) {
      double tickLen;
      double strokeW;
      Color col;
      if (deg % 30 == 0) {
        tickLen = (rZodiacOuter - rOuter) * 0.9;
        strokeW = 1.2;
        col = const Color(0xFF667799);
      } else if (deg % 10 == 0) {
        tickLen = (rZodiacOuter - rOuter) * 0.55;
        strokeW = 0.9;
        col = const Color(0xFF445566);
      } else if (deg % 5 == 0) {
        tickLen = (rZodiacOuter - rOuter) * 0.38;
        strokeW = 0.7;
        col = const Color(0xFF334455);
      } else {
        tickLen = (rZodiacOuter - rOuter) * 0.20;
        strokeW = 0.5;
        col = const Color(0xFF223344);
      }
      final paint = Paint()
        ..color = col
        ..strokeWidth = strokeW;
      final pOuter = _lonToOffset(center, rZodiacOuter, deg.toDouble());
      final pInner =
          _lonToOffset(center, rZodiacOuter - tickLen, deg.toDouble());
      canvas.drawLine(pOuter, pInner, paint);
    }
  }

  // ── Sign glyphs ───────────────────────────────────────────────────────

  void _drawSignGlyphs(Canvas canvas, Offset center, double rLabel,
      double rOuter, double rInner) {
    for (int i = 0; i < 12; i++) {
      final midLon = i * 30.0 + 15.0;
      final pos = _lonToOffset(center, (rOuter + rInner) / 2, midLon);
      _drawCenteredText(canvas, pos, _kSignGlyphs[i],
          const TextStyle(color: Color(0xFFCCCCCC), fontSize: 13));
    }
  }

  // ── Aspect lines ──────────────────────────────────────────────────────

  void _drawAspectLines(Canvas canvas, Offset center, double rAspect,
      List<BodyPosition> positions, List<Aspect> aspects) {
    // Build longitude lookup
    final lonByBodyId = {for (final p in positions) p.bodyId: p.longitude};

    for (final aspect in aspects) {
      final lonA = lonByBodyId[aspect.bodyIdA];
      final lonB = lonByBodyId[aspect.bodyIdB];
      if (lonA == null || lonB == null) continue;

      final def = kAspectDefs
          .firstWhere((d) => d.type == aspect.type);

      // Opacity diminishes with orb (tight aspect = more opaque).
      final alpha = ((1 - aspect.orb / def.orb) * 0.55).clamp(0.1, 0.55);
      final paint = Paint()
        ..color = def.color.withOpacity(alpha)
        ..strokeWidth = 1.0;

      canvas.drawLine(
        _lonToOffset(center, rAspect, lonA),
        _lonToOffset(center, rAspect, lonB),
        paint,
      );
    }
  }

  // ── Bodies ────────────────────────────────────────────────────────────

  void _drawBodies(Canvas canvas, Offset center, double rZodiacInner,
      double rBodyLine, double rGlyph) {
    final positions = [
      for (final p in chartState.positions)
        if (kBodyById.containsKey(p.bodyId)) p
    ];
    final longitudes = [for (final p in positions) p.longitude];

    // Spread the labels so none overlap, shrinking them only when the circle
    // is too crowded to fit them all at full size.
    const minScale = 0.4;
    for (var scale = 1.0;; scale -= 0.1) {
      final labels = [for (final p in positions) _BodyLabel(p, scale)];
      final spread = spreadLabels(longitudes, [for (final l in labels) l.bounds],
          (lon) => _lonToOffset(center, rGlyph, lon));
      if (spread == null && scale > minScale) continue;
      for (var i = 0; i < positions.length; i++) {
        _drawBody(canvas, center, positions[i], labels[i],
            (spread ?? longitudes)[i], rZodiacInner, rBodyLine, rGlyph);
      }
      return;
    }
  }

  void _drawBody(Canvas canvas, Offset center, BodyPosition pos,
      _BodyLabel label, double displayLongitude,
      double rZodiacInner, double rBodyLine, double rGlyph) {
    final color = kBodyById[pos.bodyId]!.color;

    // Dot at actual longitude on the inner zodiac circle boundary.
    final dotPos = _lonToOffset(center, rZodiacInner - 3, pos.longitude);
    canvas.drawCircle(dotPos, 2.5, Paint()..color = color);

    // Connector line from the dot to the label
    // (only drawn when the display longitude differs from actual).
    final tickOuter = _lonToOffset(center, rBodyLine, displayLongitude);
    if ((displayLongitude - pos.longitude).abs() > 2) {
      final linePaint = Paint()
        ..color = color.withOpacity(0.4)
        ..strokeWidth = 0.7;
      canvas.drawLine(dotPos, tickOuter, linePaint);
    }

    // Tick mark at display longitude on the body line circle.
    final tickPaint = Paint()
      ..color = color.withOpacity(0.7)
      ..strokeWidth = 1.0;
    final tickInner = _lonToOffset(center, rBodyLine - 5, displayLongitude);
    canvas.drawLine(tickOuter, tickInner, tickPaint);

    label.paint(canvas, _lonToOffset(center, rGlyph, displayLongitude));
  }

  // ── Text helper ───────────────────────────────────────────────────────

  void _drawCenteredText(Canvas canvas, Offset center, String text,
      TextStyle style) {
    final tp = _layoutText(text, style);
    tp.paint(canvas, center - Offset(tp.width / 2, tp.height / 2));
  }

  @override
  bool shouldRepaint(WheelPainter oldDelegate) =>
      oldDelegate.chartState != chartState;
}

TextPainter _layoutText(String text, TextStyle style) => TextPainter(
      text: TextSpan(text: text, style: style),
      textDirection: TextDirection.ltr,
    )..layout();

/// A body's glyph (with retrograde suffix) and, below it, its degree within
/// the sign.
class _BodyLabel {
  final TextPainter _glyph;
  final TextPainter _degree;
  final Offset _degreeCenter;

  _BodyLabel._(this._glyph, this._degree, this._degreeCenter);

  factory _BodyLabel(BodyPosition pos, double scale) {
    final def = kBodyById[pos.bodyId]!;
    return _BodyLabel._(
      _layoutText(
          pos.isRetrograde ? '${def.glyph}R' : def.glyph,
          TextStyle(
            color: def.color,
            fontSize: (def.glyph.length == 1 ? 12.0 : 9.0) * scale,
            fontWeight: FontWeight.w600,
          )),
      _layoutText(
          '${pos.degreeInSign}°'
          '${pos.minuteInDegree.toString().padLeft(2, '0')}\'',
          TextStyle(color: const Color(0xFF8899AA), fontSize: 7.5 * scale)),
      Offset(0, 13 * scale),
    );
  }

  /// Bounds relative to the centre of the glyph, with a little side margin.
  Rect get bounds => Rect.fromCenter(
          center: Offset.zero, width: _glyph.width, height: _glyph.height)
      .expandToInclude(Rect.fromCenter(
          center: _degreeCenter,
          width: _degree.width + 3,
          height: _degree.height));

  void paint(Canvas canvas, Offset at) {
    _glyph.paint(canvas, at - _glyph.size.center(Offset.zero));
    _degree.paint(
        canvas, at + _degreeCenter - _degree.size.center(Offset.zero));
  }
}
