import 'dart:async';

import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// A mic button for a text box: tap it and speak, and the words are typed into
/// [controller]. Tap again to stop. Uses the phone's own speech recognition.
class MicButton extends StatefulWidget {
  final TextEditingController controller;

  /// Called with the words as they are heard.
  final ValueChanged<String>? onChanged;

  /// Called once with the final words.
  final ValueChanged<String>? onDone;

  const MicButton({super.key, required this.controller, this.onChanged, this.onDone});

  @override
  State<MicButton> createState() => _MicButtonState();
}

class _MicButtonState extends State<MicButton> {
  static final SpeechToText _speech = SpeechToText();
  static bool? _available;

  bool _listening = false;
  Timer? _watch;

  @override
  void dispose() {
    _watch?.cancel();
    if (_listening) _speech.stop();
    super.dispose();
  }

  void _finish() {
    _watch?.cancel();
    if (mounted) setState(() => _listening = false);
  }

  Future<void> _toggle() async {
    if (_listening) {
      await _speech.stop();
      _finish();
      return;
    }
    try {
      _available ??= await _speech.initialize();
    } catch (_) {
      _available = false;
    }
    if (_available != true) {
      _available = null; // ask again next time (e.g. after allowing the mic)
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
            content: Text('Voice input is not available. Allow the microphone for Food Scanner and try again.')));
      }
      return;
    }
    setState(() => _listening = true);
    var done = false;
    await _speech.listen(
      onResult: (r) {
        final words = r.recognizedWords;
        widget.controller.value = TextEditingValue(
          text: words,
          selection: TextSelection.collapsed(offset: words.length),
        );
        widget.onChanged?.call(words);
        if (r.finalResult && !done) {
          done = true;
          _finish();
          widget.onDone?.call(words);
        }
      },
      listenFor: const Duration(seconds: 20),
      pauseFor: const Duration(seconds: 3),
      listenOptions: SpeechListenOptions(partialResults: true, cancelOnError: true),
    );
    // Turn the button off when the phone stops listening (silence, error...).
    _watch?.cancel();
    var ticks = 0;
    _watch = Timer.periodic(const Duration(milliseconds: 500), (t) {
      ticks++;
      if (ticks > 2 && !_speech.isListening) _finish();
    });
  }

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: _listening ? 'Stop listening' : 'Speak',
      onPressed: _toggle,
      icon: Icon(_listening ? Icons.mic_rounded : Icons.mic_none_rounded,
          color: _listening ? Colors.red : null),
    );
  }
}
