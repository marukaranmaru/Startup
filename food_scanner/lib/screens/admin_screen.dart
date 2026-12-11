import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../services/catalog.dart';
import '../services/label_reader.dart';
import '../services/scoring.dart';
import '../theme.dart';

/// Admin screen: only reachable when AppState.isAdmin (the signed-in email is
/// in the `admins` table). The database checks it again on every call
/// (`admin_stats`, `admin_users`, the product_submissions / label-photos policies,
/// `admin_approve_submission`, `admin_reject_submission`),
/// so nobody else can read this data even with a tampered app.
class AdminScreen extends StatefulWidget {
  const AdminScreen({super.key});

  @override
  State<AdminScreen> createState() => _AdminScreenState();
}

/// Waiting items (actionable), shown as badges on the tabs and on Overview.
final _actions = ValueNotifier<({int ingredients, int submissions})?>(null);

Future<void> _loadActions() async {
  final c = await CatalogApi.adminActionCounts();
  if (c != null) _actions.value = c;
}

class _AdminScreenState extends State<AdminScreen> {
  @override
  void initState() {
    super.initState();
    _loadActions();
  }

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 5,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Admin'),
            bottom: TabBar(isScrollable: true, tabAlignment: TabAlignment.start, tabs: [
              const Tab(text: 'Overview'),
              const Tab(text: 'Users'),
              Tab(child: ValueListenableBuilder(
                  valueListenable: _actions,
                  builder: (_, a, __) => _TabBadge('Submissions', a?.submissions ?? 0))),
              const Tab(text: 'Feedback'),
              Tab(child: ValueListenableBuilder(
                  valueListenable: _actions,
                  builder: (_, a, __) => _TabBadge('New Ingredients', a?.ingredients ?? 0))),
            ]),
          ),
          body: const TabBarView(children: [_Overview(), _Users(), _Submissions(), _Feedback(), _NewIngredients()]),
        ),
      );
}

/// Tab label with a small orange count of items waiting (none when 0).
class _TabBadge extends StatelessWidget {
  final String label;
  final int count;
  const _TabBadge(this.label, this.count);

  @override
  Widget build(BuildContext context) => Row(mainAxisSize: MainAxisSize.min, children: [
        Text(label),
        if (count > 0) ...[
          const SizedBox(width: 6),
          CountBadge(count),
        ],
      ]);
}

/// Small orange pill with a number, for items waiting for an admin.
class CountBadge extends StatelessWidget {
  final int count;
  const CountBadge(this.count, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
        decoration: BoxDecoration(color: brandAccent, borderRadius: BorderRadius.circular(10)),
        child: Text(count > 99 ? '99+' : '$count',
            style: const TextStyle(color: Colors.white, fontSize: 11.5, fontWeight: FontWeight.w800)),
      );
}

/// Overview's "Needs Your Action" card: what's waiting, tap to open that tab.
class _ActionCard extends StatelessWidget {
  const _ActionCard();

  @override
  Widget build(BuildContext context) => ValueListenableBuilder(
        valueListenable: _actions,
        builder: (context, a, _) {
          if (a == null) return const SizedBox.shrink();
          Widget row(IconData icon, String label, int n, int tab) => ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(icon, color: n > 0 ? brandAccent : context.faint),
                title: Text(label, style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text(n == 0 ? 'Nothing waiting' : '$n waiting for review'),
                trailing: n > 0 ? CountBadge(n) : Icon(Icons.check_circle_rounded, color: context.faint),
                onTap: () => DefaultTabController.of(context).animateTo(tab),
              );
          return Card(
            margin: const EdgeInsets.only(bottom: 16),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 12, 4),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Needs Your Action', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                row(Icons.fiber_new_rounded, 'New Ingredients', a.ingredients, 4),
                row(Icons.inventory_2_outlined, 'Product Submissions', a.submissions, 2),
              ]),
            ),
          );
        },
      );
}

SupabaseClient get _db => Supabase.instance.client;

