import 'dart:math';

import 'package:flutter/material.dart';

import 'level.dart';
import 'world.dart';

const voidColor = Color(0xFF5EC8F7);

/// Draws the round from above: floor, obstacles, beans, the crown.
class GamePainter extends CustomPainter {
  final GameWorld world;
  final Racer focus; // the camera follows this racer
  GamePainter(this.world, this.focus);

  late double _s; // pixels per world unit
  late Offset _cam; // world point at the camera anchor
  late Offset _anchor; // screen point the camera looks at

  Offset _p(Offset w) => Offset(_anchor.dx + (w.dx - _cam.dx) * _s, _anchor.dy - (w.dy - _cam.dy) * _s);

  Rect _r(Rect w) {
    final a = _p(Offset(w.left, w.bottom));
    final b = _p(Offset(w.right, w.top));
    return Rect.fromPoints(a, b);
  }

  @override
  void paint(Canvas canvas, Size size) {
    final level = world.level;
    canvas.drawRect(Offset.zero & size, Paint()..color = voidColor);
    _drawClouds(canvas, size);

    if (level.kind == RoundKind.race) {
      _s = size.width / (level.width + 1.6);
      _anchor = Offset(size.width / 2, size.height * 0.68);
      final y = focus.inPlay ? focus.pos.dy : (focus.finished ? level.finishY : focus.pos.dy);
      _cam = Offset(level.width / 2, y.clamp(2.0, level.endY - 6));
      _drawTrack(canvas, size, level);
    } else {
      _s = min(size.width, size.height) / (level.radius * 2 + 2.4);
      _anchor = Offset(size.width / 2, size.height * 0.5);
      _cam = Offset.zero;
      _drawArena(canvas, level);
    }

    for (final m in level.movers) {
      final rr = _r(m.rectAt(world.gameTime));
      canvas.drawRRect(RRect.fromRectAndRadius(rr.shift(Offset(0, _s * 0.25)), Radius.circular(_s * 0.25)),
          Paint()..color = Colors.black.withValues(alpha: 0.18));
      canvas.drawRRect(RRect.fromRectAndRadius(rr, Radius.circular(_s * 0.25)), Paint()..color = const Color(0xFFE84855));
      canvas.drawRRect(
          RRect.fromRectAndRadius(rr.deflate(_s * 0.15), Radius.circular(_s * 0.18)),
          Paint()
            ..color = Colors.white.withValues(alpha: 0.35)
            ..style = PaintingStyle.stroke
            ..strokeWidth = _s * 0.08);
    }

    for (final b in level.bumpers) {
      final c = _p(b.c);
      final r = b.r * _s * (1 + b.pulse * 0.6);
      canvas.drawCircle(c + Offset(0, _s * 0.2), r, Paint()..color = Colors.black.withValues(alpha: 0.18));
      canvas.drawCircle(c, r, Paint()..color = const Color(0xFFFF4FA3));
      canvas.drawCircle(c, r * 0.62, Paint()..color = Colors.white);
      canvas.drawCircle(c, r * 0.4, Paint()..color = const Color(0xFFFF4FA3));
    }

    // beans: lower on screen first so overlaps look right
    final beans = world.racers.where((r) => r.inPlay || (r.falling && !r.eliminated)).toList()
      ..sort((a, b) => b.pos.dy.compareTo(a.pos.dy));
    for (final r in beans) {
      _drawShadow(canvas, r);
    }

    // spinners drawn between shadows and beans so jumping beans pass over them
    for (final s in level.spinners) {
      final a = _p(s.a), b = _p(s.b);
      canvas.drawLine(a + Offset(0, _s * 0.2), b + Offset(0, _s * 0.2), Paint()
        ..color = Colors.black.withValues(alpha: 0.2)
        ..strokeWidth = _s * 0.42
        ..strokeCap = StrokeCap.round);
      canvas.drawLine(a, b, Paint()
        ..color = const Color(0xFF7B3FE4)
        ..strokeWidth = _s * 0.42
        ..strokeCap = StrokeCap.round);
      canvas.drawLine(a, b, Paint()
        ..color = const Color(0xFFFFD23F)
        ..strokeWidth = _s * 0.12
        ..strokeCap = StrokeCap.round);
      canvas.drawCircle(_p(s.c), _s * 0.45, Paint()..color = const Color(0xFF4A1FA8));
    }

    for (final r in beans) {
      _drawBean(canvas, r);
    }
  }

