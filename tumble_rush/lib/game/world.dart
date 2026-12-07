import 'dart:math';
import 'dart:ui';

import 'level.dart';

const double kRacerRadius = 0.45;
const double kMaxSpeed = 6.0;
const double kAccel = 30.0;
const double kJumpSpeed = 7.5;
const double kGravity = 24.0;
const double kCountdown = 3.5; // seconds before GO

/// One bean on the course: the player or a bot.
class Racer {
  final String name;
  final Color color;
  final bool isPlayer;
  final double skill; // bots: 0.78..0.97; player: 1

  Offset pos = Offset.zero;
  Offset vel = Offset.zero;
  double z = 0, vz = 0;
  Offset face = const Offset(0, 1);
  double stun = 0, invuln = 0, jumpCooldown = 0;
  double fallT = -1; // >= 0 while falling
  bool finished = false, eliminated = false;
  int place = 0;
  int checkpoint = 0;

  // controls
  Offset input = Offset.zero;
  bool wantJump = false;

  // bot brain
  double laneX = 8;
  double thinkT = 0;
  double orbit = 0, orbitR = 5;

  Racer({required this.name, required this.color, this.isPlayer = false, this.skill = 1});

  bool get falling => fallT >= 0;
  bool get inPlay => !finished && !eliminated;

  void reset(Offset p) {
    pos = p;
    vel = Offset.zero;
    z = 0;
    vz = 0;
    face = const Offset(0, 1);
    stun = 0;
    invuln = 0;
    jumpCooldown = 0;
    fallT = -1;
    finished = false;
    eliminated = false;
    place = 0;
    checkpoint = 0;
    input = Offset.zero;
    wantJump = false;
  }
}

/// Runs one round: physics, obstacles, bots and who qualifies.
class GameWorld {
  final Level level;
  final List<Racer> racers;
  final int qualify; // how many go through (final: 1)
  final Random rng;

  double t = 0; // seconds since the round opened (countdown included)
  bool over = false;
  final List<Racer> finishOrder = []; // race
  final List<Racer> knockedOut = []; // survival, in order
  List<Racer> qualified = [];

  /// Survival ends after this many seconds; race times out after [raceLimit].
  static const survivalTime = 60.0;
  static const raceLimit = 150.0;

  GameWorld(this.level, this.racers, this.qualify, {Random? rng}) : rng = rng ?? Random() {
    _spawn();
  }

  double get gameTime => max(0, t - kCountdown);
  bool get started => t >= kCountdown;
  int get alive => racers.where((r) => !r.eliminated).length;
  int get finishedCount => finishOrder.length;
  double get timeLeft =>
      level.kind == RoundKind.survival ? max(0, survivalTime - gameTime) : max(0, raceLimit - gameTime);

  void _spawn() {
    final list = [...racers]..shuffle(rng);
    if (level.kind == RoundKind.race) {
      const perRow = 8;
      for (var i = 0; i < list.length; i++) {
        final row = i ~/ perRow, col = i % perRow;
        final x = 1.2 + col * (level.width - 2.4) / (perRow - 1);
        list[i].reset(Offset(x, -0.5 - row * 1.1));
        list[i].laneX = 1.5 + rng.nextDouble() * (level.width - 3);
      }
    } else {
      for (var i = 0; i < list.length; i++) {
        final a = 2 * pi * i / list.length;
        list[i].reset(Offset(cos(a), sin(a)) * (level.radius * 0.55));
        list[i].orbit = a;
        list[i].orbitR = 3 + rng.nextDouble() * (level.radius - 5);
      }
    }
  }