String _date(dynamic v, {bool time = true}) {
  final d = DateTime.tryParse(v?.toString() ?? '')?.toLocal();
  if (d == null) return '-';
  String two(int n) => n.toString().padLeft(2, '0');
  final day = '${d.year}-${two(d.month)}-${two(d.day)}';
  return time ? '$day ${two(d.hour)}:${two(d.minute)}' : day;
}

/// Loads with [load], shows a spinner / error with retry, pull to refresh.
class _Loader<T> extends StatefulWidget {
  final Future<T> Function() load;
  final Widget Function(BuildContext, T) builder;
  const _Loader({super.key, required this.load, required this.builder});

  @override
  State<_Loader<T>> createState() => _LoaderState<T>();
}

class _LoaderState<T> extends State<_Loader<T>> {
  late Future<T> _f = widget.load();

  Future<void> _refresh() async {
    final f = widget.load();
    setState(() => _f = f);
    try {
      await f;
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) => FutureBuilder<T>(
        future: _f,
        builder: (context, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return ListView(padding: const EdgeInsets.all(24), children: [
              Text('Could not load: ${snap.error}', style: TextStyle(color: context.muted)),
              const SizedBox(height: 12),
              Align(alignment: Alignment.centerLeft, child: FilledButton(onPressed: _refresh, child: const Text('Try again'))),
            ]);
          }
          return RefreshIndicator(onRefresh: _refresh, child: widget.builder(context, snap.data as T));
        },
      );
}

// ---------------- Overview ----------------

class _Overview extends StatelessWidget {
  const _Overview();

  @override
  Widget build(BuildContext context) => _Loader<Map<String, dynamic>>(
        load: () async => Map<String, dynamic>.from(await _db.rpc('admin_stats') as Map),
        builder: (context, s) {
          final days = ((s['per_day'] as List?) ?? []).cast<Map>();
          int n(String k) => (s[k] as num?)?.toInt() ?? 0;
          return ListView(padding: const EdgeInsets.all(16), children: [
            const _ActionCard(),
            Wrap(spacing: 10, runSpacing: 10, children: [
              _Stat('Users', n('users'), sub: '+${n('users_today')} today · +${n('users_7d')} in 7 days'),
              _Stat('Google sign-ins', n('google_users')),
              _Stat('Gave a phone number', n('with_phone')),
              _Stat('Products in catalogue', n('products')),
              _Stat('Barcode scans', n('product_scans'), sub: '${n('history_scans')} saved to history'),
              _Stat('Product submissions', n('label_scans'), sub: '${n('submissions_pending')} waiting for review · +${n('label_scans_today')} today'),
              _Stat('Ingredients known', n('ingredients')),
            ]),
            const SizedBox(height: 20),
            const Text('Last 14 days', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            const SizedBox(height: 8),
            Table(
              columnWidths: const {0: FlexColumnWidth(2)},
              children: [
                const TableRow(children: [
                  _Cell('Day', bold: true),
                  _Cell('Sign-ups', bold: true),
                  _Cell('History Scans', bold: true),
                  _Cell('No Barcode', bold: true),
                ]),
                for (final d in days.reversed)
                  TableRow(children: [
                    _Cell(d['day']?.toString() ?? ''),
                    _Cell('${d['signups'] ?? 0}'),
                    _Cell('${d['scans'] ?? 0}'),
                    _Cell('${d['label_scans'] ?? 0}'),
                  ]),
              ],
            ),
            const SizedBox(height: 12),
            Text('Guests\' barcode scans count in "Barcode scans" but not in "History scans".',
                style: TextStyle(color: context.faint, fontSize: 12)),
          ]);
        },
      );
}

class _Stat extends StatelessWidget {
  final String label;
  final int value;
  final String? sub;
  const _Stat(this.label, this.value, {this.sub});

  @override
  Widget build(BuildContext context) => Container(
        width: (MediaQuery.of(context).size.width - 42) / 2,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: context.card, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$value', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          if (sub != null) Text(sub!, style: TextStyle(color: context.muted, fontSize: 12)),
        ]),
      );
}

