import 'dart:math';
import 'dart:ui';

import 'level.dart';
import 'world.dart';

/// One show: 24 racers, 3 knockout rounds, one crown.
class Match {
  static const totalRacers = 24;

  final List<Racer> all;
  final Racer player;
  List<Racer> alive;
  int round = 0;

  Match._(this.all, this.player) : alive = [...all];

  factory Match.start(String playerName, Color playerColor, {Random? rng}) {
    final r = rng ?? Random();
    final player = Racer(name: playerName.isEmpty ? 'You' : playerName, color: playerColor, isPlayer: true);
    final names = [..._botNames]..shuffle(r);
    final bots = [
      for (var i = 0; i < totalRacers - 1; i++)
        Racer(
          name: names[i % names.length],
          color: beanColors[(i + 1) % beanColors.length],
          skill: 0.78 + r.nextDouble() * 0.19,
        ),
    ];
    return Match._([player, ...bots], player);
  }

  static const rounds = 3;

  /// How many go through in each round.
  int get qualifyCount => switch (round) { 0 => 12, 1 => 6, _ => 1 };

  Level buildLevel() => switch (round) { 0 => buildRace(), 1 => buildSurvival(), _ => buildFinal() };

  bool get isFinal => round == rounds - 1;

  GameWorld newWorld({Random? rng}) => GameWorld(buildLevel(), alive, qualifyCount, rng: rng);

  /// Takes the round's result. Returns true if the player is still in.
  bool applyResult(GameWorld w) {
    alive = [...w.qualified];
    return alive.contains(player);
  }

  void nextRound() => round++;
}

const beanColors = <Color>[
  Color(0xFFFF5A5F), // red
  Color(0xFF3D9BFF), // blue
  Color(0xFFFFC233), // yellow
  Color(0xFF2ECC71), // green
  Color(0xFFB36BFF), // purple
  Color(0xFFFF8A3D), // orange
  Color(0xFFFF6FB5), // pink
  Color(0xFF20C9C1), // teal
  Color(0xFF8D6E63), // brown
  Color(0xFFECEFF1), // white
];

const _botNames = [
  'Wobbles', 'Jellybean', 'Noodle', 'Pickles', 'Bouncy', 'Sprinkles', 'Tater', 'Gizmo', 'Mochi',
  'Waffles', 'Peanut', 'Bubbles', 'Ziggy', 'Pudding', 'Turbo', 'Biscuit', 'Doodle', 'Muffin',
  'Rascal', 'Snickers', 'Pogo', 'Taco', 'Nugget', 'Fizz', 'Boomer', 'Kiwi', 'Marbles', 'Zoom',
];
