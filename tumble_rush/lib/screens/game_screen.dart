import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import '../game/level.dart';
import '../game/match.dart';
import '../game/painter.dart';
import '../game/world.dart';
import '../widgets/controls.dart';
import 'menu_screen.dart';

/// One round: the course, the controls, the countdown and the result.
class GameScreen extends StatefulWidget {
  final Match match;
  const GameScreen({super.key, required this.match});

  @override
  State<GameScreen> createState() => _GameScreenState();
}

class _GameScreenState extends State<GameScreen> with SingleTickerProviderStateMixin {
  late final GameWorld world = widget.match.newWorld();
  late final Ticker _ticker;
  Duration _last = Duration.zero;
  double _acc = 0;
  bool _resultHandled = false;
  bool _playerIn = false;

  Match get match => widget.match;
  Racer get me => match.player;

  @override
  void initState() {
    super.initState();
    _ticker = createTicker(_tick)..start();
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  void _tick(Duration now) {
    var dt = (now - _last).inMicroseconds / 1e6;
    _last = now;
    if (dt > 0.05) dt = 0.05;
    _acc += dt;
    const step = 1 / 120;
    while (_acc >= step) {
      world.update(step);
      _acc -= step;
    }
    if (world.over && !_resultHandled) {
      _resultHandled = true;
      _playerIn = match.applyResult(world);
      if (_playerIn && match.isFinal) Prefs.addCrown();
    }
    setState(() {});
  }

  void _skip() {
    world.fastForward();
  }

  void _next() {
    if (_playerIn && !match.isFinal) {
      match.nextRound();
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => GameScreen(match: match)));
    } else {
      Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const MenuScreen()), (_) => false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final level = world.level;
    final playerDone = me.finished || me.eliminated;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _confirmQuit();
      },
      child: Scaffold(
        body: Stack(children: [
          Positioned.fill(child: CustomPaint(painter: GamePainter(world, _focus()))),
          SafeArea(child: _hud(level)),
          if (!world.started) _countdown(level),
          if (world.started && !world.over && playerDone) _waiting(),
          if (world.over) _result(),
          if (!playerDone && !world.over)
            Positioned(
              left: 20,
              bottom: 28,
              child: SafeArea(
                child: Joystick(
                  onChanged: (d) => me.input = Offset(d.dx, -d.dy),
                ),
              ),
            ),
          if (!playerDone && !world.over)
            Positioned(
              right: 26,
              bottom: 52,
              child: SafeArea(child: JumpButton(onPressed: () => me.wantJump = true)),
            ),
        ]),
      ),
    );
  }

  /// Camera: the player, or the leader once the player is out.
  Racer _focus() {
    if (me.inPlay || me.falling) return me;
    if (world.level.kind == RoundKind.race) {
      final running = world.racers.where((r) => r.inPlay).toList()
        ..sort((a, b) => b.pos.dy.compareTo(a.pos.dy));
      if (running.isNotEmpty) return running.first;
    }
    return me;
  }

  Future<void> _confirmQuit() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Leave the show?'),
        content: const Text('You will lose your place.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Stay')),
          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Leave')),
        ],
      ),
    );
    if (ok == true && mounted) {
      Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const MenuScreen()), (_) => false);
    }
  }

  Widget _hud(Level level) {
    final race = level.kind == RoundKind.race;
    final status = race
        ? (match.isFinal ? 'First to the crown wins' : 'Qualified ${world.finishedCount} / ${world.qualify}')
        : 'Alive ${world.alive} · ${world.qualify} go through';
    final secs = world.timeLeft.ceil();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
      child: Column(children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _pill('Round ${match.round + 1}/${Match.rounds}'),
          const Spacer(),
          GameText(level.title, size: 22),
          const Spacer(),
          IconButton.filledTonal(onPressed: _confirmQuit, icon: const Icon(Icons.close_rounded)),
        ]),
        const SizedBox(height: 6),
        Row(children: [
          _pill(status),
          const Spacer(),
          if (race && me.inPlay) _pill('Position ${world.raceRank(me)}'),
          const SizedBox(width: 6),
          _pill('${secs ~/ 60}:${(secs % 60).toString().padLeft(2, '0')}'),
        ]),
      ]),
    );
  }

  Widget _pill(String text) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: const Color(0xFF2B1B5A).withValues(alpha: 0.75),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Text(text, style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w800)),
      );

  Widget _countdown(Level level) {
    final left = kCountdown - world.t;
    final n = left.ceil();
    final big = left > 3 ? '' : (n <= 0 ? 'GO!' : '$n');
    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: 0.25),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(28),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          GameText(level.title.toUpperCase(), size: 40, color: const Color(0xFFFFD23F)),
          const SizedBox(height: 8),
          GameText(level.hint, size: 18),
          const SizedBox(height: 8),
          GameText(match.isFinal ? 'FINAL ROUND' : 'Top ${world.qualify} of ${world.racers.length} go through',
              size: 18, color: const Color(0xFFB3E5FC)),
          const SizedBox(height: 24),
          GameText(big, size: 96),
        ]),
      ),
    );
  }

  Widget _waiting() {
    final good = me.finished;
    return Positioned(
      left: 0,
      right: 0,
      bottom: 40,
      child: Column(children: [
        GameText(good ? 'QUALIFIED!' : 'ELIMINATED', size: 42, color: good ? const Color(0xFF7CFC9A) : const Color(0xFFFF6B6B)),
        const SizedBox(height: 6),
        GameText(good ? 'Waiting for the others...' : 'Watching the rest...', size: 18),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: _skip,
          icon: const Icon(Icons.fast_forward_rounded),
          label: const Text('Skip to results'),
        ),
      ]),
    );
  }

  Widget _result() {
    final winner = _playerIn && match.isFinal;
    final title = winner ? 'YOU WIN THE CROWN!' : (_playerIn ? 'QUALIFIED!' : 'ELIMINATED');
    final color = winner
        ? const Color(0xFFFFD23F)
        : (_playerIn ? const Color(0xFF7CFC9A) : const Color(0xFFFF6B6B));
    final champ = match.isFinal && world.qualified.isNotEmpty ? world.qualified.first : null;
    final sub = winner
        ? 'Out of ${Match.totalRacers} beans, you are the last one standing!'
        : _playerIn
            ? '${world.qualified.length} beans go through to round ${match.round + 2}.'
            : champ != null
                ? '${champ.name} grabbed the crown.'
                : 'Knocked out in round ${match.round + 1}. Try again!';
    return Positioned.fill(
      child: Container(
        color: Colors.black.withValues(alpha: 0.45),
        alignment: Alignment.center,
        padding: const EdgeInsets.all(24),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (winner) const Icon(Icons.emoji_events_rounded, size: 110, color: Color(0xFFFFC107)),
          GameText(title, size: 40, color: color),
          const SizedBox(height: 10),
          GameText(sub, size: 18),
          const SizedBox(height: 18),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final r in world.qualified.take(12))
                Chip(
                  avatar: CircleAvatar(backgroundColor: r.color),
                  label: Text(r.isPlayer ? '${r.name} (you)' : r.name),
                ),
            ],
          ),
          const SizedBox(height: 22),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(220, 56),
              backgroundColor: const Color(0xFFFFC233),
              foregroundColor: const Color(0xFF5A3A00),
            ),
            onPressed: _next,
            child: Text(_playerIn && !match.isFinal ? 'NEXT ROUND' : 'BACK TO MENU',
                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w900)),
          ),
        ]),
      ),
    );
  }
}