  /// Advance the round by [dt] seconds (call with small steps).
  void update(double dt) {
    if (over) return;
    t += dt;
    for (final b in level.bumpers) {
      b.pulse = max(0, b.pulse - dt);
    }
    if (!started) return;
    final gt = gameTime;

    // spinners (survival ones speed up over time)
    final speedUp = level.kind == RoundKind.survival ? 1 + gt / 35 : 1.0;
    for (final s in level.spinners) {
      s.speedNow = s.speed * speedUp;
      s.angle += s.speedNow * dt;
    }

    for (final r in racers) {
      if (!r.inPlay) continue;
      if (!r.isPlayer) _think(r, dt);
      _move(r, dt);
    }
    for (final r in racers) {
      if (!r.inPlay || r.falling) continue;
      _hitObstacles(r, gt);
    }
    _bumpRacers();
    for (final r in racers) {
      if (!r.inPlay || r.falling) continue;
      if (r.z <= 0 && !level.supported(r.pos)) r.fallT = 0;
      if (level.kind == RoundKind.race) _raceProgress(r);
    }
    _checkEnd(gt);
  }

  // ---------------------------------------------------------------- movement

  void _move(Racer r, double dt) {
    if (r.falling) {
      r.fallT += dt;
      if (r.fallT > 0.8) _afterFall(r);
      return;
    }
    r.stun = max(0, r.stun - dt);
    r.invuln = max(0, r.invuln - dt);
    r.jumpCooldown = max(0, r.jumpCooldown - dt);

    var input = r.input;
    if (input.distance > 1) input = input / input.distance;
    final speed = kMaxSpeed * (r.isPlayer ? 1.0 : r.skill);
    final target = input * speed;
    final control = (r.stun > 0 ? 0.25 : 1.0) * (r.z > 0 ? 0.6 : 1.0);
    final dv = target - r.vel;
    final maxDv = kAccel * dt * control;
    r.vel += dv.distance > maxDv ? dv / dv.distance * maxDv : dv;
    if (input.distance > 0.15) r.face = input / input.distance;

    if (r.wantJump && r.z <= 0 && r.jumpCooldown <= 0 && r.stun < 0.3) {
      r.vz = kJumpSpeed;
      r.jumpCooldown = 0.35;
    }
    r.wantJump = false;
    if (r.z > 0 || r.vz > 0) {
      r.vz -= kGravity * dt;
      r.z += r.vz * dt;
      if (r.z <= 0) {
        r.z = 0;
        r.vz = 0;
      }
    }
    r.pos += r.vel * dt;
  }

  void _afterFall(Racer r) {
    if (level.kind == RoundKind.survival) {
      r.eliminated = true;
      r.fallT = -1;
      knockedOut.add(r);
      return;
    }
    final cp = r.checkpoint;
    final y = level.checkpoints[cp] + 0.6;
    final x0 = r.pos.dx.clamp(1.0, level.width - 1.0) + (rng.nextDouble() - 0.5) * 3;
    final x = level.nearestFreeX(y, x0);
    r.reset(Offset(x, y));
    r.checkpoint = cp;
    r.invuln = 1.2;
    r.laneX = x;
  }

  void _raceProgress(Racer r) {
    final cps = level.checkpoints;
    while (r.checkpoint + 1 < cps.length && r.pos.dy >= cps[r.checkpoint + 1]) {
      r.checkpoint++;
    }
    if (r.pos.dy >= level.finishY) {
      r.finished = true;
      finishOrder.add(r);
      r.place = finishOrder.length;
    }
  }

  // --------------------------------------------------------------- collisions

