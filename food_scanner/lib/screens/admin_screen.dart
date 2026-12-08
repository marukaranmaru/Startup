import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Admin screen: only reachable when AppState.isAdmin (the signed-in email is
/// in the `admins` table). The database checks it again on every call
/// (`admin_stats`, `admin_users`, the label_scans / label-photos policies),
/// so nobody else can read this data even with a tampered app.
class AdminScreen extends StatelessWidget {
  const AdminScreen({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 3,
        child: Scaffold(
          appBar: AppBar(
            title: const Text('Admin'),
            bottom: const TabBar(tabs: [
              Tab(text: 'Overview'),
              Tab(text: 'Users'),
              Tab(text: 'No barcode'),
            ]),
          ),
          body: const TabBarView(children: [_Overview(), _Users(), _LabelScans()]),
        ),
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
              Text('Could not load: ${snap.error}', style: const TextStyle(color: Colors.black54)),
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
            Wrap(spacing: 10, runSpacing: 10, children: [
              _Stat('Users', n('users'), sub: '+${n('users_today')} today · +${n('users_7d')} in 7 days'),
              _Stat('Google sign-ins', n('google_users')),
              _Stat('Gave a phone number', n('with_phone')),
              _Stat('Products in catalogue', n('products')),
              _Stat('Barcode scans', n('product_scans'), sub: '${n('history_scans')} saved to history'),
              _Stat('No barcode checks', n('label_scans'), sub: '+${n('label_scans_today')} today'),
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
                  _Cell('History scans', bold: true),
                  _Cell('No barcode', bold: true),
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
            const Text('Guests\' barcode scans count in "Barcode scans" but not in "History scans".',
                style: TextStyle(color: Colors.black45, fontSize: 12)),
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
        decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('$value', style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w800)),
          Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
          if (sub != null) Text(sub!, style: const TextStyle(color: Colors.black54, fontSize: 12)),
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
            Text('${users.length} of ${all.length} users', style: const TextStyle(color: Colors.black54)),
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
                    '${u['scans'] ?? 0} history scans · ${u['label_scans'] ?? 0} no-barcode checks',
                  ].join('\n')),
                  isThreeLine: true,
                ),
              ),
          ]);
        },
      );
}

// ---------------- No barcode checks ----------------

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
      decoration: BoxDecoration(color: const Color(0xFFEFF4EC), borderRadius: BorderRadius.circular(10)),
      child: const Icon(Icons.image_not_supported_outlined, color: Colors.black26),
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

class _LabelScans extends StatelessWidget {
  const _LabelScans();

  @override
  Widget build(BuildContext context) => _Loader<List<Map<String, dynamic>>>(
        load: () async => (await _db.from('label_scans').select().order('created_at', ascending: false).limit(200))
            .map((e) => Map<String, dynamic>.from(e))
            .toList(),
        builder: (context, rows) => rows.isEmpty
            ? ListView(padding: const EdgeInsets.all(24), children: const [
                Text('No "No barcode" checks yet.', style: TextStyle(color: Colors.black54)),
              ])
            : ListView.builder(
                padding: const EdgeInsets.all(12),
                itemCount: rows.length,
                itemBuilder: (context, i) {
                  final r = rows[i];
                  final ingredients = (r['ingredients_text'] ?? '').toString();
                  return Card(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    child: ListTile(
                      leading: _Photo(r['product_photo'] ?? r['ingredients_photo']),
                      title: Text((r['product_name'] ?? 'Unnamed product').toString()),
                      subtitle: Text(
                        '${_date(r['created_at'])} · ${r['user_id'] == null ? 'guest' : 'signed in'}\n$ingredients',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      isThreeLine: true,
                      onTap: () => Navigator.of(context)
                          .push(MaterialPageRoute(builder: (_) => _LabelScanDetail(row: r))),
                    ),
                  );
                },
              ),
      );
}

class _LabelScanDetail extends StatelessWidget {
  final Map<String, dynamic> row;
  const _LabelScanDetail({required this.row});

  @override
  Widget build(BuildContext context) {
    final r = row;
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
    final photos = [
      ('Ingredients', r['ingredients_photo']),
      ('Nutrition facts', r['nutrition_photo']),
      ('Product', r['product_photo']),
    ].where((p) => (p.$2 ?? '').toString().isNotEmpty).toList();
    final nutrition = (r['nutrition'] as Map?)?.entries.map((e) => '${e.key}: ${e.value}').join('\n');
    return Scaffold(
      appBar: AppBar(title: Text((r['product_name'] ?? 'Unnamed product').toString())),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Text('${_date(r['created_at'])} · ${r['user_id'] ?? 'guest'}', style: const TextStyle(color: Colors.black54)),
        const SizedBox(height: 12),
        if (photos.isEmpty) const Text('No photos saved.', style: TextStyle(color: Colors.black45)),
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
        section('Ingredients (as checked)', r['ingredients_text']?.toString()),
        section('Contains', r['contains_text']?.toString()),
        section('Text read from the ingredients photo', r['ingredients_raw_text']?.toString()),
        section(
            'Nutrition values read (${r['nutrition_per_100g'] == true ? 'per 100 g' : 'per serving'}'
            '${r['serving_grams'] == null ? '' : ', serving ${r['serving_grams']} g'})',
            nutrition),
        section('Text read from the nutrition photo', r['nutrition_raw_text']?.toString()),
      ]),
    );
  }
}