  void _drawClouds(Canvas canvas, Size size) {
    final paint = Paint()..color = Colors.white.withValues(alpha: 0.35);
    final shift = (world.t * 12) % (size.width + 200);
    for (var i = 0; i < 5; i++) {
      final x = (i * 173.0 + shift) % (size.width + 200) - 100;
      final y = 80.0 + i * size.height / 5.5;
      canvas.drawOval(Rect.fromCenter(center: Offset(x, y), width: 130, height: 46), paint);
      canvas.drawOval(Rect.fromCenter(center: Offset(x + 40, y - 14), width: 80, height: 40), paint);
    }
  }

  void _drawTrack(Canvas canvas, Size size, Level level) {
    // floor in coloured stripes
    final top = _cam.dy + (_anchor.dy) / _s + 2;
    final bottom = _cam.dy - (size.height - _anchor.dy) / _s - 2;
    final y0 = max(-4.0, bottom.floorToDouble());
    final y1 = min(level.endY, top.ceilToDouble());
    final edge = Paint()..color = const Color(0xFFCC8A2E);
    canvas.drawRect(_r(Rect.fromLTRB(-0.25, y0, level.width + 0.25, y1)).shift(Offset(0, _s * 0.3)), edge);
    for (var y = (y0 / 4).floor() * 4.0; y < y1; y += 4) {
      final band = Rect.fromLTRB(0, max(y, y0), level.width, min(y + 4, y1));
      if (band.height <= 0) continue;
      final even = ((y / 4).floor()) % 2 == 0;
      canvas.drawRect(_r(band), Paint()..color = even ? const Color(0xFFFFE3A3) : const Color(0xFFFFD27F));
    }
    // checkpoint flags
    for (final c in level.checkpoints.skip(1)) {
      final a = _p(Offset(0, c)), b = _p(Offset(level.width, c));
      canvas.drawLine(a, b, Paint()
        ..color = Colors.white.withValues(alpha: 0.6)
        ..strokeWidth = 2);
    }
    // pits
    for (final pit in level.pits) {
      final rr = _r(pit.r);
      canvas.drawRect(rr, Paint()..color = voidColor);
      canvas.drawRect(Rect.fromLTWH(rr.left, rr.bottom - _s * 0.2, rr.width, _s * 0.2),
          Paint()..color = const Color(0xFFCC8A2E));
    }
    // finish line: checkers
    final f = level.finishY;
    const cells = 16;
    for (var i = 0; i < cells; i++) {
      for (var j = 0; j < 2; j++) {
        final cell = Rect.fromLTWH(i * level.width / cells, f + j * 0.5, level.width / cells, 0.5);
        canvas.drawRect(_r(cell), Paint()..color = (i + j).isEven ? Colors.black87 : Colors.white);
      }
    }
    if (level.crown) _drawCrown(canvas, _p(Offset(level.width / 2, f + 2.4)), _s * 1.6);
    final tp = TextPainter(
      text: TextSpan(
          text: level.crown ? '' : 'FINISH',
          style: TextStyle(color: const Color(0xFFCC6A00), fontSize: _s * 0.9, fontWeight: FontWeight.w900)),
      textDirection: TextDirection.ltr,
    )..layout();
    tp.paint(canvas, _p(Offset(level.width / 2, f + 2.2)) - Offset(tp.width / 2, tp.height / 2));
  }

  void _drawArena(Canvas canvas, Level level) {
    final c = _p(Offset.zero);
    canvas.drawCircle(c + Offset(0, _s * 0.45), level.radius * _s, Paint()..color = const Color(0xFFCC8A2E));
    canvas.drawCircle(c, level.radius * _s, Paint()..color = const Color(0xFFFFD27F));
    for (var i = 1; i <= 3; i++) {
      canvas.drawCircle(
          c,
          level.radius * _s * i / 4,
          Paint()
            ..color = const Color(0xFFFFE3A3)
            ..style = PaintingStyle.stroke
            ..strokeWidth = _s * 0.5);
    }
  }