  void _hitObstacles(Racer r, double gt) {
    const rad = kRacerRadius;

    for (final m in level.movers) {
      final rect = m.rectAt(gt);
      final cx = r.pos.dx.clamp(rect.left, rect.right);
      final cy = r.pos.dy.clamp(rect.top, rect.bottom);
      final d = r.pos - Offset(cx, cy);
      final dist = d.distance;
      if (dist >= rad) continue;
      Offset n;
      double pen;
      if (dist > 1e-6) {
        n = d / dist;
        pen = rad - dist;
      } else {
        final sides = <(Offset, double)>[
          (const Offset(-1, 0), r.pos.dx - rect.left),
          (const Offset(1, 0), rect.right - r.pos.dx),
          (const Offset(0, -1), r.pos.dy - rect.top),
          (const Offset(0, 1), rect.bottom - r.pos.dy),
        ]..sort((a, b) => a.$2.compareTo(b.$2));
        n = sides.first.$1;
        pen = sides.first.$2 + rad;
      }
      r.pos += n * pen;
      final vn = r.vel.dx * n.dx + r.vel.dy * n.dy;
      if (vn < 0) r.vel -= n * vn;
      final mv = m.velAt(gt);
      final mvn = mv.dx * n.dx + mv.dy * n.dy;
      if (mvn > 0) {
        r.vel += n * (mvn * 1.8);
        r.stun = max(r.stun, 0.25);
      }
    }

    if (r.invuln <= 0 && r.z < 0.55) {
      for (final s in level.spinners) {
        final a = s.a, b = s.b;
        final ab = b - a;
        final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
        var k = ((r.pos - a).dx * ab.dx + (r.pos - a).dy * ab.dy) / len2;
        k = k.clamp(0.0, 1.0);
        final q = a + ab * k;
        final d = r.pos - q;
        final dist = d.distance;
        if (dist >= rad + 0.18) continue;
        final side = dist > 1e-6 ? d / dist : Offset(-s.dir.dy, s.dir.dx);
        final arm = q - s.c;
        final pointVel = Offset(-arm.dy, arm.dx) * s.speedNow;
        final pv = pointVel.distance;
        final push = pv > 0.5 ? pointVel / pv : side;
        r.vel = push * (5 + pv * 1.3) + side * 1.5;
        r.vz = 3.5;
        r.z = 0.01;
        r.stun = 0.7;
        r.invuln = 0.3;
        r.pos = q + side * (rad + 0.2);
      }
    }

    if (r.z < 0.8) {
      for (final b in level.bumpers) {
        final d = r.pos - b.c;
        final dist = d.distance;
        if (dist >= b.r + rad) continue;
        final n = dist > 1e-6 ? d / dist : const Offset(0, -1);
        r.pos = b.c + n * (b.r + rad);
        r.vel = n * 10;
        r.stun = 0.35;
        b.pulse = 0.25;
      }
    }
  }

  void _bumpRacers() {
    final list = racers.where((r) => r.inPlay && !r.falling).toList();
    for (var i = 0; i < list.length; i++) {
      for (var j = i + 1; j < list.length; j++) {
        final a = list[i], b = list[j];
        if ((a.z - b.z).abs() > 0.6) continue;
        final d = b.pos - a.pos;
        final dist = d.distance;
        if (dist >= 2 * kRacerRadius || dist < 1e-6) continue;
        final n = d / dist;
        final overlap = 2 * kRacerRadius - dist;
        a.pos -= n * (overlap / 2);
        b.pos += n * (overlap / 2);
        final rel = (a.vel - b.vel);
        final along = rel.dx * n.dx + rel.dy * n.dy;
        if (along > 0) {
          a.vel -= n * (along * 0.6);
          b.vel += n * (along * 0.6);
        }
      }
    }
  }

  // ---------------------------------------------------------------- bots

  void _think(Racer b, double dt) {
    if (b.falling) return;
    b.thinkT -= dt;
    if (level.kind == RoundKind.race) {
      _thinkRace(b);
    } else {
      _thinkSurvival(b, dt);
    }
  }

