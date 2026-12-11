import 'package:flutter/material.dart';

import '../services/app_state.dart';
import '../widgets/google_button.dart';
import 'complete_profile_screen.dart';
import 'home_screen.dart';
import '../theme.dart';

class LoginScreen extends StatefulWidget {
  final bool startInSignUp;
  const LoginScreen({super.key, this.startInSignUp = false});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late bool _signUp = widget.startInSignUp;
  final _form = GlobalKey<FormState>();
  final _first = TextEditingController();
  final _last = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _hide = true;
  String? _error;
  /// Sign-in failed because the email isn't confirmed: offer to resend the link.
  bool _needsConfirm = false;

  /// Resend confirmation / Forgot password: needs the email typed above.
  Future<void> _emailAction(Future<String?> Function(String) send, String sent) async {
    final mail = _email.text.trim();
    if (!mail.contains('@') || !mail.contains('.')) {
      setState(() => _error = 'Type your email above first.');
      return;
    }
    setState(() => _busy = true);
    final err = await send(mail);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _error = err;
    });
    if (err == null) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$sent $mail.')));
    }
  }

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    _phone.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
      _needsConfirm = false;
    });
    final s = AppState.I;
    final err = _signUp
        ? await s.signUp(_first.text.trim(), _last.text.trim(), _email.text.trim(), _phone.text.trim(), _password.text)
        : await s.signIn(_email.text.trim(), _password.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (err == 'CHECK_EMAIL') {
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Check Your Email'),
          content: Text('We sent a confirmation link to ${_email.text.trim()}. '
              'Open it, then come back and sign in.'),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
        ),
      );
      setState(() => _signUp = false);
      return;
    }
    if (err == 'EMAIL_TAKEN') {
      setState(() {
        _signUp = false;
        _error = 'There is already an account with ${_email.text.trim()}. Sign in instead '
            '(or use Continue with Google if you made it with Google). Forgot the password? '
            'Tap Forgot password? below.';
      });
      return;
    }
    if (err == 'EMAIL_NOT_CONFIRMED') {
      setState(() => _error = 'This email isn\'t confirmed yet. Open the link we emailed you, '
          'then sign in. No email? Tap Send the link again below.');
      _needsConfirm = true;
      return;
    }
    if (err != null) {
      setState(() => _error = err);
      return;
    }
    Navigator.of(context)
        .pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const HomeScreen()), (_) => false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(),
      body: SafeArea(
        child: Form(
          key: _form,
          child: ListView(
            padding: const EdgeInsets.fromLTRB(24, 8, 24, 24),
            children: [
              Text(_signUp ? 'Create Your Account' : 'Welcome Back',
                  style: t.headlineSmall!.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(
                _signUp
                    ? 'Save your scans and diet preferences across devices.'
                    : 'Sign in to see your saved scans.',
                style: t.bodyLarge!.copyWith(color: context.muted),
              ),
              const SizedBox(height: 28),
              if (_signUp) ...[
                ContactFields(first: _first, last: _last, phone: _phone),
                const SizedBox(height: 14),
              ],
              TextFormField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(labelText: 'Email', prefixIcon: Icon(Icons.mail_outline)),
                validator: (v) =>
                    (v == null || !v.contains('@') || !v.contains('.')) ? 'Enter a valid email' : null,
              ),
              const SizedBox(height: 14),
              TextFormField(
                controller: _password,
                obscureText: _hide,
                autofillHints: const [AutofillHints.password],
                decoration: InputDecoration(
                  labelText: 'Password',
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    icon: Icon(_hide ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    onPressed: () => setState(() => _hide = !_hide),
                  ),
                ),
                validator: (v) => (v == null || v.length < 6) ? 'At least 6 characters' : null,
                onFieldSubmitted: (_) => _submit(),
              ),
              if (_error != null) ...[
                const SizedBox(height: 14),
                Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
              if (!_signUp)
                Wrap(alignment: WrapAlignment.end, children: [
                  if (_needsConfirm)
                    TextButton(
                      onPressed: _busy
                          ? null
                          : () => _emailAction(AppState.I.resendConfirmation, 'Confirmation link sent to'),
                      child: const Text('Send the link again'),
                    ),
                  TextButton(
                    onPressed: _busy
                        ? null
                        : () => _emailAction(AppState.I.sendPasswordReset, 'Password reset link sent to'),
                    child: const Text('Forgot password?'),
                  ),
                ]),
              const SizedBox(height: 24),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                onPressed: _busy ? null : _submit,
                child: _busy
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                    : Text(_signUp ? 'Create account' : 'Sign in', style: const TextStyle(fontSize: 16)),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: () => setState(() {
                  _signUp = !_signUp;
                  _error = null;
                }),
                child: Text(_signUp ? 'Already have an account? Sign in' : 'New here? Create an account'),
              ),
              const SizedBox(height: 8),
              Row(children: [
                const Expanded(child: Divider()),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text('or', style: t.bodySmall),
                ),
                const Expanded(child: Divider()),
              ]),
              const SizedBox(height: 8),
              const GoogleSignInButton(),
              const SizedBox(height: 4),
              TextButton.icon(
                icon: const Icon(Icons.person_off_outlined),
                onPressed: () {
                  AppState.I.continueAsGuest();
                  Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const HomeScreen()), (_) => false);
                },
                label: const Text('Continue as guest (scans stay on this phone)'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Forgot password, step 2 (the emailed link reopened the app): type the new password.
Future<void> showNewPasswordDialog(BuildContext context) async {
  final pass = TextEditingController();
  String? error;
  var busy = false;
  await showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, set) => AlertDialog(
        title: const Text('Set a New Password'),
        content: Column(mainAxisSize: MainAxisSize.min, children: [
          TextField(
            controller: pass,
            obscureText: true,
            autofocus: true,
            decoration: const InputDecoration(labelText: 'New password', helperText: 'At least 6 characters'),
          ),
          if (error != null) ...[
            const SizedBox(height: 8),
            Text(error!, style: TextStyle(color: Theme.of(ctx).colorScheme.error)),
          ],
        ]),
        actions: [
          TextButton(onPressed: busy ? null : () => Navigator.pop(ctx), child: const Text('Later')),
          FilledButton(
            onPressed: busy
                ? null
                : () async {
                    if (pass.text.length < 6) {
                      set(() => error = 'At least 6 characters');
                      return;
                    }
                    set(() => busy = true);
                    final err = await AppState.I.setPassword(pass.text);
                    if (!ctx.mounted) return;
                    if (err != null) {
                      set(() {
                        busy = false;
                        error = err;
                      });
                      return;
                    }
                    Navigator.pop(ctx);
                    ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                        content: Text('Password saved. Use it with your email next time you sign in.')));
                  },
            child: const Text('Save password'),
          ),
        ],
      ),
    ),
  );
  pass.dispose();
}