class _Cell extends StatelessWidget {
  final String text;
  final bool bold;
  const _Cell(this.text, {this.bold = false});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Text(text, style: TextStyle(fontWeight: bold ? FontWeight.w700 : FontWeight.normal, fontSize: 13)),
      );
}

// ---------------- Users ----------------

class _Users extends StatefulWidget {
  const _Users();

  @override
  State<_Users> createState() => _UsersState();
}

class _UsersState extends State<_Users> {
  String _q = '';

  @override
  Widget build(BuildContext context) => _Loader<List<Map<String, dynamic>>>(
        load: () async => ((await _db.rpc('admin_users')) as List).map((e) => Map<String, dynamic>.from(e as Map)).toList(),
        builder: (context, all) {
          final q = _q.trim().toLowerCase();
          final users = q.isEmpty
              ? all
              : all
                  .where((u) => [u['email'], u['first_name'], u['last_name'], u['phone']]
                      .any((v) => (v ?? '').toString().toLowerCase().contains(q)))
                  .toList();
          return ListView(padding: const EdgeInsets.fromLTRB(12, 12, 12, 24), children: [
            TextField(
              onChanged: (v) => setState(() => _q = v),
              decoration: const InputDecoration(
                  hintText: 'Search name, email or phone', prefixIcon: Icon(Icons.search_rounded), isDense: true),
            ),
            const SizedBox(height: 8),
            Text('${users.length} of ${all.length} users', style: TextStyle(color: context.muted)),
            const SizedBox(height: 4),
            for (final u in users)
              Card(
                margin: const EdgeInsets.symmetric(vertical: 4),
                child: ListTile(
                  leading: Icon(u['provider'] == 'google' ? Icons.g_mobiledata_rounded : Icons.mail_outline_rounded, size: 30),
                  title: Text('${u['first_name'] ?? ''} ${u['last_name'] ?? ''}'.trim().isEmpty
                      ? (u['email'] ?? '-').toString()
                      : '${u['first_name'] ?? ''} ${u['last_name'] ?? ''}'.trim()),
                  subtitle: Text([
                    u['email'] ?? '',
                    if ((u['phone'] ?? '').toString().isNotEmpty) u['phone'],
                    'Joined ${_date(u['created_at'], time: false)} · last in ${_date(u['last_sign_in_at'])}',
                    '${u['scans'] ?? 0} history scans · ${u['label_scans'] ?? 0} submissions',
                  ].join('\n')),
                  isThreeLine: true,
                ),
              ),
          ]);
        },
      );
}

// ---------------- Photos ----------------

/// Signed links to the private label-photos (valid 1 hour), cached per session.
final _urls = <String, Future<String>>{};
Future<String> _photoUrl(String path) =>
    _urls.putIfAbsent(path, () => _db.storage.from('label-photos').createSignedUrl(path, 3600));

class _Photo extends StatelessWidget {
  final String? path;
  final double size;
  const _Photo(this.path, {this.size = 56});

  @override
  Widget build(BuildContext context) {
    final box = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(color: context.placeholder, borderRadius: BorderRadius.circular(10)),
      child: Icon(Icons.image_not_supported_outlined, color: context.faintest),
    );
    final p = path;
    if (p == null || p.isEmpty) return box;
    return FutureBuilder<String>(
      future: _photoUrl(p),
      builder: (context, snap) => snap.hasData
          ? ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: Image.network(snap.data!, width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, __, ___) => box),
            )
          : box,
    );
  }
}

// ---------------- Submissions ----------------

/// Product submissions (photo checks and failed scans), filtered by status.
class _Submissions extends StatefulWidget {
  const _Submissions();

  @override
  State<_Submissions> createState() => _SubmissionsState();
}

