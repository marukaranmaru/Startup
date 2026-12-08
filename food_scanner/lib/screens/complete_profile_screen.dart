import 'package:flutter/material.dart';

import '../services/app_state.dart';
import 'welcome_screen.dart';
import '../theme.dart';

/// Phone numbers are optional. When given: 10 to 15 digits, with optional +,
/// spaces, dashes, dots or brackets.
String? validatePhone(String? v) {
  final s = (v ?? '').trim();
  if (s.isEmpty) return null;
  if (!RegExp(r'^\+?[0-9 ()\-.]+$').hasMatch(s)) return 'Use digits only (and + if needed)';
  final digits = s.replaceAll(RegExp(r'[^0-9]'), '').length;
  if (digits < 10 || digits > 15) return 'Enter a valid phone number';
  return null;
}

String? validateName(String? v, String what) =>
    (v == null || v.trim().isEmpty) ? 'Enter your $what' : null;

/// First name, last name and phone fields, used by sign-up, the profile page
/// and the "finish your profile" step.
class ContactFields extends StatelessWidget {
  final TextEditingController first, last, phone;
  const ContactFields({super.key, required this.first, required this.last, required this.phone});

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: TextFormField(
            controller: first,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.givenName],
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'First name', prefixIcon: Icon(Icons.person_outline)),
            validator: (v) => validateName(v, 'first name'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: TextFormField(
            controller: last,
            textCapitalization: TextCapitalization.words,
            autofillHints: const [AutofillHints.familyName],
            textInputAction: TextInputAction.next,
            decoration: const InputDecoration(labelText: 'Last name'),
            validator: (v) => validateName(v, 'last name'),
          ),
        ),
      ]),
      const SizedBox(height: 14),
      TextFormField(
        controller: phone,
        keyboardType: TextInputType.phone,
        autofillHints: const [AutofillHints.telephoneNumber],
        textInputAction: TextInputAction.next,
        decoration: const InputDecoration(
            labelText: 'Phone number (optional)', hintText: 'e.g. 908 555 0123', prefixIcon: Icon(Icons.phone_outlined)),
        validator: validatePhone,
      ),
    ]);
  }
}

/// "Finish your profile": shown once after a first Google sign-in (or for any
/// account with no phone number that hasn't seen it), with the name filled in
/// from Google and an optional phone number. "Skip for now" saves the names
/// only. If a name is missing it must be filled in (or the user signs out).
class CompleteProfileScreen extends StatefulWidget {
  const CompleteProfileScreen({super.key});

  @override
  State<CompleteProfileScreen> createState() => _CompleteProfileScreenState();
}

class _CompleteProfileScreenState extends State<CompleteProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final _first = TextEditingController(text: AppState.I.firstName);
  late final _last = TextEditingController(text: AppState.I.lastName);
  late final _phone = TextEditingController(text: AppState.I.phone);
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save({bool skip = false}) async {
    if (skip) _phone.clear();
    if (!_form.currentState!.validate()) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await AppState.I.saveContact(_first.text, _last.text, _phone.text);
      AppState.I.welcome(); // first time this account finished sign-up
      if (mounted) Navigator.of(context).pop();
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not save: $e');
    }
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return PopScope(
      canPop: false,
      child: Scaffold(
        appBar: AppBar(automaticallyImplyLeading: false),
        body: SafeArea(
          child: Form(
            key: _form,
            child: ListView(padding: const EdgeInsets.fromLTRB(24, 8, 24, 24), children: [
              Text('Finish your profile', style: t.headlineSmall!.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              Text('Check your name and add a phone number if you like (optional).${AppState.I.email == null ? '' : ' Signed in as ${AppState.I.email}.'}',
                  style: t.bodyLarge!.copyWith(color: context.muted)),
              const SizedBox(height: 24),
              ContactFields(first: _first, last: _last, phone: _phone),
              if (_error != null) ...[
                const SizedBox(height: 14),
                Text(_error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
              ],
              const SizedBox(height: 24),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                onPressed: _busy ? null : _save,
                child: Text(_busy ? 'Saving…' : 'Continue', style: const TextStyle(fontSize: 16)),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
                onPressed: _busy ? null : () => _save(skip: true),
                child: const Text('Skip for now'),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () async {
                  await AppState.I.signOut();
                  if (!context.mounted) return;
                  Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const WelcomeScreen()), (_) => false);
                },
                child: const Text('Sign out'),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
