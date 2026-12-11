import 'dart:math' as math;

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
          // Rules, History, Favourites and Food Explorer are on Home itself (cards and top bar).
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
          // Menu (profile, help & support, report a bug, about, admin, sign out) slides
          // in from the right, opened by the avatar in the top bar (Dec 2026: was ☰ on the left).
          endDrawer: _menu(context, s),
          appBar: AppBar(
            // Only the Food Scanner wordmark on the left (no ☰), the user's avatar on
            // the right. Explore / Favourites / History moved to the bottom bar.
            toolbarHeight: 64,
            automaticallyImplyLeading: false,
            titleSpacing: 16,
            title: const _Wordmark(),
            actions: [
              Builder(
                builder: (context) => _MenuAvatar(
                  initial: s.signedIn && first.isNotEmpty ? first[0] : null,
                  onTap: () => Scaffold.of(context).openEndDrawer(),
                ),
              ),
              const SizedBox(width: 12),
            ],
          ),
          // Bottom bar: Explore, Favourites, History (each opens its page).
          bottomNavigationBar: _BottomBar(items: [
            (Icons.ramen_dining_outlined, 'Explore',
                () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FoodsScreen()))),
            (Icons.favorite_border_rounded, 'Favourites',
                () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FavoritesScreen()))),
            (Icons.receipt_long_outlined, 'History',
                () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const HistoryScreen()))),
          ]),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(20, 4, 20, 140), // room for the two floating buttons
            children: [
              // Greeting with a jolly avatar (Dec 2026): tap it for Profile.
              Row(children: [
                _JollyAvatar(
                  initial: s.signedIn && first.isNotEmpty ? first[0] : null,
                  onTap: s.signedIn
                      ? () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const ProfileScreen()))
                      : null,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Flexible(
                        child: Text(s.signedIn ? 'Hi ${first.isEmpty ? 'there' : first}' : 'Hi there',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.headlineSmall!.copyWith(fontWeight: FontWeight.w800)),
                      ),
                      const SizedBox(width: 6),
                      const _WavingHand(),
                    ]),
                    const SizedBox(height: 2),
                    Text('What are you eating today?', style: t.bodyLarge!.copyWith(color: context.muted)),
                  ]),
                ),
              ]),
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
              // The app's main feature: the user's own ingredient rules (Dec 2026 redesign).
              _RulesCard(
                onTap: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FiltersScreen())),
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
/// Round avatar in Home's top bar (the user's initial, or a person icon for guests)
/// that opens the menu.
class _MenuAvatar extends StatelessWidget {
  final String? initial;
  final VoidCallback onTap;
  const _MenuAvatar({this.initial, required this.onTap});

  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'Menu',
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onTap,
          child: Container(
            width: 40,
            height: 40,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                colors: [Color(0xFFFFD25A), brandAccent],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              border: Border.all(color: Colors.white.withValues(alpha: 0.85), width: 2),
            ),
            child: initial == null
                ? const Icon(Icons.person_rounded, color: Colors.white, size: 22)
                : Text(initial!.toUpperCase(),
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
          ),
        ),
      );
}

/// Home's bottom bar: equal-width buttons with an icon and a label.
class _BottomBar extends StatelessWidget {
  final List<(IconData, String, VoidCallback)> items;
  const _BottomBar({required this.items});

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Material(
      color: context.card,
      elevation: 8,
      shadowColor: Colors.black26,
      child: SafeArea(
        top: false,
        child: Container(
          height: 64,
          decoration: BoxDecoration(border: Border(top: BorderSide(color: context.line))),
          child: Row(children: [
            for (final (icon, label, onTap) in items)
              Expanded(
                child: InkWell(
                  onTap: onTap,
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(icon, color: primary, size: 25),
                    const SizedBox(height: 3),
                    Text(label, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: context.strong)),
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

/// "Food Scanner" wordmark for Home's header: a small leaf badge, "Food" in white
/// and "Scanner" in light green.
class _Wordmark extends StatelessWidget {
  const _Wordmark();

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(color: brandGreen, borderRadius: BorderRadius.circular(10)),
          child: const Icon(Icons.eco_rounded, color: Colors.white, size: 21),
        ),
        const SizedBox(width: 7),
        const Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: 'Food ', style: TextStyle(color: Colors.white)),
                  TextSpan(text: 'Scanner', style: TextStyle(color: Color(0xFF7CD99B))),
                ]),
                style: TextStyle(fontSize: 25, fontWeight: FontWeight.w900, letterSpacing: -0.4, height: 1.1)),
          ),
        ),
      ]);
}

/// Home's greeting avatar: a warm orange circle with the user's initial (a smiley
/// for guests) and a little fruit badge that changes every day, for a jolly feel.
class _JollyAvatar extends StatelessWidget {
  final String? initial;
  final VoidCallback? onTap;
  const _JollyAvatar({this.initial, this.onTap});

