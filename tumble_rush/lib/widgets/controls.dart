import 'package:flutter/material.dart';

/// Thumb joystick: drag anywhere in its area. Reports a direction with length 0..1
/// in screen terms (x right, y down).
class Joystick extends StatefulWidget {
  final ValueChanged<Offset> onChanged;
  final double size;
  const Joystick({super.key, required this.onChanged, this.size = 150});

  @override
  State<Joystick> createState() => _JoystickState();
}

class _JoystickState extends State<Joystick> {
  Offset _knob = Offset.zero;

  void _update(Offset local) {
    final r = widget.size / 2;
    var d = local - Offset(r, r);
    if (d.distance > r) d = d / d.distance * r;
    setState(() => _knob = d);
    widget.onChanged(d / r);
  }

  void _end() {
    setState(() => _knob = Offset.zero);
    widget.onChanged(Offset.zero);
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.size;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onPanStart: (d) => _update(d.localPosition),
      onPanUpdate: (d) => _update(d.localPosition),
      onPanEnd: (_) => _end(),
      onPanCancel: _end,
      child: SizedBox(
        width: s,
        height: s,
        child: Stack(children: [
          Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: Colors.white.withValues(alpha: 0.22),
              border: Border.all(color: Colors.white.withValues(alpha: 0.6), width: 3),
            ),
          ),
          Positioned(
            left: s / 2 - s * 0.2 + _knob.dx,
            top: s / 2 - s * 0.2 + _knob.dy,
            child: Container(
              width: s * 0.4,
              height: s * 0.4,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.85),
                boxShadow: const [BoxShadow(blurRadius: 6, color: Colors.black26)],
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

/// Big round JUMP button.
class JumpButton extends StatefulWidget {
  final VoidCallback onPressed;
  final double size;
  const JumpButton({super.key, required this.onPressed, this.size = 100});

  @override
  State<JumpButton> createState() => _JumpButtonState();
}

class _JumpButtonState extends State<JumpButton> {
  bool _down = false;

  @override
  Widget build(BuildContext context) {
    return Listener(
      onPointerDown: (_) {
        setState(() => _down = true);
        widget.onPressed();
      },
      onPointerUp: (_) => setState(() => _down = false),
      onPointerCancel: (_) => setState(() => _down = false),
      child: AnimatedScale(
        scale: _down ? 0.9 : 1,
        duration: const Duration(milliseconds: 80),
        child: Container(
          width: widget.size,
          height: widget.size,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: const Color(0xFFFFC233),
            border: Border.all(color: Colors.white, width: 4),
            boxShadow: const [BoxShadow(blurRadius: 8, color: Colors.black26, offset: Offset(0, 3))],
          ),
          alignment: Alignment.center,
          child: const Text('JUMP',
              style: TextStyle(fontWeight: FontWeight.w900, fontSize: 20, color: Color(0xFF5A3A00))),
        ),
      ),
    );
  }
}

/// Chunky outlined game text.
class GameText extends StatelessWidget {
  final String text;
  final double size;
  final Color color;
  const GameText(this.text, {super.key, this.size = 28, this.color = Colors.white});

  @override
  Widget build(BuildContext context) {
    return Stack(children: [
      Text(text,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w900,
            foreground: Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = size * 0.18
              ..color = const Color(0xFF2B1B5A),
          )),
      Text(text,
          textAlign: TextAlign.center,
          style: TextStyle(fontSize: size, fontWeight: FontWeight.w900, color: color)),
    ]);
  }
}
