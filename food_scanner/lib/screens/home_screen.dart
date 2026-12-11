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
            toolbarHeight: 62,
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
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 120), // room for the two floating buttons
            children: [
              // Greeting (Dec 2026: the big initial avatar next to it was removed; the
              // user's initial is already in the top bar's avatar, which opens the menu).
              Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Row(children: [
                      Flexible(
                        child: Text(s.signedIn ? 'Hi ${first.isEmpty ? 'there' : first}' : 'Hi there',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: t.titleLarge!.copyWith(fontWeight: FontWeight.w800, fontSize: 24, color: context.strong)),
                      ),
                      const SizedBox(width: 6),
                      const _WavingHand(),
                    ]),
                    const SizedBox(height: 2),
                    Text('What are you eating today?',
                        style: t.bodyLarge!.copyWith(
                            fontSize: 16, fontWeight: FontWeight.w500, color: context.isDark ? Colors.white70 : const Color(0xFF46524C))),
                  ]),
                ),
              ]),
              const SizedBox(height: 16),
              // Scan card, built like the My Ingredient Rules card below (same corners,
              // padding, 50 px icon tile on the left, title, pills, round chevron) on the
              // brand gradient: white icon tile, two pills for the two ways to scan.
              DecoratedBox(
                decoration: BoxDecoration(
                  gradient: brandGradient,
                  borderRadius: BorderRadius.circular(18),
                  boxShadow: [
                    BoxShadow(color: brandGreen.withValues(alpha: 0.25), blurRadius: 14, offset: const Offset(0, 5)),
                  ],
                ),
                child: Material(
                  color: Colors.transparent,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(18),
                    onTap: _scan,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 10),   // tight bottom under the scan icon
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Expanded(
                            // Opens the camera in Barcode mode; swipe or tap Ingredient there.
                            // (Dec 2026: the scan icon moved from here to the bottom-right corner.)
                            child: Text('Scan Barcode or Ingredients',
                                style: t.titleLarge!.copyWith(
                                    color: Colors.white, fontWeight: FontWeight.w800, fontSize: 24, height: 1.2)),
                          ),
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.18),
                              shape: BoxShape.circle,
                            ),
                            child: const Icon(Icons.chevron_right_rounded, color: Colors.white, size: 17),
                          ),
                        ]),
                        const SizedBox(height: 8),
                        // Barcode, Ingredients photo and the scan icon spread evenly across the card
                        // (equal gaps), so the scan icon sits at the right edge, under the arrow.
                        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, crossAxisAlignment: CrossAxisAlignment.center, children: [
                          for (final (icon, label) in const [
                            (Icons.qr_code_rounded, 'Barcode'),
                            (Icons.document_scanner_outlined, 'Ingredients photo'),
                          ]) ...[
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
                          ],
                          Container(
                            width: 54,
                            height: 54,
                            decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(14)),
                            child: const Icon(Icons.qr_code_scanner_rounded, color: brandGreen, size: 32),
                          ),
                        ]),
                      ]),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 14),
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
              const SizedBox(height: 24),
              Row(children: [
                Text('Recent Scans', style: t.titleSmall!.copyWith(fontWeight: FontWeight.w700, fontSize: 15)),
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
                extendedPadding: const EdgeInsets.symmetric(horizontal: 14),
                icon: const Icon(Icons.photo_camera_outlined, size: 20),
                label: const Text('Ingredient'),
              ),
              const SizedBox(height: 10),
              FloatingActionButton.extended(
                heroTag: 'scan',
                onPressed: _scan,
                extendedPadding: const EdgeInsets.symmetric(horizontal: 14),
                icon: const Icon(Icons.qr_code_scanner_rounded, size: 20),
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
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: context.greenTint,
              border: Border.all(color: brandGreen.withValues(alpha: 0.35)),
            ),
            child: initial == null
                ? const Icon(Icons.person_rounded, color: brandGreen, size: 20)
                : Text(initial!.toUpperCase(),
                    style: const TextStyle(color: brandGreen, fontSize: 16, fontWeight: FontWeight.w800)),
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
    // Soft sage tint so the bar stands apart from the page (white looked like part of it).
    return Material(
      color: context.isDark ? AppTheme.darkHeader : AppTheme.barTint,   // same as the top bar
      elevation: 0,
      child: SafeArea(
        top: false,
        child: Container(
          height: 56,
          decoration: BoxDecoration(border: Border(top: BorderSide(color: context.line))),
          child: Row(children: [
            for (final (icon, label, onTap) in items)
              Expanded(
                child: InkWell(
                  onTap: onTap,
                  child: Column(mainAxisAlignment: MainAxisAlignment.center, children: [
                    Icon(icon, color: primary, size: 22),
                    const SizedBox(height: 2),
                    Text(label, style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: context.muted)),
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
/// and "Scanner" in soft sage.
class _Wordmark extends StatelessWidget {
  const _Wordmark();

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(color: brandGreen, borderRadius: BorderRadius.circular(9)),
          child: const Icon(Icons.eco_rounded, color: Colors.white, size: 21),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text.rich(
                TextSpan(children: [
                  TextSpan(text: 'Food ', style: TextStyle(color: context.strong)),
                  const TextSpan(text: 'Scanner', style: TextStyle(color: brandGreen)),
                ]),
                style: const TextStyle(fontSize: 25, fontWeight: FontWeight.w800, letterSpacing: -0.4, height: 1.1)),
          ),
        ),
      ]);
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

  @override
  Widget build(BuildContext context) {
    final s = AppState.I;
    final t = Theme.of(context).textTheme;
    final lists = s.filters.where((f) => !f.catchAll).toList();
    final alerting = s.filters.where((f) => f.alerts).length;
    final words = {for (final f in lists) ...f.terms}.length;
    Widget stat(String value, String label) => Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(vertical: 3),
            decoration: BoxDecoration(
              color: context.card,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: context.line),
            ),
            child: Column(children: [
              Text(value, style: TextStyle(color: context.strong, fontSize: 17, fontWeight: FontWeight.w800, height: 1.15)),
              Text(label,
                  style: TextStyle(
                      color: context.muted, fontSize: 11, fontWeight: FontWeight.w600, height: 1.1)),
            ]),
          ),
        );
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.greenTint,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: brandGreen.withValues(alpha: 0.30), width: 1.2),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(18),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            child: Stack(children: [
              // (The big faded checklist in the corner was removed Dec 2026: it sat behind the arrow.)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 18, 14, 18),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Row(children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(color: brandGreen, borderRadius: BorderRadius.circular(13)),
                      child: const Icon(Icons.checklist_rounded, color: Colors.white, size: 26),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Text('My Ingredient Rules',
                            style: t.titleLarge!.copyWith(color: context.strong, fontWeight: FontWeight.w800, fontSize: 24, height: 1.2)),
                        const SizedBox(height: 2),
                        // "ALERT" in bold red so the card's promise stands out.
                        Text.rich(
                            TextSpan(children: [
                              const TextSpan(text: 'Ingredients You Avoid, We '),
                              TextSpan(text: 'ALERT', style: TextStyle(color: Color(0xFFD32F2F), fontWeight: FontWeight.w800)),
                            ]),
                            style: TextStyle(
                                color: context.isDark ? Colors.white70 : const Color(0xFF46524C), fontSize: 14.5, fontWeight: FontWeight.w500)),
                      ]),
                    ),
                    // Round arrow, as on the scan card: the whole card opens Manage Ingredient Rules.
                    Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(color: brandGreen.withValues(alpha: 0.12), shape: BoxShape.circle),
                      child: const Icon(Icons.chevron_right_rounded, color: brandGreen, size: 22),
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
                  const SizedBox(height: 12),
                  // First four lists, centred; "…" when there are more (Dec 2026).
                  SizedBox(
                   width: double.infinity,   // full width, so the pills really centre (a bare Wrap shrinks to its pills)
                   child: Wrap(alignment: WrapAlignment.center, spacing: 6, runSpacing: 6, children: [
                    for (final f in lists.take(4))
                      Container(
                        // Pill filled with the list's own colour (Dec 2026), text white or dark to suit it.
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                        decoration: BoxDecoration(
                          color: Color(f.color),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(mainAxisSize: MainAxisSize.min, children: [
                          Text(f.name,
                              style: TextStyle(
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w700,
                                  color: Color(f.color).computeLuminance() > 0.5 ? Colors.black87 : Colors.white)),
                          if (f.alerts) ...[
                            const SizedBox(width: 4),
                            Icon(Icons.notifications_active_rounded,
                                size: 13, color: Color(f.color).computeLuminance() > 0.5 ? Colors.black87 : Colors.white),
                          ],
                        ]),
                      ),
                    if (lists.length > 4)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                        decoration: BoxDecoration(
                          color: context.card,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text('…',
                            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: context.muted)),
                      ),
                  ]),
                  ),
                  const SizedBox(height: 10),
                  // Dec 2026: replaces the Manage My Rules button (the arrow by the title shows it opens).
                  SizedBox(
                    width: double.infinity,
                    child: Text.rich(
                        const TextSpan(children: [
                          TextSpan(text: '📋 Build Custom Ingredient List and Set '),
                          TextSpan(text: 'Alerting', style: TextStyle(color: Color(0xFFD32F2F), fontWeight: FontWeight.w700)),
                          TextSpan(text: '\n🔔 Get Alerted When Product Has Ingredients You Avoid'),
                          TextSpan(text: '\n🏷️ Compare Store Prices to Get Best Deal'),
                        ]),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                            color: context.isDark ? Colors.white70 : const Color(0xFF3A4540),
                            fontSize: 13.5,
                            letterSpacing: -0.15,
                            fontWeight: FontWeight.w500,
                            height: 1.4)),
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