  static const _fruits = ['🥑', '🍎', '🥕', '🍓', '🥦', '🍌', '🍉', '🍇', '🍊', '🍒'];

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final day = now.difference(DateTime(now.year)).inDays;
    final fruit = _fruits[day % _fruits.length];
    final letter = initial?.toUpperCase();
    return GestureDetector(
      onTap: onTap,
      child: SizedBox(
        width: 62,
        height: 62,
        child: Stack(clipBehavior: Clip.none, children: [
          Container(
            width: 58,
            height: 58,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                colors: [Color(0xFFFFD25A), brandAccent],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              border: Border.all(color: context.card, width: 3),
              boxShadow: [BoxShadow(color: brandAccent.withValues(alpha: 0.35), blurRadius: 12, offset: const Offset(0, 4))],
            ),
            child: letter == null
                ? const Text('😊', style: TextStyle(fontSize: 28))
                : Text(letter,
                    style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w900)),
          ),
          Positioned(
            right: -2,
            bottom: -2,
            child: Container(
              width: 26,
              height: 26,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: context.card,
                shape: BoxShape.circle,
                boxShadow: const [BoxShadow(color: Colors.black26, blurRadius: 4, offset: Offset(0, 1))],
              ),
              child: Text(fruit, style: const TextStyle(fontSize: 15)),
            ),
          ),
        ]),
      ),
    );
  }
}

/// 👋 that waves a few times when Home opens, then rests.
class _WavingHand extends StatefulWidget {
  const _WavingHand();

  @override
  State<_WavingHand> createState() => _WavingHandState();
}

class _WavingHandState extends State<_WavingHand> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1600))..forward();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
        animation: _c,
        builder: (_, child) => Transform.rotate(
          // Three waves, easing out to still.
          angle: math.sin(_c.value * math.pi * 6) * 0.45 * (1 - _c.value),
          alignment: const Alignment(0.3, 0.8),
          child: child,
        ),
        child: const Text('👋', style: TextStyle(fontSize: 26)),
      );
}

/// Home's **My Ingredient Rules** card: warm amber gradient with a big faded
/// checklist in the corner, the title and a one-line pitch, three stat tiles
/// (lists, alerting lists, words) and the lists as white pills with their colour
/// (a bell on Alert lists), then a **Manage rules** call to action.
class _RulesCard extends StatelessWidget {
  final VoidCallback onTap;
  const _RulesCard({required this.onTap});

  static const _warm = LinearGradient(
    colors: [Color(0xFFFFB547), Color(0xFFF97316)],
    begin: Alignment.topLeft,
    end: Alignment.bottomRight,
  );

  @override
  Widget build(BuildContext context) {
    final s = AppState.I;
    final t = Theme.of(context).textTheme;
    final lists = s.filters.where((f) => !f.catchAll).toList();
    final alerting = s.filters.where((f) => f.alerts).length;
    final words = {for (final f in lists) ...f.terms}.length;
    Widget stat(String value, String label) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 10),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.20),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
            ),
            child: Column(children: [
              Text(value, style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w900)),
              Text(label,
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.9), fontSize: 11.5, fontWeight: FontWeight.w700)),
            ]),
          ),
        );
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: _warm,
        borderRadius: BorderRadius.circular(20),
        boxShadow: [BoxShadow(color: const Color(0xFFF97316).withValues(alpha: 0.30), blurRadius: 16, offset: const Offset(0, 6))],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Stack(children: [
              // Big faded checklist in the corner, for depth.
              Positioned(
                right: -18,
                top: -14,
                child: Icon(Icons.fact_check_rounded, size: 130, color: Colors.white.withValues(alpha: 0.13)),
              ),
              Padding(
                padding: const EdgeInsets.all(18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(15)),
                      child: const Icon(Icons.checklist_rounded, color: Color(0xFFF97316), size: 28),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('My Ingredient Rules',
                            style: t.titleLarge!.copyWith(color: Colors.white, fontWeight: FontWeight.w800, height: 1.15)),
                        const SizedBox(height: 2),
                        Text('We flag what you avoid on every scan',
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.92), fontSize: 13, fontWeight: FontWeight.w600)),
                      ]),
                    ),
                  ]),
                  const SizedBox(height: 14),
                  Row(children: [
                    stat('${lists.length}', lists.length == 1 ? 'List' : 'Lists'),
                    const SizedBox(width: 8),
                    stat('$alerting', 'Alerting'),
                    const SizedBox(width: 8),
                    stat('$words', 'Ingredients'),
                  ]),
                  const SizedBox(height: 14),
                  Wrap(spacing: 7, runSpacing: 7, children: [
                    for (final f in lists.take(5))
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(20),
                          boxShadow: const [BoxShadow(color: Colors.black12, blurRadius: 4, offset: Offset(0, 1))],
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Container(
                              width: 9,
                              height: 9,
                              decoration: BoxDecoration(color: Color(f.color), shape: BoxShape.circle)),
                          const SizedBox(width: 6),
                          Text(f.name,
                              style: const TextStyle(
                                  fontSize: 12.5, fontWeight: FontWeight.w700, color: Color(0xFF3A2A12))),
                          if (f.alerts) ...[
                            const SizedBox(width: 4),
                            const Icon(Icons.notifications_active_rounded, size: 13, color: Color(0xFFE5484D)),
                          ],
                        ]),
                      ),
                    if (lists.length > 5)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.22),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text('+${lists.length - 5} more',
                            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Colors.white)),
                      ),
                  ]),
                  const SizedBox(height: 16),
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
                      Icon(Icons.tune_rounded, size: 18, color: Color(0xFFF97316)),
                      SizedBox(width: 8),
                      Text('Manage My Rules',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 14.5, color: Color(0xFFC2410C))),
                      SizedBox(width: 4),
                      Icon(Icons.arrow_forward_rounded, size: 18, color: Color(0xFFC2410C)),
                    ]),
                  ),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }
}
