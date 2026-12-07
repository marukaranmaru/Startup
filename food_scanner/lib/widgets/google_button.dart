import 'package:flutter/material.dart';

import '../services/app_state.dart';

/// "Continue with Google": opens Google sign-in in the browser; the app reopens
/// and signs in when Google sends the user back (see AppState.signInWithGoogle).
class GoogleSignInButton extends StatefulWidget {
  const GoogleSignInButton({super.key});

  @override
  State<GoogleSignInButton> createState() => _GoogleSignInButtonState();
}

class _GoogleSignInButtonState extends State<GoogleSignInButton> {
  bool _busy = false;

  Future<void> _go() async {
    setState(() => _busy = true);
    final err = await AppState.I.signInWithGoogle();
    if (!mounted) return;
    setState(() => _busy = false);
    if (err != null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err)));
    }
  }

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size.fromHeight(54),
          backgroundColor: Colors.white,
          foregroundColor: Colors.black87,
        ),
        onPressed: _busy ? null : _go,
        icon: _busy
            ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
            : const Text('G',
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: Color(0xFF4285F4))),
        label: const Text('Continue with Google', style: TextStyle(fontSize: 16)),
      );
}
