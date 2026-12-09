import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import 'app_state.dart';

/// Bug reports from inside the app (Report a Bug). Saved to the `bug_reports`
/// table with the screen it came from and some context (e.g. the barcode), so
/// admins can read them in Admin > Bugs. Guests can report too.
class BugReport {
  static SupabaseClient get _db => Supabase.instance.client;

  /// Kept in step with `version:` in pubspec.yaml.
  static const appVersion = '0.1.0';

  /// Returns null when saved, or an error message.
  static Future<String?> send({
    required String screen,
    required String description,
    Map<String, dynamic>? details,
  }) async {
    if (!AppConfig.hasSupabase || AppConfig.demo) return 'Reporting needs the online app (not demo mode).';
    try {
      await _db.from('bug_reports').insert({
        'user_id': _db.auth.currentUser?.id,
        'user_email': AppState.I.email,
        'screen': screen,
        'description': description.trim(),
        'details': {
          ...?details,
          'platform': kIsWeb ? 'web' : defaultTargetPlatform.name,
        },
        'app_version': appVersion,
      });
      return null;
    } catch (e) {
      debugPrint('Bug report failed: $e');
      return 'Could not send the report. Check your connection and try again.';
    }
  }
}

/// Opens the Report a Bug form. [screen] names where it was opened from;
/// [details] is extra context saved with it (barcode, product name...).
Future<void> showReportBug(BuildContext context, {required String screen, Map<String, dynamic>? details}) async {
  final ctrl = TextEditingController();
  final sent = await showDialog<bool>(
    context: context,
    builder: (ctx) {
      var busy = false;
      String? error;
      return StatefulBuilder(
        builder: (ctx, setState) => AlertDialog(
          title: const Text('Report a Bug'),
          content: SizedBox(
            width: double.maxFinite,
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('What went wrong? We\'ll also send which page you were on ($screen).',
                  style: const TextStyle(fontSize: 13)),
              const SizedBox(height: 10),
              TextField(
                controller: ctrl,
                autofocus: true,
                minLines: 3,
                maxLines: 6,
                textCapitalization: TextCapitalization.sentences,
                decoration: const InputDecoration(
                  hintText: 'e.g. The ingredients were read wrong',
                  border: OutlineInputBorder(),
                ),
              ),
              if (error != null) ...[
                const SizedBox(height: 8),
                Text(error!, style: const TextStyle(color: Color(0xFFB3261E), fontSize: 13)),
              ],
            ]),
          ),
          actions: [
            TextButton(onPressed: busy ? null : () => Navigator.of(ctx).pop(false), child: const Text('Cancel')),
            FilledButton(
              onPressed: busy
                  ? null
                  : () async {
                      if (ctrl.text.trim().isEmpty) {
                        setState(() => error = 'Please describe the problem.');
                        return;
                      }
                      setState(() {
                        busy = true;
                        error = null;
                      });
                      final err = await BugReport.send(screen: screen, description: ctrl.text, details: details);
                      if (!ctx.mounted) return;
                      if (err == null) {
                        Navigator.of(ctx).pop(true);
                      } else {
                        setState(() {
                          busy = false;
                          error = err;
                        });
                      }
                    },
              child: Text(busy ? 'Sending…' : 'Send'),
            ),
          ],
        ),
      );
    },
  );
  ctrl.dispose();
  if (sent == true && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Thanks! Your bug report was sent.')));
  }
}

/// App bar button that opens Report a Bug.
class ReportBugButton extends StatelessWidget {
  final String screen;
  final Map<String, dynamic> Function()? details;
  const ReportBugButton({super.key, required this.screen, this.details});

  @override
  Widget build(BuildContext context) => IconButton(
        tooltip: 'Report a Bug',
        icon: const Icon(Icons.bug_report_outlined),
        onPressed: () => showReportBug(context, screen: screen, details: details?.call()),
      );
}
