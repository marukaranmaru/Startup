import 'package:flutter/material.dart';

import '../config.dart';
import '../services/app_state.dart';
import '../widgets/google_button.dart';
import 'home_screen.dart';
import 'login_screen.dart';
import '../theme.dart';

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final green = Theme.of(context).colorScheme.primary;
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(flex: 2),
              Center(
                child: Container(
                  width: 112,
                  height: 112,
                  decoration: BoxDecoration(
                    color: green,
                    borderRadius: BorderRadius.circular(32),
                    boxShadow: [
                      BoxShadow(color: green.withValues(alpha: 0.35), blurRadius: 30, offset: const Offset(0, 12)),
                    ],
                  ),
                  child: const Icon(Icons.qr_code_scanner_rounded, size: 60, color: Colors.white),
                ),
              ),
              const SizedBox(height: 32),
              Text(AppConfig.appName,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium!.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 12),
              Text(
                'Scan any food barcode to see what\'s inside, how healthy it is, and better choices.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyLarge!.copyWith(color: context.muted, height: 1.4),
              ),
              const SizedBox(height: 28),
              const _Feature(icon: Icons.list_alt_rounded, text: 'Full ingredient list'),
              const _Feature(icon: Icons.favorite_border_rounded, text: 'Health score out of 100'),
              const _Feature(icon: Icons.lightbulb_outline_rounded, text: 'Tips and healthier swaps'),
              const Spacer(flex: 3),
              const GoogleSignInButton(),
              const SizedBox(height: 12),
              FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                onPressed: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => const LoginScreen(startInSignUp: true))),
                child: const Text('Create an account', style: TextStyle(fontSize: 16)),
              ),
              const SizedBox(height: 12),
              OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(54)),
                onPressed: () =>
                    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const LoginScreen())),
                child: const Text('I already have an account', style: TextStyle(fontSize: 16)),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () {
                  AppState.I.continueAsGuest();
                  Navigator.of(context).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const HomeScreen()), (_) => false);
                },
                child: const Text('Continue as guest'),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      ),
    );
  }
}

class _Feature extends StatelessWidget {
  final IconData icon;
  final String text;
  const _Feature({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 24),
        child: Row(children: [
          Icon(icon, color: Theme.of(context).colorScheme.primary),
          const SizedBox(width: 14),
          Text(text, style: const TextStyle(fontSize: 16)),
        ]),
      );
}
