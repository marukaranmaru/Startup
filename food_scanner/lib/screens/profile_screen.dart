import 'package:flutter/material.dart';

import '../models/product.dart';
import '../services/app_state.dart';
import 'complete_profile_screen.dart';
import 'filters_screen.dart';
import '../theme.dart';
import 'welcome_screen.dart';
import 'support_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  final _form = GlobalKey<FormState>();
  late final _first = TextEditingController(text: AppState.I.firstName);
  late final _last = TextEditingController(text: AppState.I.lastName);
  late final _phone = TextEditingController(text: AppState.I.phone);
  late Set<String> _prefs = {...AppState.I.prefs};
  bool _saving = false;

  @override
  void dispose() {
    _first.dispose();
    _last.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final s = AppState.I;
    if (s.signedIn && !_form.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      if (s.signedIn) await s.saveContact(_first.text, _last.text, _phone.text);
      await s.saveProfile(s.signedIn ? s.fullName : '', _prefs);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Profile saved')));
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not save: $e')));
      }
    }
    if (mounted) setState(() => _saving = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = AppState.I;
    final t = Theme.of(context).textTheme;
    final initial = (s.fullName.isNotEmpty ? s.fullName : (s.email ?? '?')).substring(0, 1).toUpperCase();
    return Scaffold(
      appBar: AppBar(title: const Text('Profile')),
      body: Form(
        key: _form,
        child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          Row(children: [
            CircleAvatar(
              radius: 32,
              backgroundColor: Theme.of(context).colorScheme.primary,
              child: Text(initial, style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w700)),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(s.fullName.isEmpty ? 'Your Profile' : s.fullName,
                    style: t.titleLarge!.copyWith(fontWeight: FontWeight.w800)),
                Text(s.email ?? '', style: t.bodyMedium!.copyWith(color: context.muted)),
                Text('${s.history.length} scans saved', style: t.bodySmall),
              ]),
            ),
          ]),
          const SizedBox(height: 24),
          if (s.signedIn) ContactFields(first: _first, last: _last, phone: _phone),
          const SizedBox(height: 24),
          Text('Diet & allergies', style: t.titleMedium!.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('We\'ll warn you when a scanned product doesn\'t match.',
              style: t.bodyMedium!.copyWith(color: context.muted)),
          const SizedBox(height: 12),
          Wrap(spacing: 8, runSpacing: 8, children: [
            for (final e in DietPrefs.options.entries)
              FilterChip(
                label: Text(e.value),
                selected: _prefs.contains(e.key),
                onSelected: (on) => setState(() {
                  _prefs = {..._prefs};
                  on ? _prefs.add(e.key) : _prefs.remove(e.key);
                }),
              ),
          ]),
          const SizedBox(height: 20),
          Material(
            color: context.card,
            borderRadius: BorderRadius.circular(16),
            child: ListTile(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              leading: const Icon(Icons.tune_rounded),
              title: const Text('My Ingredient Rules', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('Ingredient lists and your additive concern levels'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const FiltersScreen())),
            ),
          ),
          const SizedBox(height: 24),
          Text('Appearance', style: t.titleMedium!.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          Text('Dark mode is easier on the eyes at night. Applies right away.',
              style: t.bodyMedium!.copyWith(color: context.muted)),
          const SizedBox(height: 12),
          ListenableBuilder(
            listenable: AppState.I,
            builder: (context, _) => SegmentedButton<ThemeMode>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: ThemeMode.light, icon: Icon(Icons.light_mode_outlined), label: Text('Light')),
                ButtonSegment(value: ThemeMode.dark, icon: Icon(Icons.dark_mode_outlined), label: Text('Dark')),
                ButtonSegment(
                    value: ThemeMode.system, icon: Icon(Icons.brightness_auto_outlined), label: Text('Phone')),
              ],
              selected: {AppState.I.themeMode},
              onSelectionChanged: (sel) => AppState.I.setThemeMode(sel.first),
            ),
          ),
          const SizedBox(height: 20),
          Material(
            color: context.card,
            borderRadius: BorderRadius.circular(16),
            child: ListTile(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              leading: const Icon(Icons.help_outline_rounded),
              title: const Text('Help & Support', style: TextStyle(fontWeight: FontWeight.w700)),
              subtitle: const Text('Submit a query, report a bug, about us'),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: () => Navigator.of(context)
                  .push(MaterialPageRoute(builder: (_) => const SupportScreen())),
            ),
          ),
          const SizedBox(height: 28),
          FilledButton(
            style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            onPressed: _saving ? null : _save,
            child: Text(_saving ? 'Saving…' : 'Save profile'),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(52)),
            icon: const Icon(Icons.logout_rounded),
            label: const Text('Sign out'),
            onPressed: () async {
              await AppState.I.signOut();
              if (!context.mounted) return;
              Navigator.of(context).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const WelcomeScreen()), (_) => false);
            },
          ),
        ],
        ),
      ),
    );
  }
}