class _SubmissionsState extends State<_Submissions> {
  String _status = 'pending';
  int _reload = 0;

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: Wrap(spacing: 8, children: [
            for (final s in const ['pending', 'approved', 'rejected'])
              ChoiceChip(
                label: Text(s[0].toUpperCase() + s.substring(1)),
                selected: _status == s,
                onSelected: (_) => setState(() => _status = s),
              ),
          ]),
        ),
        Expanded(
          child: _Loader<List<Map<String, dynamic>>>(
            key: ValueKey('$_status$_reload'),
            load: () async => (await _db
                    .from('product_submissions')
                    .select()
                    .eq('status', _status)
                    .order('created_at', ascending: _status == 'pending')
                    .limit(200))
                .map((e) => Map<String, dynamic>.from(e))
                .toList(),
            builder: (context, rows) => rows.isEmpty
                ? ListView(padding: const EdgeInsets.all(24), children: [
                    Text('No $_status submissions.', style: TextStyle(color: context.muted)),
                  ])
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: rows.length,
                    itemBuilder: (context, i) {
                      final r = rows[i];
                      final ingredients = (r['ingredients_text'] ?? '').toString();
                      final code = (r['barcode'] ?? '').toString();
                      return Card(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        child: ListTile(
                          leading: _Photo(r['product_photo'] ?? r['ingredients_photo']),
                          title: Text((r['product_name'] ?? 'Unnamed product').toString()),
                          subtitle: Text(
                            '${_date(r['created_at'])} · ${code.isEmpty ? 'no barcode' : code}'
                            ' · ${r['user_id'] == null ? 'guest' : 'signed in'}\n$ingredients',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                          ),
                          isThreeLine: true,
                          onTap: () async {
                            final changed = await Navigator.of(context).push<bool>(
                                MaterialPageRoute(builder: (_) => _SubmissionDetail(row: r)));
                            if (changed == true && mounted) setState(() => _reload++);
                          },
                        ),
                      );
                    },
                  ),
          ),
        ),
      ]);
}

/// One submission: its photos and text, editable fields, and Approve / Reject.
/// Approving needs only the ingredients; everything else is optional.
class _SubmissionDetail extends StatefulWidget {
  final Map<String, dynamic> row;
  const _SubmissionDetail({required this.row});

  @override
  State<_SubmissionDetail> createState() => _SubmissionDetailState();
}

class _SubmissionDetailState extends State<_SubmissionDetail> {
  Map<String, dynamic> get r => widget.row;
  late final _name = TextEditingController(text: (r['product_name'] ?? '').toString());
  late final _brand = TextEditingController(text: (r['brand'] ?? '').toString());
  late final _ingredients = TextEditingController(text: (r['ingredients_text'] ?? '').toString());
  late final _contains = TextEditingController(text: (r['contains_text'] ?? '').toString());
  final _note = TextEditingController();
  bool _busy = false;

  bool get _pending => (r['status'] ?? 'pending') == 'pending';

  @override
  void dispose() {
    for (final c in [_name, _brand, _ingredients, _contains, _note]) {
      c.dispose();
    }
    super.dispose();
  }

