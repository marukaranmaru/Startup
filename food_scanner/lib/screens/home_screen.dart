import 'package:flutter/material.dart';

import '../config.dart';
import '../services/app_state.dart';
import '../services/demo_data.dart';
import '../services/ocr.dart';
import 'admin_screen.dart';
import 'favorites_screen.dart';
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
import '../theme.dart';
import 'support_screen.dart';
import '../services/bug_report.dart';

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
    Navigator.of(context)
        .push(MaterialPageRoute(fullscreenDialog: true, builder: (_) => const CompleteProfileScreen()));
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

  /// Opens the camera screen (Barcode | Ingredient toggle at the bottom), in
  /// Ingredient mode for Home's Ingredient button.
  Future<void> _scan({bool ingredients = false}) async {
    final code = await Navigator.of(context)
        .push<String>(MaterialPageRoute(builder: (_) => ScannerScreen(startWithIngredients: ingredients)));
    if (code == null || !mounted) return;
    if (code.toUpperCase().startsWith(SharedLists.qrPrefix)) {
      final c = SharedLists.codeFrom(code);
      if (c != null) await importSharedList(context, c);
      return;
    }
    final photo = ScannerScreen.photoResult(code);
    final notFound = ScannerScreen.usePhotosBarcode(code);
    if (photo != null) {
      // Ingredients photo taken on the scanner: straight to Your Ingredients,
      // under the scanned barcode when it wasn't found.
      if (mounted) openLabelScan(context, barcode: photo.barcode, firstPhoto: photo.path);
    } else if (code == ScannerScreen.usePhotos || notFound != null) {
      // Give the barcode scanner a moment to let go of the camera.
      await Future.delayed(const Duration(milliseconds: 350));
      if (mounted) openLabelScan(context, barcode: notFound);
    } else {
      _open(code);
    }
  }

  Future<void> _typeBarcode() async {
    _code.clear();
    final code = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Type a Barcode'),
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

  /// Ingredient button: the camera screen in Ingredient mode (can switch to
  /// Barcode there). Where the photo can't be read on the phone (web demo), the
  /// Scan Ingredients flow opens as before.
  void _openPhotos() => Ocr.available ? _scan(ingredients: true) : openLabelScan(context);

  /// Menu > Sign Out: asks first, then signs out and goes back to the Welcome screen.
  Future<void> _confirmSignOut() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Sign out?'),
        content: const Text('Your lists and scan history stay saved in your account. '
            'Sign in again to get them back.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sign out')),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await AppState.I.signOut();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const WelcomeScreen()), (_) => false);
  }

  /// The left-side menu (opened with the ☰ button or a swipe from the left edge).
  Widget _menu(BuildContext context, AppState s) {
    final t = Theme.of(context).textTheme;
    void go(Widget page) {
      Navigator.of(context).pop(); // close the menu
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => page));
    }

    Widget item(IconData icon, String label, VoidCallback onTap) =>
        ListTile(leading: Icon(icon), title: Text(label), onTap: onTap);
    // Each word with a capital first letter, as typed otherwise ("karan maru" -> "Karan Maru").
    final name = s.fullName
        .trim()
        .split(RegExp(r'\s+'))
        .where((w) => w.isNotEmpty)
        .map((w) => w[0].toUpperCase() + w.substring(1))
        .join(' ');
    return Drawer(
      child: SafeArea(
        child: ListView(padding: EdgeInsets.zero, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(AppConfig.appName, style: t.titleLarge!.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              Text(s.signedIn ? (name.isEmpty ? (s.email ?? 'Signed in') : name) : 'Guest: scans stay on this phone',
                  style: t.bodyMedium!.copyWith(color: context.muted)),
            ]),
          ),
          const Divider(),
          if (s.signedIn)
            item(Icons.account_circle_outlined, 'Profile', () => go(const ProfileScreen()))
          else
            item(Icons.login_rounded, 'Sign In', () {
              Navigator.of(context).pop();
              Navigator.of(context)
                  .pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const WelcomeScreen()), (_) => false);
            }),
          item(Icons.tune_rounded, 'Manage Ingredient Rules', () => go(const FiltersScreen())),
          item(Icons.history_rounded, 'History', () => go(const HistoryScreen())),
          item(Icons.favorite_border_rounded, 'Favourites', () => go(const FavoritesScreen())),
          item(Icons.ramen_dining_outlined, 'Food Explorer', () => go(const FoodsScreen())),
          const Divider(),
          item(Icons.help_outline_rounded, 'Help & Support', () => go(const SupportScreen())),
          item(Icons.bug_report_outlined, 'Report a Bug', () {
            Navigator.of(context).pop();
            showReportBug(context, screen: 'Home menu');
          }),
          item(Icons.info_outline_rounded, 'About Us', () => go(const AboutScreen())),
          if (s.isAdmin) ...[
            const Divider(),
            item(Icons.admin_panel_settings_outlined, 'Admin', () => go(const AdminScreen())),
          ],
          if (s.signedIn) ...[
            const Divider(),
            item(Icons.logout_rounded, 'Sign Out', () {
              Navigator.of(context).pop(); // close the menu
              _confirmSignOut();
            }),
          ],
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        final s = AppState.I;
        final raw = s.fullName.trim().split(' ').first;
        // Greeting shows the first name with a capital first letter (e.g. "karan" -> "Karan").
        final first = raw.isEmpty ? raw : raw[0].toUpperCase() + raw.substring(1);
        return Scaffold(
          // Left-side menu (☰): profile, rules, support, about... keeps the top bar short.
          drawer: _menu(context, s),
          appBar: AppBar(
            // Brand wordmark on the header band: leaf badge, "Food" in white and
            // "Scanner" in light green, so the app name stands apart from page titles.
            titleSpacing: 0,
            title: const _Wordmark(),
            actions: [
              // Icon + small label, so it's clear what each one opens (Dec 2026: the
              // bare list and clock icons weren't clear).
              _TopAction(
                tooltip: 'Food Explorer',
                icon: Icons.ramen_dining_outlined,
                label: 'Explore',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FoodsScreen())),
              ),
              _TopAction(
                tooltip: 'Favourites',
                icon: Icons.favorite_border_rounded,
                label: 'Favourites',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FavoritesScreen())),
              ),
              _TopAction(
                tooltip: 'Scan History',
                icon: Icons.receipt_long_outlined,
                label: 'History',
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HistoryScreen())),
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
              Text('What are you eating today?', style: t.bodyLarge!.copyWith(color: context.muted)),
              const SizedBox(height: 20),
              // Big scan card, built like the My Ingredient Rules card below (same corners,
              // padding, 50 px icon tile on the left, title, pills, round chevron) on the
              // brand gradient: white icon tile, two pills for the two ways to scan.
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: brandGradient,
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [
                    BoxShadow(color: brandGreen.withValues(alpha: 0.30), blurRadius: 16, offset: const Offset(0, 6)),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: _scan,
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Container(
                            width: 50,
                            height: 50,
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15)),
                            child: const Icon(Icons.qr_code_scanner_rounded, color: brandDeep, size: 28),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            // Opens the camera in Barcode mode; swipe or tap Ingredient there.
                            child: Text('Scan Barcode or Ingredients',
                                style: t.titleLarge!
                                    .copyWith(color: Colors.white, fontWeight: FontWeight.w800, height: 1.15)),
                          ),
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.chevron_right_rounded, color: Colors.white),
                          ),
                        ]),
                        const SizedBox(height: 14),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          for (final (icon, label) in const [
                            (Icons.qr_code_rounded, 'Barcode'),
                            (Icons.document_scanner_outlined, 'Ingredients photo'),
                          ])
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.16),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Icon(icon, size: 15, color: Colors.white),
                                const SizedBox(width: 6),
                                Text(label,
                                    style: const TextStyle(
                                        fontSize: 13, fontWeight: FontWeight.w600, color: Colors.white)),
                              ]),
                            ),
                        ]),
                      ]),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              // The app's main feature: the user's own ingredient rules.
              // White card with a hairline border and soft shadow, an orange (brand accent)
              // icon tile, and the lists as colour-dot pills. Same build as the scan card.
              Container(
                decoration: BoxDecoration(
                  color: context.card,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: context.line),
                  boxShadow: [
                    BoxShadow(color: Colors.black.withValues(alpha: 0.06), blurRadius: 16, offset: const Offset(0, 6)),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(20),
                    onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FiltersScreen())),
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(children: [
                          Container(
                            width: 50,
                            height: 50,
                            decoration: BoxDecoration(
                              gradient: const LinearGradient(
                                colors: [Color(0xFFF59E0B), Color(0xFFF97316)],
                                begin: Alignment.topLeft,
                                end: Alignment.bottomRight,
                              ),
                              borderRadius: BorderRadius.circular(15),
                            ),
                            child: const Icon(Icons.checklist_rounded, color: Colors.white, size: 28),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text('My Ingredient Rules',
                                  style: t.titleLarge!.copyWith(fontWeight: FontWeight.w800, height: 1.15)),
                              const SizedBox(height: 2),
                              Text(
                                  '${s.filters.length} list${s.filters.length == 1 ? '' : 's'}'
                                  ' · ${s.filters.where((f) => f.alerts).length} with alerts',
                                  style: TextStyle(color: context.faint, fontSize: 13, fontWeight: FontWeight.w600)),
                            ]),
                          ),
                          Container(
                            width: 34,
                            height: 34,
                            decoration: BoxDecoration(
                              color: brandAccent.withValues(alpha: 0.14),
                              shape: BoxShape.circle,
                            ),
                            child: Icon(Icons.chevron_right_rounded, color: context.amberText),
                          ),
                        ]),
                        const SizedBox(height: 12),
                        Text('Choose the ingredients you avoid, and we\'ll flag them on every scan.',
                            style: t.bodyMedium!.copyWith(color: context.muted, height: 1.35)),
                        const SizedBox(height: 12),
                        Wrap(spacing: 8, runSpacing: 8, children: [
                          for (final f in s.filters.take(6))
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                              decoration: BoxDecoration(
                                color: Color(f.color).withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Row(mainAxisSize: MainAxisSize.min, children: [
                                Container(
                                    width: 8,
                                    height: 8,
                                    decoration: BoxDecoration(color: Color(f.color), shape: BoxShape.circle)),
                                const SizedBox(width: 6),
                                Text(f.name,
                                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.strong)),
                              ]),
                            ),
                          if (s.filters.length > 6)
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
                              decoration: BoxDecoration(
                                color: context.faintest.withValues(alpha: 0.15),
                                borderRadius: BorderRadius.circular(20),
                              ),
                              child: Text('+${s.filters.length - 6} more',
                                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: context.muted)),
                            ),
                        ]),
                      ]),
                    ),
                  ),
                ),
              ),
              if (s.guest) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: context.orangeTintSoft,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(children: [
                    Icon(Icons.info_outline_rounded, color: context.amberText),
                    const SizedBox(width: 10),
                    const Expanded(
                        child: Text(
                            'You\'re in guest mode. Scans are saved on this phone. Create an account to keep them on any device.')),
                    TextButton(
                      onPressed: () => Navigator.of(context)
                          .pushAndRemoveUntil(MaterialPageRoute(builder: (_) => const WelcomeScreen()), (_) => false),
                      child: const Text('Sign up'),
                    ),
                  ]),
                ),
              ],
              const SizedBox(height: 16),
              Material(
                color: context.card,
                borderRadius: BorderRadius.circular(16),
                child: ListTile(
                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                  leading: const Icon(Icons.ramen_dining_outlined, color: Color(0xFF1E9E4A)),
                  title: const Text('Food Explorer', style: TextStyle(fontWeight: FontWeight.w700)),
                  subtitle: const Text('Browse every scanned food with its score and category'),
                  trailing: const Icon(Icons.chevron_right_rounded),
                  onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FoodsScreen())),
                ),
              ),
              const SizedBox(height: 26),
              Row(children: [
                Text('Recent Scans', style: t.titleMedium!.copyWith(fontWeight: FontWeight.w800)),
                const Spacer(),
                if (s.history.isNotEmpty)
                  TextButton(
                    onPressed: () =>
                        Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HistoryScreen())),
                    child: const Text('See all'),
                  ),
              ]),
              const SizedBox(height: 4),
              if (s.history.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 28),
                  child: Column(children: [
                    Icon(Icons.inventory_2_outlined, size: 48, color: context.faintest),
                    const SizedBox(height: 8),
                    Text('No scans yet', style: t.bodyLarge!.copyWith(color: context.faint)),
                  ]),
                )
              else
                for (final h in s.history.take(4)) HistoryTile(entry: h),
              // Typing a barcode is rare, so it's a small link at the bottom.
              const SizedBox(height: 8),
              Center(
                child: TextButton.icon(
                  style: TextButton.styleFrom(foregroundColor: context.muted),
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
          // Ingredient (the no-barcode photo flow) just above Scan; both compact and right-aligned.
          floatingActionButton: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              FloatingActionButton.extended(
                heroTag: 'noBarcode',
                onPressed: _openPhotos,
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Ingredient'),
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

/// A top-bar button with a small label under its icon (Home: Explore, History).
class _TopAction extends StatelessWidget {
  final String tooltip;
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _TopAction({required this.tooltip, required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) => Tooltip(
        message: tooltip,
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(icon, size: 24),
              const SizedBox(height: 1),
              Text(label, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );
}

/// "Food Scanner" wordmark for Home's header: a small leaf badge, "Food" in white
/// and "Scanner" in light green.
class _Wordmark extends StatelessWidget {
  const _Wordmark();

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(color: brandGreen, borderRadius: BorderRadius.circular(9)),
          child: const Icon(Icons.eco_rounded, color: Colors.white, size: 19),
        ),
        const SizedBox(width: 8),
        const Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: 'Food ', style: TextStyle(color: Colors.white)),
                  TextSpan(text: 'Scanner', style: TextStyle(color: Color(0xFF7CD99B))),
                ]),
                style: TextStyle(fontSize: 20, fontWeight: FontWeight.w800, letterSpacing: 0.1)),
          ),
        ),
      ]);
}
