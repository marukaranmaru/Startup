import 'package:flutter/material.dart';

import '../config.dart';
import '../services/app_state.dart';
import '../services/demo_data.dart';
import 'admin_screen.dart';
import 'foods_screen.dart';
import 'filters_screen.dart';
import 'history_screen.dart';
import 'label_camera_screen.dart';
import 'profile_screen.dart';
import 'result_screen.dart';
import 'scanner_screen.dart';
import 'welcome_screen.dart';
import 'complete_profile_screen.dart';
import '../services/shared_lists.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _code = TextEditingController();
  bool _askedProfile = false;

  @override
  void initState() {
    super.initState();
    AppState.I.addListener(_checkProfile);
    WidgetsBinding.instance.addPostFrameCallback((_) => _checkProfile());
  }

  /// Ask once for a name if the account has none (phone is optional).
  void _checkProfile() {
    if (_askedProfile || !mounted || !AppState.I.needsProfile) return;
    _askedProfile = true;
    Navigator.of(context).push(MaterialPageRoute(
        fullscreenDialog: true, builder: (_) => const CompleteProfileScreen()));
  }

  @override
  void dispose() {
    AppState.I.removeListener(_checkProfile);
    _code.dispose();
    super.dispose();
  }

  void _open(String code) {
    final c = code.trim();
    if (c.isEmpty) return;
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => ResultScreen(barcode: c)));
  }

  Future<void> _scan() async {
    final code = await Navigator.of(context)
        .push<String>(MaterialPageRoute(builder: (_) => const ScannerScreen()));
    if (code == null || !mounted) return;
    if (code.toUpperCase().startsWith(SharedLists.qrPrefix)) {
      final c = SharedLists.codeFrom(code);
      if (c != null) await importSharedList(context, c);
      return;
    }
    if (code == ScannerScreen.usePhotos) {
      // Give the barcode scanner a moment to let go of the camera.
      await Future.delayed(const Duration(milliseconds: 350));
      if (mounted) _openPhotos();
    } else {
      _open(code);
    }
  }

  Future<void> _typeBarcode() async {
    _code.clear();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Type a barcode'),
        content: TextField(
          controller: _code,
          autofocus: true,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(hintText: 'e.g. 0123456789012'),
          onSubmitted: (v) => Navigator.pop(ctx, v),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, _code.text), child: const Text('Look up')),
        ],
      ),
    );
    if (code != null && mounted) _open(code);
  }

  /// No barcode: opens the camera straight away (ingredients, then nutrition facts).
  void _openPhotos() => openLabelScan(context);

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final green = Theme.of(context).colorScheme.primary;
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        final s = AppState.I;
        final first = s.fullName.trim().split(' ').first;
        return Scaffold(
          appBar: AppBar(
            title: Text(AppConfig.appName, style: const TextStyle(fontWeight: FontWeight.w800)),
            actions: [
              if (s.isAdmin)
                IconButton(
                  tooltip: 'Admin',
                  icon: const Icon(Icons.admin_panel_settings_outlined),
                  onPressed: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => const AdminScreen())),
                ),
              IconButton(
                tooltip: 'Food Explorer',
                icon: const Icon(Icons.format_list_bulleted_rounded),
                onPressed: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const FoodsScreen())),
              ),
              IconButton(
                tooltip: 'History',
                icon: const Icon(Icons.history_rounded),
                onPressed: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const HistoryScreen())),
              ),
              IconButton(
                tooltip: s.signedIn ? 'Profile' : 'Sign in',
                icon: Icon(s.signedIn ? Icons.account_circle_outlined : Icons.login_rounded),
                onPressed: () {
                  if (s.signedIn) {
                    Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => const ProfileScreen()));
                  } else {
                    Navigator.of(context).pushAndRemoveUntil(
                        MaterialPageRoute(builder: (_) => const WelcomeScreen()), (_) => false);
                  }
                },
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 150), // room for the two floating buttons
            children: [
              Text(s.signedIn ? 'Hi ${first.isEmpty ? 'there' : first} 👋' : 'Hi there 👋',
                  style: t.headlineSmall!.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text('What are you eating today?', style: t.bodyLarge!.copyWith(color: Colors.black54)),
              const SizedBox(height: 20),
              // Big scan card
              Material(
                color: green,
                borderRadius: BorderRadius.circular(24),
                child: InkWell(
                  borderRadius: BorderRadius.circular(24),
                  onTap: _scan,
                  child: Padding(
                    padding: const EdgeInsets.all(22),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Scan a product',
                              style: t.titleLarge!.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
                          const SizedBox(height: 6),
                          Text('Point your camera at the barcode',
                              style: t.bodyMedium!.copyWith(color: Colors.white.withValues(alpha: 0.85))),
                        ]),
                      ),
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.18),
                          borderRadius: BorderRadius.circular(18),
                        ),
                        child: const Icon(Icons.qr_code_scanner_rounded, color: Colors.white, size: 36),
                      ),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 10),
              // Second way in, for packages without a barcode.
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: _openPhotos,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: green.withValues(alpha: 0.45), width: 1.5),
                    ),
                    child: Row(children: [
                      Container(
                        width: 44,
                        height: 44,
                        decoration: BoxDecoration(
                          color: green.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(Icons.photo_camera_outlined, color: green, size: 26),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('No barcode?',
                              style: t.titleMedium!.copyWith(fontWeight: FontWeight.w800)),
                          const SizedBox(height: 2),
                          Text('Take a photo of the ingredients',
                              style: t.bodyMedium!.copyWith(color: Colors.black54)),
                        ]),
                      ),
                      Icon(Icons.chevron_right_rounded, color: green),
                    ]),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // The app's main feature: the user's own ingredient rules.
              Material(
                color: const Color(0xFFFFF4E0),
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => const FiltersScreen())),
                  child: Container(
                    padding: const EdgeInsets.all(18),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: const Color(0xFFF29A2E), width: 1.5),
                    ),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: const Color(0xFFF29A2E).withValues(alpha: 0.18),
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: const Icon(Icons.rule_rounded, color: Color(0xFFB7791F), size: 28),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Text('My Ingredient Rules',
                              style: t.titleLarge!.copyWith(fontWeight: FontWeight.w800)),
                        ),
                        const Icon(Icons.chevron_right_rounded, color: Color(0xFFB7791F)),
                      ]),
                      const SizedBox(height: 8),
                      Text('Choose the ingredients you avoid, and we\'ll flag them on every scan.',
                          style: t.bodyMedium!.copyWith(color: Colors.black87)),
                      const SizedBox(height: 10),
                      Wrap(spacing: 6, runSpacing: 6, children: [
                        for (final f in s.filters.take(6))
                          Chip(
                            label: Text(f.name),
                            visualDensity: VisualDensity.compact,
                            backgroundColor: Colors.white,
                            side: BorderSide(color: Color(f.color), width: 1.2),
                          ),
                        if (s.filters.length > 6)
                          Chip(
                            label: Text('+${s.filters.length - 6} more'),
                            visualDensity: VisualDensity.compact,
                            backgroundColor: Colors.white,
                          ),
                      ]),
                    ]),
                  ),
                ),
              ),
              if (s.guest) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF6E5),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(children: [
                    const Icon(Icons.info_outline_rounded, color: Color(0xFFB7791F)),
                    const SizedBox(width: 10),
                    const Expanded(
                        child: Text('You\'re in guest mode. Scans are saved on this phone. Create an account to keep them on any device.')),
                    TextButton(
                      onPressed: () => Navigator.of(context).pushAndRemoveUntil(
                          MaterialPageRoute(builder: (_) => const WelcomeScreen()), (_) => false),
                      child: const Text('Sign up'),
                    ),
                  ]),
                ),
              ],
              const SizedBox(height: 16),
              Material(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                child: ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  leading: const Icon(Icons.format_list_bulleted_rounded, color: Color(0xFF1E9E4A)),
                  title: const Text('Food Explorer', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text('Browse every scanned food with its score and category'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => const FoodsScreen())),
                ),
              ),
              const SizedBox(height: 26),
              Row(children: [
                Text('Recent scans', style: t.titleMedium!.copyWith(fontWeight: FontWeight.w800)),
                const Spacer(),
                if (s.history.isNotEmpty)
                  TextButton(
                    onPressed: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => const HistoryScreen())),
                    child: const Text('See all'),
                  ),
              ]),
              const SizedBox(height: 4),
              if (s.history.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Column(children: [
                    Icon(Icons.inventory_2_outlined, size: 48, color: Colors.black26),
                    const SizedBox(height: 8),
                    Text('No scans yet', style: t.bodyLarge!.copyWith(color: Colors.black45)),
                  ]),
                )
              else
                for (final h in s.history.take(4)) HistoryTile(entry: h),
              // Typing a barcode is rare, so it's a small link at the bottom.
              const SizedBox(height: 8),
              Center(
                child: TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: Colors.black54),
                  onPressed: _typeBarcode,
                  icon: const Icon(Icons.keyboard_outlined, size: 18),
                  label: const Text('Type a barcode number instead'),
                ),
              ),
              if (AppConfig.demo)
                Wrap(spacing: 6, children: [
                  for (final c in DemoData.codes)
                    ActionChip(label: Text(DemoData.product(c)!.name), onPressed: () => _open(c)),
                ]),
            ],
          ),
          // Two floating buttons that stay on screen while scrolling:
          // No barcode just above Scan, same size and style.
          floatingActionButton: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FloatingActionButton.extended(
                heroTag: 'noBarcode',
                onPressed: _openPhotos,
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('No barcode'),
              ),
              const SizedBox(height: 12),
              FloatingActionButton.extended(
                heroTag: 'scan',
                onPressed: _scan,
                icon: const Icon(Icons.qr_code_scanner_rounded),
                label: const Text('Scan'),
              ),
            ],
          ),
        );
      },
    );
  }
}