  void _toast(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  NutritionRead? _nutrition() {
    final n = r['nutrition'];
    if (n is! Map || n.isEmpty) return null;
    final values = <String, double>{
      for (final e in n.entries)
        if (e.value is num) e.key.toString(): (e.value as num).toDouble(),
    };
    if (values.isEmpty) return null;
    return NutritionRead(
      per100g: r['nutrition_per_100g'] == true,
      servingGrams: (r['serving_grams'] as num?)?.toDouble(),
      values: values,
    );
  }

  /// Copies the private product photo to the public product-photos bucket.
  Future<String?> _publishPhoto() async {
    final path = (r['product_photo'] ?? '').toString();
    if (path.isEmpty) return null;
    try {
      final bytes = await _db.storage.from('label-photos').download(path);
      final key = 'submission-${r['id']}.jpg';
      await _db.storage.from('product-photos').uploadBinary(key, bytes,
          fileOptions: const FileOptions(contentType: 'image/jpeg', upsert: true));
      return _db.storage.from('product-photos').getPublicUrl(key);
    } catch (e) {
      debugPrint('Publishing product photo failed: $e');
      return null;
    }
  }

  Future<void> _approve() async {
    final ingredients = _ingredients.text.trim();
    if (ingredients.isEmpty) {
      _toast('The ingredients are required to approve.');
      return;
    }
    setState(() => _busy = true);
    try {
      final product = LabelReader.buildProduct(
        name: _name.text,
        ingredients: ingredients,
        contains: _contains.text.trim(),
        nutrition: _nutrition(),
        servingGrams: (r['serving_grams'] as num?)?.toDouble(),
        productPhoto: await _publishPhoto(),
      );
      final data = Map<String, dynamic>.from(product.raw)
        ..remove('source')
        ..remove('code')
        ..['brands'] = _brand.text.trim();
      final code = await _db.rpc('admin_approve_submission', params: {
        'p_id': r['id'],
        'p_data': data,
        'p_score': scoreProduct(product).score,
        'p_ingredients': product.ingredientList,
        'p_note': _note.text.trim().isEmpty ? null : _note.text.trim(),
      });
      _toast('Approved. Added to products as $code.');
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      _toast('Could not approve: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _reject() async {
    setState(() => _busy = true);
    try {
      await _db.rpc('admin_reject_submission', params: {
        'p_id': r['id'],
        'p_note': _note.text.trim().isEmpty ? null : _note.text.trim(),
      });
      _toast('Rejected.');
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      _toast('Could not reject: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    Widget section(String title, String? text) => (text == null || text.trim().isEmpty)
        ? const SizedBox.shrink()
        : Padding(
            padding: const EdgeInsets.only(top: 16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
              const SizedBox(height: 4),
              SelectableText(text),
            ]),
          );
    Widget field(TextEditingController c, String label, {int lines = 1}) => Padding(
          padding: const EdgeInsets.only(top: 10),
          child: TextField(
            controller: c,
            enabled: _pending && !_busy,
            minLines: lines,
            maxLines: lines == 1 ? 1 : 10,
            decoration: InputDecoration(labelText: label, isDense: true),
          ),
        );
    final photos = [
      ('Ingredients', r['ingredients_photo']),
      ('Nutrition facts', r['nutrition_photo']),
      ('Product', r['product_photo']),
    ].where((p) => (p.$2 ?? '').toString().isNotEmpty).toList();
    final nutrition = (r['nutrition'] as Map?)?.entries.map((e) => '${e.key}: ${e.value}').join('\n');
    final code = (r['barcode'] ?? '').toString();
    final status = (r['status'] ?? 'pending').toString();
    return Scaffold(
      appBar: AppBar(title: Text((r['product_name'] ?? 'Unnamed product').toString())),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text(
          '${_date(r['created_at'])} · ${r['user_id'] ?? 'guest'}\n'
          '${code.isEmpty ? 'No Barcode' : 'Barcode $code (scan found nothing)'} · ${status.toUpperCase()}'
          '${r['reviewed_by'] == null ? '' : ' by ${r['reviewed_by']}'}'
          '${r['review_note'] == null ? '' : '\nNote: ${r['review_note']}'}',
          style: TextStyle(color: context.muted),
        ),
        const SizedBox(height: 12),
        if (photos.isEmpty) Text('No photos saved.', style: TextStyle(color: context.faint)),
        for (final p in photos) ...[
          Text(p.$1, style: const TextStyle(fontWeight: FontWeight.w700)),
          const SizedBox(height: 6),
          FutureBuilder<String>(
            future: _photoUrl(p.$2.toString()),
            builder: (context, snap) => snap.hasData
                ? ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: InteractiveViewer(child: Image.network(snap.data!, fit: BoxFit.contain)),
                  )
                : const SizedBox(height: 120, child: Center(child: CircularProgressIndicator())),
          ),
          const SizedBox(height: 14),
        ],
        const Text('Product Details', style: TextStyle(fontWeight: FontWeight.w800)),
        field(_ingredients, 'Ingredients (required)', lines: 3),
        field(_name, 'Product name (optional)'),
        field(_brand, 'Brand (optional)'),
        field(_contains, 'Contains (allergen statement, optional)'),
        section(
            'Nutrition values read (${r['nutrition_per_100g'] == true ? 'per 100 g' : 'per serving'}'
            '${r['serving_grams'] == null ? '' : ', serving ${r['serving_grams']} g'})',
            nutrition),
        section('Text read from the ingredients photo', r['ingredients_raw_text']?.toString()),
        section('Text read from the nutrition photo', r['nutrition_raw_text']?.toString()),
        if (_pending) ...[
          field(_note, 'Note (optional, e.g. why it was rejected)'),
          const SizedBox(height: 16),
          Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _busy ? null : _reject,
                icon: const Icon(Icons.close_rounded),
                label: const Text('Reject'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: FilledButton.icon(
                onPressed: _busy ? null : _approve,
                icon: const Icon(Icons.check_rounded),
                label: const Text('Approve'),
              ),
            ),
          ]),
        ],
      ]),
    );
  }
}