  void _thinkRace(Racer b) {
    if (b.thinkT <= 0) {
      b.thinkT = 1.5 + rng.nextDouble() * 2;
      if (rng.nextDouble() < 0.35) {
        b.laneX = (b.laneX + (rng.nextDouble() - 0.5) * 5).clamp(1.2, level.width - 1.2);
      }
    }
    var tx = b.laneX;

    // Deep pits (bridges): head for floor. Short gaps: jump at the edge.
    for (final ahead in const [0.4, 1.2, 2.2, 3.4]) {
      final p = Offset(b.pos.dx, b.pos.dy + ahead);
      Pit? pit;
      for (final pt in level.pits) {
        if (pt.r.contains(p)) {
          pit = pt;
          break;
        }
      }
      if (pit == null) continue;
      if (pit.r.height > 3) {
        tx = level.nearestFreeX(pit.r.top + 0.5, b.pos.dx);
        b.laneX = tx;
      } else if (ahead < 1 && !level.inPit(b.pos) && b.z <= 0) {
        if (rng.nextDouble() < 0.55 + b.skill * 0.45) b.wantJump = true;
      }
      break;
    }
    // On a bridge: stay centred on it.
    if (level.inPit(Offset(b.pos.dx - 1.0, b.pos.dy)) || level.inPit(Offset(b.pos.dx + 1.0, b.pos.dy))) {
      tx = level.nearestFreeX(b.pos.dy + 0.8, b.pos.dx);
    }

    // Steer round bumpers.
    for (final bp in level.bumpers) {
      final dy = bp.c.dy - b.pos.dy;
      if (dy > 0 && dy < 3.2 && (bp.c.dx - tx).abs() < bp.r + 0.9) {
        tx = bp.c.dx + (b.pos.dx >= bp.c.dx ? 1 : -1) * (bp.r + 1.3);
      }
    }

    _jumpBars(b);

    final dx = ((tx - b.pos.dx) * 0.9).clamp(-1.0, 1.0);
    b.input = Offset(dx, 1.0);
  }

  void _thinkSurvival(Racer b, double dt) {
    if (b.thinkT <= 0) {
      b.thinkT = 1 + rng.nextDouble() * 2.5;
      b.orbitR = 2.5 + rng.nextDouble() * (level.radius - 4.5);
      b.orbit += (rng.nextDouble() - 0.5) * 2.5;
    }
    final target = Offset(cos(b.orbit), sin(b.orbit)) * b.orbitR;
    var d = target - b.pos;
    if (b.pos.distance > level.radius - 1.6) d = -b.pos; // edge: back to the middle
    final dist = d.distance;
    b.input = dist < 0.3 ? Offset.zero : d / dist * min(1.0, dist);
    _jumpBars(b);
  }

  void _jumpBars(Racer b) {
    if (b.z > 0 || b.jumpCooldown > 0) return;
    for (final s in level.spinners) {
      final a = s.a, e = s.b;
      final ab = e - a;
      final len2 = ab.dx * ab.dx + ab.dy * ab.dy;
      final k = (((b.pos - a).dx * ab.dx + (b.pos - a).dy * ab.dy) / len2).clamp(0.0, 1.0);
      final dist = (b.pos - (a + ab * k)).distance;
      if (dist < 1.15 && rng.nextDouble() < 0.16 * b.skill) {
        b.wantJump = true;
        return;
      }
    }
  }

  // ---------------------------------------------------------------- results

  void _checkEnd(double gt) {
    if (level.kind == RoundKind.race) {
      if (finishOrder.length >= qualify) {
        _finish(finishOrder.take(qualify).toList());
      } else if (gt >= raceLimit) {
        final rest = racers.where((r) => !r.finished).toList()
          ..sort((a, b) => b.pos.dy.compareTo(a.pos.dy));
        _finish([...finishOrder, ...rest].take(qualify).toList());
      }
    } else {
      final left = racers.where((r) => !r.eliminated).toList();
      if (left.length <= qualify || gt >= survivalTime) _finish(left);
    }
  }

  void _finish(List<Racer> q) {
    over = true;
    qualified = q;
    for (final r in racers) {
      if (!q.contains(r)) r.eliminated = true;
    }
  }

  /// Runs the rest of the round quickly (when the player is done or out).
  void fastForward() {
    var guard = 0;
    while (!over && guard < 60 * 200) {
      update(1 / 60);
      guard++;
    }
  }

  /// Where the player stands in the race right now (1 = leading).
  int raceRank(Racer r) {
    if (r.finished) return r.place;
    final ahead = racers.where((o) => o != r && !o.eliminated && (o.finished || o.pos.dy > r.pos.dy)).length;
    return ahead + 1;
  }
}
