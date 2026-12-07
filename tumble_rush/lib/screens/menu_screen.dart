import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../game/match.dart';
import '../widgets/controls.dart';
import 'game_screen.dart';

/// Saved on the phone: name, colour and crowns won.
class Prefs {
  static Future<SharedPreferences?> _p() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  static Future<(String, int, int)> load() async {
    final p = await _p();
    return (p?.getString('name') ?? '', p?.getInt('color') ?? 0, p?.getInt('crowns') ?? 0);
  }

  static Future<void> save(String name, int color) async {
    final p = await _p();
    await p?.setString('name', name);
    await p?.setInt('color', color);
  }

  static Future<void> addCrown() async {
    final p = await _p();
    if (p == null) return;
    await p.setInt('crowns', (p.getInt('crowns') ?? 0) + 1);
  }
}

class MenuScreen extends StatefulWidget {
  const MenuScreen({super.key});

  @override
  State<MenuScreen> createState() => _MenuScreenState();
}

class _MenuScreenState extends State<MenuScreen> {
  final _name = TextEditingController();
  int _color = 0;
  int _crowns = 0;

  @override
  void initState() {
    super.initState();
    Prefs.load().then((v) {
      if (!mounted) return;
      setState(() {
        _name.text = v.$1;
        _color = v.$2.clamp(0, beanColors.length - 1);
        _crowns = v.$3;
      });
    });
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _play() {
    final name = _name.text.trim();
    Prefs.save(name, _color);
    final match = Match.start(name, beanColors[_color]);
    Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => GameScreen(match: match)));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFF6A5CFF), Color(0xFF5EC8F7)],
          ),
        ),
        child: SafeArea(
          child: ListView(padding: const EdgeInsets.all(24), children: [
            const SizedBox(height: 24),
            const Center(child: GameText('TUMBLE', size: 56, color: Color(0xFFFFD23F))),
            const Center(child: GameText('RUSH', size: 56, color: Color(0xFFFF6FB5))),
            const SizedBox(height: 8),
            const Center(child: GameText('24 beans. 3 rounds. 1 crown.', size: 18)),
            const SizedBox(height: 28),
            Center(child: _bean(beanColors[_color], 110)),
            const SizedBox(height: 16),
            Row(mainAxisAlignment: MainAxisAlignment.center, children: [
              const Icon(Icons.emoji_events_rounded, color: Color(0xFFFFC107), size: 30),
              const SizedBox(width: 6),
              GameText('$_crowns ${_crowns == 1 ? 'crown' : 'crowns'}', size: 22),
            ]),
            const SizedBox(height: 20),
            TextField(
              controller: _name,
              maxLength: 14,
              textCapitalization: TextCapitalization.words,
              decoration: InputDecoration(
                filled: true,
                fillColor: Colors.white,
                hintText: 'Your name',
                counterText: '',
                prefixIcon: const Icon(Icons.person_rounded),
                border: OutlineInputBorder(borderRadius: BorderRadius.circular(16)),
              ),
            ),
            const SizedBox(height: 16),
            const GameText('Pick your colour', size: 18),
            const SizedBox(height: 10),
            Wrap(alignment: WrapAlignment.center, spacing: 10, runSpacing: 10, children: [
              for (var i = 0; i < beanColors.length; i++)
                GestureDetector(
                  onTap: () => setState(() => _color = i),
                  child: Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: beanColors[i],
                      shape: BoxShape.circle,
                      border: Border.all(color: i == _color ? Colors.white : Colors.black26, width: i == _color ? 4 : 2),
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 30),
            FilledButton(
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(64),
                backgroundColor: const Color(0xFFFFC233),
                foregroundColor: const Color(0xFF5A3A00),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              ),
              onPressed: _play,
              child: const Text('PLAY', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900)),
            ),
            const SizedBox(height: 22),
            const GameText('How to play', size: 18),
            const SizedBox(height: 6),
            const Text(
              'Left thumb: drag to run.  Right thumb: JUMP.\n'
              'Round 1 Bumper Dash: race to the finish, top 12 go through.\n'
              'Round 2 Spin Out: jump the spinning bars, stay on the platform, last 6 go through.\n'
              'Round 3 Crown Climb: first to the crown wins!',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600, height: 1.4),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _bean(Color color, double h) {
    final w = h * 0.82;
    return SizedBox(
      width: w,
      height: h,
      child: Stack(children: [
        Container(
          decoration: BoxDecoration(
            color: color,
            borderRadius: BorderRadius.circular(w / 2),
            border: Border.all(color: Colors.black38, width: 3),
            boxShadow: const [BoxShadow(blurRadius: 10, color: Colors.black26, offset: Offset(0, 6))],
          ),
        ),
        Positioned(
          left: w * 0.14,
          right: w * 0.14,
          top: h * 0.26,
          height: h * 0.28,
          child: Container(
            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(h)),
            child: Row(mainAxisAlignment: MainAxisAlignment.spaceEvenly, children: [
              for (var i = 0; i < 2; i++)
                Container(
                  width: w * 0.12,
                  height: w * 0.12,
                  decoration: const BoxDecoration(color: Colors.black87, shape: BoxShape.circle),
                ),
            ]),
          ),
        ),
      ]),
    );
  }
}