// ---------------- Feedback: bug reports and support queries ----------------

class _Feedback extends StatefulWidget {
  const _Feedback();

  @override
  State<_Feedback> createState() => _FeedbackState();
}

class _FeedbackState extends State<_Feedback> {
  /// 'open' / 'fixed' / 'closed' bug reports, or 'queries'.
  String _view = 'open';
  int _reload = 0;

  Future<void> _setStatus(Map<String, dynamic> r, String status) async {
    try {
      await _db.from('bug_reports').update({'status': status}).eq('id', r['id']);
      if (mounted) setState(() => _reload++);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not update: $e')));
      }
    }
  }

  @override
  Widget build(BuildContext context) => Column(children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 0),
          child: Wrap(spacing: 8, children: [
            for (final (k, label) in const [
              ('open', 'Open Bugs'),
              ('fixed', 'Fixed'),
              ('closed', 'Closed'),
              ('queries', 'Queries'),
            ])
              ChoiceChip(label: Text(label), selected: _view == k, onSelected: (_) => setState(() => _view = k)),
          ]),
        ),
        Expanded(
          child: _Loader<List<Map<String, dynamic>>>(
            key: ValueKey('$_view$_reload'),
            load: () async => (await (_view == 'queries'
                        ? _db.from('support_queries').select().order('created_at', ascending: false)
                        : _db
                            .from('bug_reports')
                            .select()
                            .eq('status', _view)
                            .order('created_at', ascending: false))
                    .limit(200))
                .map((e) => Map<String, dynamic>.from(e))
                .toList(),
            builder: (context, rows) => rows.isEmpty
                ? ListView(padding: const EdgeInsets.all(24), children: [
                    Text(_view == 'queries' ? 'No queries yet.' : 'No $_view bug reports.',
                        style: TextStyle(color: context.muted)),
                  ])
                : ListView.builder(
                    padding: const EdgeInsets.all(12),
                    itemCount: rows.length,
                    itemBuilder: (context, i) {
                      final r = rows[i];
                      final who = (r['user_email'] ?? (r['user_id'] == null ? 'guest' : 'signed in')).toString();
                      if (_view == 'queries') {
                        return Card(
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          child: ListTile(
                            leading: const Icon(Icons.mail_outline_rounded),
                            title: Text((r['subject'] ?? 'Query').toString()),
                            subtitle: SelectableText('${_date(r['created_at'])} · $who\n${r['message'] ?? ''}'),
                          ),
                        );
                      }
                      final details = r['details'] is Map ? Map<String, dynamic>.from(r['details']) : const {};
                      return Card(
                        margin: const EdgeInsets.symmetric(vertical: 4),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(r['screen']?.toString() ?? '-', style: const TextStyle(fontWeight: FontWeight.w800)),
                            Text('${_date(r['created_at'])} · $who · v${r['app_version'] ?? '?'}',
                                style: TextStyle(color: context.muted, fontSize: 12)),
                            const SizedBox(height: 6),
                            SelectableText((r['description'] ?? '').toString()),
                            if (details.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              SelectableText(
                                [for (final e in details.entries) if (e.value != null) '${e.key}: ${e.value}'].join('\n'),
                                style: TextStyle(color: context.muted, fontSize: 12),
                              ),
                            ],
                            Align(
                              alignment: Alignment.centerRight,
                              child: Wrap(spacing: 4, children: [
                                for (final st in const ['open', 'fixed', 'closed'])
                                  if (st != _view)
                                    TextButton(
                                      onPressed: () => _setStatus(r, st),
                                      child: Text('Mark ${st[0].toUpperCase()}${st.substring(1)}'),
                                    ),
                              ]),
                            ),
                          ]),
                        ),
                      );
                    },
                  ),
          ),
        ),
      ]);
}

