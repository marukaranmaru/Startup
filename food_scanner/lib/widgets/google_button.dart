import 'package:flutter/material.dart';

import '../services/app_state.dart';

/// "Sign in with Google" (with a "New here?" line under it, since the same
/// button also creates the account for first-time users): opens Google sign-in in the browser; the app reopens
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
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          OutlinedButton.icon(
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
            label: const Text('Sign in with Google', style: TextStyle(fontSize: 16)),
          ),
          const SizedBox(height: 6),
          Text(
            'New here? Your account will be created automatically.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 12.5, color: Theme.of(context).colorScheme.onSurfaceVariant),
          ),
        ],
      );
}
