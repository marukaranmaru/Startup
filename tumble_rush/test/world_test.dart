import 'dart:math';
import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:tumble_rush/game/level.dart';
import 'package:tumble_rush/game/match.dart';
import 'package:tumble_rush/game/world.dart';

void main() {
  GameWorld play(Match m, int seed) {
    final w = m.newWorld(rng: Random(seed));
    var guard = 0;
    while (!w.over && guard < 60 * 200) {
      w.update(1 / 60);
      guard++;
    }
    return w;
  }

  test('bots can finish the race and 12 qualify', () {
    final m = Match.start('Tester', beanColors.first, rng: Random(1));
    final w = play(m, 1);
    expect(w.over, isTrue);
    expect(w.qualified.length, 12);
    expect(w.finishOrder.length, greaterThanOrEqualTo(6), reason: 'bots should be able to reach the finish');
  });

  test('a whole show ends with one winner', () {
    final m = Match.start('Tester', beanColors.first, rng: Random(2));
    // let the player be a bot too, so they can play the rounds
    for (var round = 0; round < Match.rounds; round++) {
      final w = play(m, 10 + round);
      expect(w.over, isTrue);
      expect(w.qualified, isNotEmpty);
      m.alive = [...w.qualified];
      if (round < Match.rounds - 1) m.nextRound();
    }
    expect(m.alive.length, 1);
  });

  test('floor and pits', () {
    final race = buildRace();
    expect(race.supported(const Offset(8, 10)), isTrue);
    expect(race.supported(const Offset(8, 54)), isFalse); // jump gap
    expect(race.supported(const Offset(-1, 10)), isFalse); // off the side
    expect(race.supported(const Offset(3, 90)), isTrue); // bridge
    expect(race.nearestFreeX(90, 5.5), anyOf(closeTo(3, 0.6), closeTo(8, 0.6)));
    final arena = buildSurvival();
    expect(arena.supported(const Offset(3, 3)), isTrue);
    expect(arena.supported(const Offset(9, 9)), isFalse);
  });
}
