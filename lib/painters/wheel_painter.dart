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
    final rLabel = outerR * 0.68;      // outer edge of the body labels
    final houses = chartState.houses;
    final rHouse = outerR * 0.42;      // outer edge of the house numbers
    // Aspect circle; shrinks to make room for the house numbers.
    final rAspect = outerR * (houses == null ? 0.42 : 0.35);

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
    _drawBodies(canvas, center, rZodiacInner, rLabel);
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

  void _drawBodies(
      Canvas canvas, Offset center, double rZodiacInner, double rLabel) {
    final positions = [
      for (final p in chartState.positions)
        if (kBodyById.containsKey(p.bodyId)) p
    ];
    final longitudes = [for (final p in positions) p.longitude];
    final houses = chartState.houses;
    final angleLines = [
      if (houses != null)
        for (final lon in [houses.ascendant, houses.midheaven]) ...[
          lon,
          lon + 180
        ]
    ];

    // Labels touch the circle at rLabel from inside, leaving the band outside
    // it to the connector lines. Near the top and bottom, where labels need the
    // most room along the wheel, there is a second row further in.
    Rect? boxOf(_BodyLabel label, double longitude, int row) {
      final a = _angle(longitude);
      if (row > 0 && _BodyLabel.isBeside(a)) return null;
      final size = label.sizeAt(a);
      final reach = (size.width * math.cos(a).abs() +
              size.height * math.sin(a).abs()) /
          2;
      return Rect.fromCenter(
          center: Offset.fromDirection(
              a, rLabel - row * label.rowDepth - reach),
          width: size.width,
          height: size.height);
    }

    // Prefer full-size labels clear of the angle lines. When crowded, shrink
    // them a little, then let them cross the lines, then shrink them further.
    final attempts = [
      if (angleLines.isNotEmpty)
        for (final scale in [1.0, 0.9, 0.8, 0.7]) (scale, angleLines),
      for (final scale in [1.0, 0.9, 0.8, 0.7, 0.6, 0.5, 0.4])
        (scale, const <double>[]),
    ];
    var labels = <_BodyLabel>[];
    List<LabelPlace>? placed;
    for (final (scale, lines) in attempts) {
      labels = [for (final p in positions) _BodyLabel(p, scale)];
      placed = placeLabels(
          longitudes, (i, lon, row) => boxOf(labels[i], lon, row),
          rows: 2, lines: lines);
      if (placed != null) break;
    }

    for (var i = 0; i < positions.length; i++) {
      final (:longitude, :row) =
          placed?[i] ?? (longitude: longitudes[i], row: 0);
      _drawConnector(canvas, center, positions[i], longitude, rZodiacInner,
          rLabel, row * labels[i].rowDepth);
      labels[i].paint(canvas, boxOf(labels[i], longitude, row)!.shift(center),
          _angle(longitude));
    }
  }

  /// A dot at the body's actual longitude, and a line from it to the label,
  /// which is [depth] further in than [rLabel].
  void _drawConnector(Canvas canvas, Offset center, BodyPosition pos,
      double labelLongitude, double rZodiacInner, double rLabel,
      double depth) {
    final color = kBodyById[pos.bodyId]!.color;
    final rDot = rZodiacInner - 3;
    final dot = _lonToOffset(center, rDot, pos.longitude);
    canvas.drawCircle(dot, 2.5, Paint()..color = color);

    // Curves round the wheel, as a straight line would cut across the labels
    // in between.
    final shift = labelLongitude - pos.longitude;
    final segments = math.max(1, shift.abs().ceil());
    final path = Path()..moveTo(dot.dx, dot.dy);
    for (var i = 1; i <= segments; i++) {
      final t = i / segments;
      final p = _lonToOffset(
          center, rDot + (rLabel - rDot) * t, pos.longitude + shift * t);
      path.lineTo(p.dx, p.dy);
    }
    if (depth > 0) {
      final end = _lonToOffset(center, rLabel - depth, labelLongitude);
      path.lineTo(end.dx, end.dy);
    }
    canvas.drawPath(
        path,
        Paint()
          ..color = color.withOpacity(0.7)
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8);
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

/// A body's glyph (with retrograde suffix) and its degree within the sign.
///
/// The degree goes beside the glyph on the sides of the wheel, where labels
/// follow each other vertically, and below it near the top and bottom, where
/// they follow each other horizontally. Either way they need little room along
/// the wheel, and so can stay close to their bodies.
class _BodyLabel {
  final TextPainter _glyph;
  final TextPainter _degree;
  final Size _beside;
  final Size _below;

  static const _gap = 2.0;
  static const _margin = 2.0;
  static const _tuck = 2.0; // blank space shared by a glyph and its degree

  _BodyLabel._(this._glyph, this._degree)
      : _beside = Size(_glyph.width + _gap + _degree.width + _margin,
            math.max(_glyph.height, _degree.height)),
        _below = Size(math.max(_glyph.width, _degree.width) + _margin,
            _glyph.height + _degree.height - _tuck);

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
    );
  }

  /// Whether the degree goes beside the glyph at a canvas angle: anywhere but
  /// within about 25° of the top and bottom.
  static bool isBeside(double angle) => math.cos(angle).abs() > 0.42;

  /// How much further in each row is than the one outside it. The extra room
  /// is for the curve of the wheel, as labels stay upright.
  double get rowDepth => _below.height + 5;

  Size sizeAt(double angle) => isBeside(angle) ? _beside : _below;

  void paint(Canvas canvas, Rect box, double angle) {
    if (isBeside(angle)) {
      final left = box.left + _margin / 2;
      final middle = box.center.dy;
      _glyph.paint(canvas, Offset(left, middle - _glyph.height / 2));
      _degree.paint(canvas,
          Offset(left + _glyph.width + _gap, middle - _degree.height / 2));
    } else {
      final middle = box.center.dx;
      _glyph.paint(canvas, Offset(middle - _glyph.width / 2, box.top));
      _degree.paint(canvas,
          Offset(middle - _degree.width / 2, box.bottom - _degree.height));
    }
  }
}
