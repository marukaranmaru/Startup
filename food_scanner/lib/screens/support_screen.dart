import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../services/app_state.dart';
import '../services/bug_report.dart';
import '../theme.dart';

/// Help & Support: Submit a Query (emails us), Report a Bug, About Us and the contact email.
/// Opened from the Home menu (☰) and from Profile.
class SupportScreen extends StatelessWidget {
  const SupportScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget tile(IconData icon, String title, String sub, VoidCallback onTap) => Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: Material(
            color: context.card,
            borderRadius: BorderRadius.circular(16),
            child: ListTile(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
              leading: Icon(icon, color: const Color(0xFF1E9E4A)),
              title: Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(sub),
              trailing: const Icon(Icons.chevron_right_rounded),
              onTap: onTap,
            ),
          ),
        );
    return Scaffold(
      appBar: AppBar(title: const Text('Help & Support')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
        tile(Icons.mail_outline_rounded, 'Submit a Query', 'Questions, ideas or feedback. We reply by email.',
            () => _submitQuery(context)),
        tile(Icons.bug_report_outlined, 'Report a Bug', 'Something not working? Tell us what happened.',
            () => showReportBug(context, screen: 'Help & Support')),
        tile(Icons.info_outline_rounded, 'About Us', 'What the app does and where the data comes from.',
            () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const AboutScreen()))),
        const SizedBox(height: 18),
        Text('Contact', style: t.titleMedium!.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        SelectableText(AppConfig.supportEmail, style: t.bodyMedium),
        const SizedBox(height: 18),
        Text('Version ${BugReport.appVersion}', style: t.bodySmall!.copyWith(color: context.faint)),
      ]),
    );
  }

  /// Submit a Query: subject + message. Saved to `support_queries` (so nothing is lost),
  /// then the phone's email app opens addressed to us with it filled in, ready to send.
  static Future<void> _submitQuery(BuildContext context) async {
    final subject = TextEditingController();
    final message = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        String? error;
        return StatefulBuilder(
          builder: (ctx, setState) => AlertDialog(
            title: const Text('Submit a Query'),
            content: SizedBox(
              width: double.maxFinite,
              child: SingleChildScrollView(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  TextField(
                    controller: subject,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(labelText: 'Subject'),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: message,
                    minLines: 4,
                    maxLines: 8,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: const InputDecoration(labelText: 'Your question', border: OutlineInputBorder()),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 8),
                    Text(error!, style: const TextStyle(color: Color(0xFFB3261E), fontSize: 13)),
                  ],
                ]),
              ),
            ),
            actions: [
              TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
              FilledButton(
                onPressed: () {
                  if (message.text.trim().isEmpty) {
                    setState(() => error = 'Please write your question.');
                    return;
                  }
                  Navigator.of(ctx).pop(true);
                },
                child: const Text('Send'),
              ),
            ],
          ),
        );
      },
    );
    final subj = subject.text.trim().isEmpty ? '${AppConfig.appName} query' : subject.text.trim();
    final body = message.text.trim();
    subject.dispose();
    message.dispose();
    if (ok != true) return;

    // Keep a copy in the database (best effort).
    if (AppConfig.hasSupabase) {
      try {
        final db = Supabase.instance.client;
        await db.from('support_queries').insert({
          'user_id': db.auth.currentUser?.id,
          'user_email': AppState.I.email,
          'subject': subj,
          'message': body,
        });
      } catch (_) {}
    }
    final uri = Uri(
      scheme: 'mailto',
      path: AppConfig.supportEmail,
      query: 'subject=${Uri.encodeComponent(subj)}&body=${Uri.encodeComponent(body)}',
    );
    final opened = await launchUrl(uri).catchError((_) => false);
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(opened
          ? 'Your email app is open with your query. Tap send there.'
          : 'Query saved. No email app found: you can also write to ${AppConfig.supportEmail}.'),
    ));
  }
}

/// About Us: what the app does, where the data comes from, contact and version.
class AboutScreen extends StatelessWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('About Us')),
      body: ListView(padding: const EdgeInsets.fromLTRB(16, 8, 16, 32), children: [
        Text(AppConfig.appName, style: t.headlineSmall!.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 10),
        Text(
          '${AppConfig.appName} helps you understand what is in your food. Scan a barcode, or take a photo of '
          'the ingredients, and see a health score, the additives inside, and the ingredients sorted into '
          'your own rules, such as Non-Veg, Dairy, allergies or anything you choose to avoid.\n\n'
          'Product data comes from Open Food Facts, the free and open food database, plus products added '
          'by our users and checked by us. Scores and additive notes are general guidance, not medical advice: '
          'always check the package if you have an allergy.',
          style: t.bodyMedium!.copyWith(height: 1.4),
        ),
        const SizedBox(height: 18),
        Text('Contact', style: t.titleMedium!.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 4),
        SelectableText(AppConfig.supportEmail, style: t.bodyMedium),
        const SizedBox(height: 18),
        Text('Version ${BugReport.appVersion}', style: t.bodySmall!.copyWith(color: context.faint)),
      ]),
    );
  }
}