  void _drawCrown(Canvas canvas, Offset c, double size) {
    final bob = sin(world.t * 3) * size * 0.08;
    final o = c + Offset(0, bob);
    final path = Path()
      ..moveTo(o.dx - size * 0.5, o.dy + size * 0.3)
      ..lineTo(o.dx - size * 0.55, o.dy - size * 0.25)
      ..lineTo(o.dx - size * 0.25, o.dy + size * 0.02)
      ..lineTo(o.dx, o.dy - size * 0.4)
      ..lineTo(o.dx + size * 0.25, o.dy + size * 0.02)
      ..lineTo(o.dx + size * 0.55, o.dy - size * 0.25)
      ..lineTo(o.dx + size * 0.5, o.dy + size * 0.3)
      ..close();
    canvas.drawCircle(o, size * 0.75, Paint()..color = Colors.white.withValues(alpha: 0.35));
    canvas.drawPath(path, Paint()..color = const Color(0xFFFFC107));
    canvas.drawPath(path, Paint()
      ..color = const Color(0xFFB8860B)
      ..style = PaintingStyle.stroke
      ..strokeWidth = size * 0.05);
    for (final dx in [-0.55, 0.0, 0.55]) {
      canvas.drawCircle(Offset(o.dx + dx * size, o.dy - (dx == 0 ? 0.4 : 0.25) * size), size * 0.07,
          Paint()..color = const Color(0xFFE53935));
    }
  }

  void _drawShadow(Canvas canvas, Racer r) {
    if (r.falling) return;
    final c = _p(r.pos);
    final k = 1 / (1 + r.z * 0.4);
    canvas.drawOval(Rect.fromCenter(center: c + Offset(0, _s * 0.18), width: _s * 0.9 * k, height: _s * 0.5 * k),
        Paint()..color = Colors.black.withValues(alpha: 0.25 * k));
  }

  void _drawBean(Canvas canvas, Racer r) {
    var scale = 1.0;
    var lift = r.z * _s * 0.55;
    if (r.falling) {
      scale = max(0.05, 1 - r.fallT / 0.8);
      lift = -r.fallT * _s * 1.5;
    }
    final c = _p(r.pos) - Offset(0, lift + _s * 0.3);
    final w = _s * 0.95 * scale, h = _s * 1.15 * scale;
    final body = Rect.fromCenter(center: c, width: w, height: h);
    final rr = RRect.fromRectAndRadius(body, Radius.circular(w * 0.5));
    canvas.drawRRect(rr, Paint()..color = r.color);
    canvas.drawRRect(
        rr,
        Paint()
          ..color = Colors.black.withValues(alpha: 0.35)
          ..style = PaintingStyle.stroke
          ..strokeWidth = max(1, _s * 0.06));
    // shine
    canvas.drawOval(
        Rect.fromCenter(center: c + Offset(-w * 0.18, -h * 0.25), width: w * 0.25, height: h * 0.18),
        Paint()..color = Colors.white.withValues(alpha: 0.45));
    // face visor + eyes looking where it moves
    final look = Offset(r.face.dx, -r.face.dy) * (w * 0.08);
    final visor = Rect.fromCenter(center: c + Offset(0, -h * 0.1) + look, width: w * 0.72, height: h * 0.3);
    canvas.drawRRect(RRect.fromRectAndRadius(visor, Radius.circular(h * 0.15)), Paint()..color = Colors.white);
    final stunned = r.stun > 0.2;
    for (final ex in [-0.17, 0.17]) {
      final e = visor.center + Offset(ex * w, 0) + look * 0.6;
      if (stunned) {
        final p = Paint()
          ..color = Colors.black87
          ..strokeWidth = max(1, _s * 0.05);
        final d = w * 0.06;
        canvas.drawLine(e - Offset(d, d), e + Offset(d, d), p);
        canvas.drawLine(e - Offset(-d, d), e + Offset(-d, d), p);
      } else {
        canvas.drawCircle(e, w * 0.07, Paint()..color = Colors.black87);
      }
    }
    if (r.isPlayer) {
      final tip = c - Offset(0, h * 0.75);
      final arrow = Path()
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(tip.dx - _s * 0.28, tip.dy - _s * 0.4)
        ..lineTo(tip.dx + _s * 0.28, tip.dy - _s * 0.4)
        ..close();
      canvas.drawPath(arrow, Paint()..color = const Color(0xFFFFEB3B));
      canvas.drawPath(arrow, Paint()
        ..color = Colors.black54
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}
