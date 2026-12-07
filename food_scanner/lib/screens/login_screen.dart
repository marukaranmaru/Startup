import 'package:flutter/material.dart';

import '../services/app_state.dart';
import '../widgets/google_button.dart';
import 'home_screen.dart';

class LoginScreen extends StatefulWidget {
  final bool startInSignUp;
  const LoginScreen({super.key, this.startInSignUp = false});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  late bool _signUp = widget.startInSignUp;
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _busy = false;
  bool _hide = true;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    final s = AppState.I;
    final err = _signUp
        ? await s.signUp(_name.text.trim(), _email.text.trim(), _password.text)
        : await s.signIn(_email.text.trim(), _password.text);
    if (!mounted) return;
    setState(() => _busy = false);
    if (err == 'CHECK_EMAIL') {
      await showDialog<void>(
        context: context,
        builder: (c) => AlertDialog(
          title: const Text('Check your email'),
          content: Text('We sent a confirmation link to ${_email.text.trim()}. '
              'Open it, then come back and sign in.'),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text('OK'))],
        ),
      );
      setState(() => _signUp = false);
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
              Text(_signUp ? 'Create your account' : 'Welcome back',
                  style: t.headlineSmall!.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 8),
              Text(
                _signUp
                    ? 'Save your scans and diet preferences across devices.'
                    : 'Sign in to see your saved scans.',
                style: t.bodyLarge!.copyWith(color: Colors.black54),
              ),
              const SizedBox(height: 28),
              if (_signUp) ...[
                TextFormField(
                  controller: _name,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(labelText: 'Name', prefixIcon: Icon(Icons.person_outline)),
                  validator: (v) => (v == null || v.trim().isEmpty) ? 'Enter your name' : null,
                ),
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
