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
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => _ReportBugSheet(screen: screen, details: details),
  );
  if (sent == true && context.mounted) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Thanks! Your report was sent to our team.')));
  }
}

/// Report a Problem sheet (Dec 2026, replaces a plain dialog): a header with an
/// icon, the page it's about, a problem type, a described text box with a counter,
/// what gets sent along, and full-width Cancel / Send report buttons.
class _ReportBugSheet extends StatefulWidget {
  final String screen;
  final Map<String, dynamic>? details;
  const _ReportBugSheet({required this.screen, this.details});

  @override
  State<_ReportBugSheet> createState() => _ReportBugSheetState();
}

class _ReportBugSheetState extends State<_ReportBugSheet> {
  static const _types = [
    (Icons.error_outline_rounded, 'Something is wrong'),
    (Icons.info_outline_rounded, 'Wrong information'),
    (Icons.phonelink_erase_rounded, 'Crash or freeze'),
    (Icons.palette_outlined, 'Looks wrong'),
    (Icons.more_horiz_rounded, 'Other'),
  ];
  static const _max = 1000;

  final _ctrl = TextEditingController();
  String _type = _types.first.$2;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    if (_ctrl.text.trim().isEmpty) {
      setState(() => _error = 'Please describe the problem.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final err = await BugReport.send(
      screen: widget.screen,
      description: '[$_type] ${_ctrl.text.trim()}',
      details: {...?widget.details, 'category': _type},
    );
    if (!mounted) return;
    if (err == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() {
        _busy = false;
        _error = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final muted = Theme.of(context).brightness == Brightness.dark ? Colors.white70 : Colors.black54;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Container(
                width: 44,
                height: 44,
                decoration:
                    BoxDecoration(color: scheme.error.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(13)),
                child: Icon(Icons.bug_report_outlined, color: scheme.error),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Report a Problem', style: TextStyle(fontSize: 19, fontWeight: FontWeight.w800)),
                  Text('Tell us what went wrong and we\'ll look into it.',
                      style: TextStyle(color: muted, fontSize: 13)),
                ]),
              ),
            ]),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: scheme.primary.withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.place_outlined, size: 16, color: scheme.primary),
                const SizedBox(width: 6),
                Flexible(
                  child: Text('Page: ${widget.screen}',
                      style: TextStyle(color: scheme.primary, fontSize: 13, fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            const Text('What kind of problem?', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final (icon, label) in _types)
                ChoiceChip(
                  avatar: Icon(icon, size: 18),
                  label: Text(label),
                  selected: _type == label,
                  showCheckmark: false,
                  onSelected: _busy ? null : (_) => setState(() => _type = label),
                ),
            ]),
            const SizedBox(height: 16),
            TextField(
              controller: _ctrl,
              autofocus: true,
              minLines: 4,
              maxLines: 8,
              maxLength: _max,
              enabled: !_busy,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                labelText: 'Describe the problem',
                alignLabelWithHint: true,
                hintText: 'What did you do, what happened, and what did you expect?',
                errorText: _error,
              ),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
            ),
            const SizedBox(height: 4),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Icon(Icons.lock_outline_rounded, size: 14, color: muted),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                    'We also send the page name and app version, plus the product barcode if you\'re on a product. '
                    'Nothing else from your phone.',
                    style: TextStyle(color: muted, fontSize: 12)),
              ),
            ]),
            const SizedBox(height: 18),
            Row(children: [
              Expanded(
                child: OutlinedButton(
                  style: OutlinedButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: _busy ? null : () => Navigator.of(context).pop(false),
                  child: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FilledButton.icon(
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 48)),
                  onPressed: _busy ? null : _send,
                  icon: _busy
                      ? const SizedBox(
                          width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                      : const Icon(Icons.send_rounded, size: 18),
                  label: Text(_busy ? 'Sending…' : 'Send report'),
                ),
              ),
            ]),
          ]),
        ),
      ),
    );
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
