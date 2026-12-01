import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../color_palette.dart';
import '../expiry.dart';
import '../image_hash.dart';
import '../theme.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  final _client = Supabase.instance.client;
  late Future<List<Map<String, dynamic>>> _future;
  bool _analysing = false;
  String _progress = '';

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<Map<String, dynamic>>> _load() async {
    final rows = await _client
        .from('assets')
        .select(
            'id, title, file_path, phash, asset_type, status, created_at, color_tags, expires_at, brands(name)')
        .order('created_at', ascending: false);
    return List<Map<String, dynamic>>.from(rows);
  }

  void _refresh() {
    setState(() {
      _future = _load();
    });
  }

  // Counts how many rows fall under each key, e.g. {'TANAMERA': 3, 'Offspring': 2}
  Map<String, int> _count(
    List<Map<String, dynamic>> rows,
    String Function(Map<String, dynamic>) keyOf,
  ) {
    final result = <String, int>{};
    for (final r in rows) {
      final key = keyOf(r);
      result[key] = (result[key] ?? 0) + 1;
    }
    return result;
  }

  Widget _summaryTile(String label, int value, IconData icon) {
    return SizedBox(
      width: 150,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(icon),
              const SizedBox(height: 8),
              Text(
                '$value',
                style: Theme.of(context).textTheme.headlineMedium,
              ),
              Text(label),
            ],
          ),
        ),
      ),
    );
  }

  Widget _barSection(String title, Map<String, int> data, int total) {
    final entries = data.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: Theme.of(context).textTheme.titleMedium),
            const SizedBox(height: 12),
            if (entries.isEmpty) const Text('No data yet.'),
            for (final e in entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [Text(e.key), Text('${e.value}')],
                    ),
                    const SizedBox(height: 4),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: total == 0 ? 0 : e.value / total,
                        minHeight: 10,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<String> _tagsOf(Map<String, dynamic> row) =>
      ((row['color_tags'] as List?) ?? []).cast<String>();

  Color _swatch(String family) => Color(familySwatch[family] ?? 0xFF9E9E9E);

  // Bars showing how many analysed images contain each colour family.
  Widget _colourSection(List<Map<String, dynamic>> rows) {
    final counts = <String, int>{};
    for (final r in rows) {
      for (final tag in _tagsOf(r)) {
        counts[tag] = (counts[tag] ?? 0) + 1;
      }
    }
    final entries = counts.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final total = rows.length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Most used colours',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text(
              total == 0
                  ? 'No colour data yet. Upload an image, or open an asset '
                      'as admin and tap "Detect colours".'
                  : 'Share of the $total analysed images that contain each colour.',
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
            const SizedBox(height: 12),
            for (final e in entries)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    Container(
                      width: 18,
                      height: 18,
                      decoration: BoxDecoration(
                        color: _swatch(e.key),
                        shape: BoxShape.circle,
                        border: Border.all(color: AppColors.sand, width: 1.5),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(width: 64, child: Text(e.key)),
                    Expanded(
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(4),
                        child: LinearProgressIndicator(
                          value: total == 0 ? 0 : e.value / total,
                          minHeight: 10,
                          color: _swatch(e.key),
                          backgroundColor: AppColors.sand,
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 44,
                      child: Text(
                        '${(e.value / total * 100).round()}%',
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  // One stacked colour bar per brand, so brands can be compared at a glance.
  Widget _brandColourSection(List<Map<String, dynamic>> rows) {
    final brands = <String, Map<String, int>>{};
    for (final r in rows) {
      final brand = (r['brands'] as Map?)?['name'] as String? ?? 'No brand';
      final counts = brands.putIfAbsent(brand, () => <String, int>{});
      for (final tag in _tagsOf(r)) {
        counts[tag] = (counts[tag] ?? 0) + 1;
      }
    }
    final brandNames = brands.keys.toList()..sort();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Colour mix per brand',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            const Text(
              'Wider colour sections mean the colour appears in more assets.',
              style: TextStyle(color: Colors.grey, fontSize: 12),
            ),
            const SizedBox(height: 12),
            if (brandNames.isEmpty) const Text('No data yet.'),
            for (final brand in brandNames)
              Builder(
                builder: (context) {
                  final entries = brands[brand]!.entries.toList()
                    ..sort((a, b) => b.value.compareTo(a.value));
                  final top = entries
                      .take(3)
                      .map((e) => '${e.key} ${e.value}')
                      .join(', ');

                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          brand,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        const SizedBox(height: 6),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: SizedBox(
                            height: 20,
                            child: Row(
                              children: [
                                for (final e in entries)
                                  Expanded(
                                    flex: e.value,
                                    child: Container(color: _swatch(e.key)),
                                  ),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Top colours: $top',
                          style: const TextStyle(
                            color: Colors.grey,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
          ],
        ),
      ),
    );
  }

  // Creates fingerprints (and colour palettes) for images that have none yet.
  Future<void> _analyseAll(List<Map<String, dynamic>> todo) async {
    setState(() {
      _analysing = true;
      _progress = '0 / ${todo.length}';
    });

    var done = 0;
    var failed = 0;
    for (final r in todo) {
      try {
        final bytes = await _client.storage
            .from('assets')
            .download(r['file_path'] as String);
        final hash = await computeImageHash(bytes);
        final palette = await extractPalette(bytes);
        if (hash == null) {
          failed++;
        } else {
          await _client.from('assets').update({
            'phash': hash,
            if (palette != null) 'palette': palette.hexColors,
            if (palette != null) 'color_tags': palette.tags,
          }).eq('id', r['id']);
        }
      } catch (_) {
        failed++;
      }
      done++;
      if (mounted) setState(() => _progress = '$done / ${todo.length}');
    }

    if (!mounted) return;
    setState(() {
      _analysing = false;
      _future = _load();
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          failed == 0
              ? 'All images analysed.'
              : 'Done. $failed image(s) could not be analysed.',
        ),
      ),
    );
  }

  // Lists pairs of images in the vault that look alike.
  Widget _duplicateSection(List<Map<String, dynamic>> rows) {
    final images = rows.where((r) => r['asset_type'] == 'image').toList();
    final hashed = images
        .where((r) => ((r['phash'] as String?) ?? '').isNotEmpty)
        .toList();
    final todo = images
        .where((r) => ((r['phash'] as String?) ?? '').isEmpty)
        .toList();

    final pairs = <Map<String, dynamic>>[];
    for (var i = 0; i < hashed.length; i++) {
      for (var j = i + 1; j < hashed.length; j++) {
        final d = hashDistance(
          hashed[i]['phash'] as String,
          hashed[j]['phash'] as String,
        );
        if (d <= similarDistance) {
          pairs.add({
            'a': hashed[i]['title'],
            'b': hashed[j]['title'],
            'distance': d,
          });
        }
      }
    }
    pairs.sort(
      (a, b) => (a['distance'] as int).compareTo(b['distance'] as int),
    );

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.content_copy, color: AppColors.maroon),
                const SizedBox(width: 8),
                Text(
                  'Possible duplicates',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              '${hashed.length} images checked'
              '${todo.isEmpty ? '' : ', ${todo.length} not analysed yet'}.',
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
            const SizedBox(height: 8),
            if (pairs.isEmpty && hashed.isNotEmpty)
              const Text('No similar images found.'),
            for (final p in pairs.take(10))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.compare, color: AppColors.rose),
                title: Text(
                  '"${p['a']}" and "${p['b']}"',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${similarityPercent(p['distance'] as int)}% similar'
                  '${(p['distance'] as int) <= duplicateDistance ? ' - likely duplicate' : ''}',
                ),
              ),
            if (todo.isNotEmpty) ...[
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: _analysing ? null : () => _analyseAll(todo),
                icon: _analysing
                    ? const SizedBox(
                        height: 18,
                        width: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.search),
                label: Text(
                  _analysing
                      ? 'Analysing $_progress'
                      : 'Analyse ${todo.length} images',
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // Lists assets that have expired or will expire within 30 days.
  Widget _attentionSection(
    List<Map<String, dynamic>> expired,
    List<Map<String, dynamic>> soon,
  ) {
    final items = [...expired, ...soon];

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(
                  Icons.notifications_active_outlined,
                  color: AppColors.maroon,
                ),
                const SizedBox(width: 8),
                Text(
                  'Needs attention',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              items.isEmpty
                  ? 'Nothing has expired or expires in the next 30 days.'
                  : '${expired.length} expired, '
                      '${soon.length} expiring within 30 days.',
              style: const TextStyle(color: Colors.grey, fontSize: 12),
            ),
            const SizedBox(height: 8),
            for (final r in items)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(
                  r['title'] as String,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                subtitle: Text(
                  '${(r['brands'] as Map?)?['name'] ?? 'No brand'} - '
                  '${r['expires_at']}',
                ),
                trailing: ExpiryBadge(expiryOf(r['expires_at'] as String?)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _recentSection(List<Map<String, dynamic>> rows) {
    final recent = rows.take(5).toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Recent uploads',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (recent.isEmpty) const Text('No data yet.'),
            for (final r in recent)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text(r['title'] as String),
                subtitle: Text(
                  '${(r['brands'] as Map?)?['name'] ?? 'No brand'}  •  '
                  '${(r['created_at'] as String).substring(0, 10)}',
                ),
                trailing: Text(r['status'] as String),
              ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Dashboard'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: _refresh,
          ),
        ],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Could not load dashboard:\n${snapshot.error}'),
              ),
            );
          }

          final rows = snapshot.data ?? [];
          final total = rows.length;

          final byBrand = _count(
            rows,
            (r) => (r['brands'] as Map?)?['name'] as String? ?? 'No brand',
          );
          final byType = _count(
            rows,
            (r) => r['asset_type'] as String? ?? 'unknown',
          );
          final byStatus = _count(rows, (r) => r['status'] as String);
          final withColours =
              rows.where((r) => _tagsOf(r).isNotEmpty).toList();

          int byDate(Map<String, dynamic> a, Map<String, dynamic> b) =>
              (a['expires_at'] as String).compareTo(b['expires_at'] as String);

          final expired = rows
              .where((r) =>
                  expiryOf(r['expires_at'] as String?).state ==
                  ExpiryState.expired)
              .toList()
            ..sort(byDate);
          final soon = rows
              .where((r) =>
                  expiryOf(r['expires_at'] as String?).state ==
                  ExpiryState.soon)
              .toList()
            ..sort(byDate);

          return SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 700),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        _summaryTile('Total assets', total, Icons.folder),
                        _summaryTile(
                          'Draft',
                          byStatus['draft'] ?? 0,
                          Icons.edit_note,
                        ),
                        _summaryTile(
                          'Approved',
                          byStatus['approved'] ?? 0,
                          Icons.check_circle_outline,
                        ),
                        _summaryTile(
                          'Archived',
                          byStatus['archived'] ?? 0,
                          Icons.inventory_2_outlined,
                        ),
                        _summaryTile(
                          'With colours',
                          withColours.length,
                          Icons.palette_outlined,
                        ),
                        _summaryTile(
                          'Expiring soon',
                          soon.length,
                          Icons.schedule,
                        ),
                        _summaryTile(
                          'Expired',
                          expired.length,
                          Icons.event_busy,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    _attentionSection(expired, soon),
                    _duplicateSection(rows),
                    _barSection('Assets per brand', byBrand, total),
                    _barSection('Assets per type', byType, total),
                    _barSection('Assets per status', byStatus, total),
                    _colourSection(withColours),
                    _brandColourSection(withColours),
                    _recentSection(rows),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}