/// New Ingredients: ingredients from scans that the database didn't know yet
/// (`ingredients.review_status = 'pending'`). They show on products under the
/// read-only New Ingredients group until reviewed here. **Approve** makes it a
/// normal ingredient (it then shows in the user's lists or Unlisted); **Cancel**
/// marks it as not an ingredient (e.g. misread text) and products stop showing it.
class _NewIngredients extends StatefulWidget {
  const _NewIngredients();

  @override
  State<_NewIngredients> createState() => _NewIngredientsState();
}

class _NewIngredientsState extends State<_NewIngredients> {
  int _reload = 0;
  final Set<int> _busy = {};

  Future<void> _review(Map<String, dynamic> r, bool approve) async {
    final id = (r['id'] as num).toInt();
    setState(() => _busy.add(id));
    try {
      await _db.rpc('admin_review_ingredient', params: {'p_id': id, 'p_approve': approve});
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(approve
              ? '"${r['name']}" approved: it is now a permanent ingredient.'
              : '"${r['name']}" rejected and removed.')));
      setState(() => _reload++);
      _loadActions();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not update: $e')));
      }
    } finally {
      if (mounted) setState(() => _busy.remove(id));
    }
  }

  @override
  Widget build(BuildContext context) => _Loader<List<Map<String, dynamic>>>(
        key: ValueKey(_reload),
        load: () async => ((await _db.rpc('admin_pending_ingredients')) as List)
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList(),
        builder: (context, rows) => rows.isEmpty
            ? ListView(padding: const EdgeInsets.all(24), children: [
                Text('No new ingredients waiting for review.', style: TextStyle(color: context.muted)),
              ])
            : ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: rows.length + 1,
                itemBuilder: (context, i) {
                  if (i == 0) {
                    return Padding(
                      padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
                      child: Text(
                          '${rows.length} waiting. Approve makes it a permanent ingredient; '
                          'Reject marks it as not an ingredient (e.g. misread text) and hides it on products.',
                          style: TextStyle(color: context.muted, fontSize: 13)),
                    );
                  }
                  final r = rows[i - 1];
                  final id = (r['id'] as num).toInt();
                  final busy = _busy.contains(id);
                  final count = (r['product_count'] as num?)?.toInt() ?? 0;
                  return Card(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(14, 10, 8, 6),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        SelectableText((r['name'] ?? '').toString(),
                            style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                        const SizedBox(height: 2),
                        Text(
                            'First seen ${_date(r['first_seen_at'])} · in $count product${count == 1 ? '' : 's'}'
                            '${r['example'] == null ? '' : '\nFor example: ${r['example']}'}',
                            style: TextStyle(color: context.muted, fontSize: 12.5)),
                        Row(mainAxisAlignment: MainAxisAlignment.end, children: [
                          TextButton.icon(
                            onPressed: busy ? null : () => _review(r, false),
                            icon: const Icon(Icons.close_rounded),
                            label: const Text('Reject'),
                            style: TextButton.styleFrom(foregroundColor: Theme.of(context).colorScheme.error),
                          ),
                          const SizedBox(width: 4),
                          FilledButton.icon(
                            onPressed: busy ? null : () => _review(r, true),
                            icon: const Icon(Icons.check_rounded),
                            label: const Text('Approve'),
                          ),
                        ]),
                      ]),
                    ),
                  );
                },
              ),
      );
}
