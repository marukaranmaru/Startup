import 'dart:math';
import 'dart:ui';

/// World units: the race track is [Level.width] wide (x) and runs upwards (y grows
/// towards the finish). Rects use top = smaller y, bottom = larger y.

enum RoundKind { race, survival }

/// A hole in the floor: racers on the ground over it fall.
class Pit {
  final Rect r;
  const Pit(this.r);
}

/// A tall block that slides back and forth and shoves racers.
class Mover {
  final Rect base;
  final Offset amp;
  final double speed;
  final double phase;
  const Mover(this.base, this.amp, this.speed, [this.phase = 0]);

  Rect rectAt(double t) => base.shift(amp * sin(t * speed + phase));
  Offset velAt(double t) => amp * (cos(t * speed + phase) * speed);
}

/// A low bar spinning around its centre. Jump over it or get knocked flying.
class Spinner {
  final Offset c;
  final double half; // half length
  final double speed; // radians per second (negative = clockwise)
  double angle;
  double speedNow;
  Spinner(this.c, this.half, this.speed, [this.angle = 0]) : speedNow = speed;

  Offset get dir => Offset(cos(angle), sin(angle));
  Offset get a => c - dir * half;
  Offset get b => c + dir * half;
}

/// A bouncy round bumper.
class Bumper {
  final Offset c;
  final double r;
  double pulse = 0;
  Bumper(this.c, this.r);
}

class Level {
  final String title;
  final String hint;
  final RoundKind kind;
  final double width; // race only
  final double finishY; // race only
  final double endY; // race only: floor ends here
  final double radius; // survival only: arena radius
  final List<Pit> pits;
  final List<Mover> movers;
  final List<Spinner> spinners;
  final List<Bumper> bumpers;
  final List<double> checkpoints; // race: respawn rows (y)
  final bool crown; // final: a crown waits at the finish

  Level({
    required this.title,
    required this.hint,
    required this.kind,
    this.width = 16,
    this.finishY = 0,
    this.endY = 0,
    this.radius = 0,
    this.pits = const [],
    this.movers = const [],
    this.spinners = const [],
    this.bumpers = const [],
    this.checkpoints = const [0],
    this.crown = false,
  });

  bool inPit(Offset p) {
    for (final pit in pits) {
      if (pit.r.contains(p)) return true;
    }
    return false;
  }

  /// Is there floor under [p]?
  bool supported(Offset p) {
    if (kind == RoundKind.survival) return p.distance <= radius;
    if (p.dx < 0 || p.dx > width || p.dy < -4 || p.dy > endY) return false;
    return !inPit(p);
  }

  /// The x nearest to [fromX] on row [y] that has floor.
  double nearestFreeX(double y, double fromX) {
    double best = fromX;
    double bestD = double.infinity;
    for (double x = 0.7; x <= width - 0.7; x += 0.2) {
      if (inPit(Offset(x, y))) continue;
      // prefer the middle of a bridge, not its edge
      if (inPit(Offset(x - 0.5, y)) || inPit(Offset(x + 0.5, y))) continue;
      final d = (x - fromX).abs();
      if (d < bestD) {
        bestD = d;
        best = x;
      }
    }
    return best;
  }
}

/// Round 1: a long obstacle course. Half the field qualifies.
Level buildRace() {
  const w = 16.0;
  return Level(
    title: 'Bumper Dash',
    hint: 'Reach the finish! Jump the gaps and the spinning bars.',
    kind: RoundKind.race,
    width: w,
    finishY: 128,
    endY: 133,
    checkpoints: const [0, 31, 50, 64, 83, 99, 115],
    bumpers: [
      Bumper(const Offset(3, 17), 1.1),
      Bumper(const Offset(8, 20), 1.3),
      Bumper(const Offset(13, 17), 1.1),
      Bumper(const Offset(5.5, 25), 1.2),
      Bumper(const Offset(10.5, 25), 1.2),
      Bumper(const Offset(8, 29), 1.0),
      Bumper(const Offset(3, 116.5), 1.0),
      Bumper(const Offset(13, 116.5), 1.0),
    ],
    spinners: [
      Spinner(const Offset(4.5, 37), 4.2, 1.6),
      Spinner(const Offset(11.5, 44), 4.2, -1.8, 1.0),
      Spinner(const Offset(8, 106), 7.6, 0.9),
    ],
    pits: const [
      // jump gaps (full width)
      Pit(Rect.fromLTRB(0, 53, w, 55)),
      Pit(Rect.fromLTRB(0, 58, w, 60.2)),
      // three narrow bridges
      Pit(Rect.fromLTRB(0, 85, 2, 97)),
      Pit(Rect.fromLTRB(4, 85, 7, 97)),
      Pit(Rect.fromLTRB(9, 85, 12, 97)),
      Pit(Rect.fromLTRB(14, 85, w, 97)),
    ],
    movers: const [
      Mover(Rect.fromLTRB(6, 67, 10, 68.5), Offset(6, 0), 1.4),
      Mover(Rect.fromLTRB(6, 71.5, 10, 73), Offset(-6, 0), 1.7),
      Mover(Rect.fromLTRB(6, 76, 10, 77.5), Offset(5.5, 0), 2.0, 1.2),
      Mover(Rect.fromLTRB(6, 120, 10, 121.5), Offset(5.5, 0), 1.3),
    ],
  );
}

/// Round 2: survive on a round platform with two spinning bars.
Level buildSurvival() {
  const r = 9.0;
  return Level(
    title: 'Spin Out',
    hint: 'Stay on the platform! Jump the bars. They speed up...',
    kind: RoundKind.survival,
    radius: r,
    spinners: [
      Spinner(Offset.zero, r + 0.6, 1.0),
      Spinner(Offset.zero, r * 0.62, -1.35, pi / 2),
    ],
    bumpers: [Bumper(Offset.zero, 0.9)],
  );
}

/// Round 3: the final. A short, hard course. First to the crown wins.
Level buildFinal() {
  const w = 16.0;
  return Level(
    title: 'Crown Climb',
    hint: 'First to grab the crown wins!',
    kind: RoundKind.race,
    width: w,
    finishY: 96,
    endY: 100,
    crown: true,
    checkpoints: const [0, 22, 40, 58, 76],
    spinners: [
      Spinner(const Offset(8, 14), 7.6, 1.5),
      Spinner(const Offset(4.5, 49), 3.8, -2.0),
      Spinner(const Offset(11.5, 49), 3.8, 2.0),
      Spinner(const Offset(8, 66), 3.6, 1.7),
      Spinner(const Offset(8, 84), 7.6, -1.2),
    ],
    pits: const [
      Pit(Rect.fromLTRB(0, 24, w, 26.2)),
      Pit(Rect.fromLTRB(0, 30, 3, 37)),
      Pit(Rect.fromLTRB(5, 30, 11, 37)),
      Pit(Rect.fromLTRB(13, 30, w, 37)),
      Pit(Rect.fromLTRB(0, 60, 5, 72)),
      Pit(Rect.fromLTRB(7, 60, 9, 72)),
      Pit(Rect.fromLTRB(11, 60, w, 72)),
    ],
    movers: const [
      Mover(Rect.fromLTRB(6, 42, 10, 43.5), Offset(6, 0), 1.8),
    ],
    bumpers: [
      Bumper(const Offset(4, 7), 1.0),
      Bumper(const Offset(12, 7), 1.0),
      Bumper(const Offset(8, 52), 0.9),
      Bumper(const Offset(3.5, 90), 0.9),
      Bumper(const Offset(12.5, 90), 0.9),
    ],
  );
}
