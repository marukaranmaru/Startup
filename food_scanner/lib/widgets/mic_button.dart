import 'package:flutter/material.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// A mic button for a text box: tap it and speak, and the words are typed into
/// [controller]. Tap again to stop. Uses the phone's own speech recognition.
///
/// Listens to the recogniser's status and errors (registered once, in
/// [SpeechToText.initialize]) so the button turns off when the phone stops
/// listening, and a short message says why nothing was typed (nothing heard,
/// no internet, mic not allowed, no speech recognition app...).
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
  static bool _ready = false;

  /// The button that is listening right now; status and errors go to it
  /// (the callbacks can only be set once, at initialize).
  static _MicButtonState? _active;

  bool _listening = false;
  bool _heard = false;

  @override
  void dispose() {
    if (_active == this) {
      _active = null;
      if (_listening) _speech.cancel();
    }
    super.dispose();
  }

  static void _onStatus(String status) {
    // 'listening', then 'notListening' and 'done' when the phone stops.
    if (status == SpeechToText.doneStatus || status == SpeechToText.notListeningStatus) {
      _active?._finish();
    }
  }

  static void _onError(SpeechRecognitionError e) {
    final s = _active;
    if (s == null) return;
    s._finish();
    final msg = switch (e.errorMsg) {
      'error_no_match' || 'error_speech_timeout' =>
        s._heard ? null : "Didn't catch that. Tap the mic and speak again.",
      'error_network' || 'error_network_timeout' || 'error_server' || 'error_server_disconnected' =>
        'Voice input needs an internet connection. Check it and try again.',
      'error_insufficient_permissions' => 'Allow the microphone for Food Scanner in the phone settings.',
      'error_busy' || 'error_recognizer_busy' => 'The microphone is busy. Wait a second and try again.',
      'error_language_not_supported' || 'error_language_unavailable' =>
        "Your phone's speech recognition doesn't support this language yet.",
      _ => 'Voice input stopped (${e.errorMsg}). Try again.',
    };
    if (msg != null) s._say(msg);
  }

  void _say(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  void _finish() {
    if (_active == this) _active = null;
    if (mounted && _listening) setState(() => _listening = false);
  }

  Future<void> _toggle() async {
    if (_listening) {
      await _speech.stop();
      _finish();
      return;
    }
    if (!_ready) {
      try {
        _ready = await _speech.initialize(onStatus: _onStatus, onError: _onError);
      } catch (_) {
        _ready = false;
      }
    }
    if (!_ready) {
      _say(await _speech.hasPermission
          ? 'Voice input needs a speech recognition app. Install or turn on the Google app, then try again.'
          : 'Voice input is not available. Allow the microphone for Food Scanner and try again.');
      return;
    }
    // Another mic button still listening: stop it first.
    if (_active != null && _active != this) {
      await _speech.cancel();
      _active?._finish();
    }
    _active = this;
    _heard = false;
    setState(() => _listening = true);
    try {
      final locale = await _speech.systemLocale();
      await _speech.listen(
        onResult: (r) {
          if (_active != this) return;
          final words = r.recognizedWords;
          if (words.isEmpty) return;
          _heard = true;
          widget.controller.value = TextEditingValue(
            text: words,
            selection: TextSelection.collapsed(offset: words.length),
          );
          widget.onChanged?.call(words);
          if (r.finalResult) {
            _finish();
            widget.onDone?.call(words);
          }
        },
        listenOptions: SpeechListenOptions(
          localeId: locale?.localeId,
          listenFor: const Duration(seconds: 30),
          pauseFor: const Duration(seconds: 4),
          partialResults: true,
          cancelOnError: true,
          listenMode: ListenMode.search,
        ),
      );
    } catch (e) {
      _finish();
      _say('Voice input could not start. Try again.');
    }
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
