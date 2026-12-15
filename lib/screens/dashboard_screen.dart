import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app_shell.dart';
import '../color_palette.dart';
import '../expiry.dart';
import '../image_hash.dart';
import '../theme.dart';
import 'calendar_screen.dart';
import 'creative_requests_screen.dart';
import 'manage_screen.dart';
import 'upload_screen.dart';

class DashboardScreen extends StatefulWidget {
  // Passed in from the library screen so the sidebar can show who is logged in.
  final String name;
  final String role;

  const DashboardScreen({super.key, this.name = '', this.role = ''});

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

  // ---------------------------------------------------------------------
  // Data
  // ---------------------------------------------------------------------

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

  List<String> _tagsOf(Map<String, dynamic> row) =>
      ((row['color_tags'] as List?) ?? []).cast<String>();

  Color _swatch(String family) => Color(familySwatch[family] ?? 0xFF9E9E9E);

  // ---------------------------------------------------------------------
  // Navigation
  // ---------------------------------------------------------------------

  Future<void> _openUpload() async {
    final added = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const UploadScreen()),
    );
    if (added == true && mounted) _refresh();
  }

  Future<void> _logout() async {
    await _client.auth.signOut();
    // Close this page so the login screen can show.
    if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
  }

  // ---------------------------------------------------------------------
  // Small building blocks
  // ---------------------------------------------------------------------

  TextStyle get _sub => GoogleFonts.poppins(fontSize: 13, color: AppColors.muted);

  // A white rounded card with padding, used by every section.
  Widget _card(Widget child) {
    return SoftCard(child: child);
  }

  Widget _header() {
    final h = DateTime.now().hour;
    final hello =
        h < 12 ? 'Good morning' : (h < 18 ? 'Good afternoon' : 'Good evening');
    final first = widget.name.trim().split(' ').first;

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                first.isEmpty ? '$hello!' : '$hello, $first!',
                style: GoogleFonts.playfairDisplay(
                  fontSize: 32,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                "Here's an overview of your brand assets.",
                style: GoogleFonts.poppins(fontSize: 15, color: AppColors.muted),
              ),
              const SizedBox(height: 12),
              Container(
                width: 56,
                height: 4,
                decoration: BoxDecoration(
                  gradient: AppStyle.brandGradient,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
        IconButton(
          icon: const Icon(Icons.refresh),
          tooltip: 'Refresh',
          onPressed: _refresh,
          style: IconButton.styleFrom(
            backgroundColor: AppColors.surface,
            foregroundColor: AppColors.accent,
            side: BorderSide(color: AppColors.sand),
            fixedSize: const Size(46, 46),
          ),
        ),
      ],
    );
  }

  // One number card at the top (icon in a soft circle, number, label).
  Widget _statTile(
    double width,
    String label,
    int value,
    IconData icon, {
    Color? color,
    Color? background,
    bool compact = false,
  }) {
    final circle = compact ? 38.0 : 48.0;
    final iconColor = color ?? AppColors.accent;
    final circleColor = background ?? AppColors.blush;

    return SizedBox(
      width: width,
      child: SoftCard(
        hoverLift: true,
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 12 : 16,
          vertical: 16,
        ),
        child: Row(
          children: [
            Container(
              width: circle,
              height: circle,
              decoration: BoxDecoration(color: circleColor, shape: BoxShape.circle),
              child: Icon(icon, color: iconColor, size: compact ? 20 : 24),
            ),
            SizedBox(width: compact ? 10 : 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // The number counts up from zero when the page opens.
                  TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0, end: value.toDouble()),
                    duration: const Duration(milliseconds: 900),
                    curve: Curves.easeOutCubic,
                    builder: (context, v, _) => Text(
                      '${v.round()}',
                      style: GoogleFonts.poppins(
                        fontSize: 26,
                        fontWeight: FontWeight.w600,
                        color: AppColors.ink,
                        height: 1.1,
                      ),
                    ),
                  ),
                  Text(label, style: _sub),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Sections
  // ---------------------------------------------------------------------

  // Lists assets that have expired or will expire within 30 days.
  Widget _attentionSection(
    List<Map<String, dynamic>> expired,
    List<Map<String, dynamic>> soon,
  ) {
    final items = [...expired, ...soon];

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: AppColors.blush.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.blush),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.notifications_none,
                color: AppColors.accent,
                size: 30,
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Needs attention',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    Text(
                      items.isEmpty
                          ? 'Nothing has expired or expires in the next 30 days.'
                          : '${expired.length} expired, '
                              '${soon.length} expiring within 30 days.',
                      style: _sub,
                    ),
                  ],
                ),
              ),
            ],
          ),
          for (final r in items)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r['title'] as String,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: AppColors.ink,
                          ),
                        ),
                        Text(
                          '${(r['brands'] as Map?)?['name'] ?? 'No brand'}  •  '
                          '${r['expires_at']}',
                          style: _sub.copyWith(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  ExpiryBadge(expiryOf(r['expires_at'] as String?)),
                ],
              ),
            ),
        ],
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

  Widget _reviewImage(String path, String title) {
    return SizedBox(
      width: 120,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _SignedThumb(path: path, size: 120),
          const SizedBox(height: 6),
          Text(
            title,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12),
          ),
        ],
      ),
    );
  }

  // Shows the two similar images side by side.
  void _reviewPair(Map<String, dynamic> p) {
    final d = p['distance'] as int;

    showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Review possible duplicate'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${similarityPercent(d)}% similar'
                '${d <= duplicateDistance ? ' • likely duplicate' : ''}',
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  _reviewImage(p['aPath'] as String, '${p['a']}'),
                  _reviewImage(p['bPath'] as String, '${p['b']}'),
                ],
              ),
              const SizedBox(height: 12),
              const Text(
                'If these are the same image, open the one you do not need '
                'from the Library and delete it.',
                style: TextStyle(color: Colors.grey, fontSize: 12),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  Widget _pairRow(Map<String, dynamic> p) {
    final d = p['distance'] as int;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        children: [
          _SignedThumb(path: p['aPath'] as String, size: 52),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '"${p['a']}" and "${p['b']}"',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: AppColors.ink,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '${similarityPercent(d)}% similar'
                  '${d <= duplicateDistance ? ' • likely duplicate' : ''}',
                  style: _sub.copyWith(fontSize: 12),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          // The theme gives buttons an infinite minimum width,
          // so it is overridden when the button sits inside a Row.
          OutlinedButton(
            onPressed: () => _reviewPair(p),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 18),
              shape: const StadiumBorder(),
            ),
            child: const Text('Review'),
          ),
        ],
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
            'aPath': hashed[i]['file_path'],
            'bPath': hashed[j]['file_path'],
            'distance': d,
          });
        }
      }
    }
    pairs.sort(
      (a, b) => (a['distance'] as int).compareTo(b['distance'] as int),
    );

    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.content_copy_outlined, color: AppColors.accent),
              const SizedBox(width: 10),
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
            style: _sub,
          ),
          const SizedBox(height: 8),
          if (pairs.isEmpty && hashed.isNotEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 8),
              child: Text('No similar images found.'),
            ),
          for (final p in pairs.take(10)) _pairRow(p),
          if (todo.isNotEmpty) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: _analysing ? null : () => _analyseAll(todo),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 46)),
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
    );
  }

  Widget _barSection(String title, Map<String, int> data, int total) {
    final entries = data.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    return _card(
      Column(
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
                  _Bar(
                    value: total == 0 ? 0 : e.value / total,
                    color: AppColors.accent,
                    background: AppColors.blush,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }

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

    return _card(
      Column(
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
            style: _sub.copyWith(fontSize: 12),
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
                    child: _Bar(
                      value: total == 0 ? 0 : e.value / total,
                      color: _swatch(e.key),
                      background: AppColors.sand,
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

    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Colour mix per brand',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          Text(
            'Wider colour sections mean the colour appears in more assets.',
            style: _sub.copyWith(fontSize: 12),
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
                        style: _sub.copyWith(fontSize: 12),
                      ),
                    ],
                  ),
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _recentSection(List<Map<String, dynamic>> rows) {
    final recent = rows.take(5).toList();

    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Recent uploads',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 8),
          if (recent.isEmpty) const Text('No data yet.'),
          for (final r in recent)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          r['title'] as String,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.poppins(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: AppColors.ink,
                          ),
                        ),
                        Text(
                          '${(r['brands'] as Map?)?['name'] ?? 'No brand'}  •  '
                          '${(r['created_at'] as String).substring(0, 10)}',
                          style: _sub.copyWith(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 12),
                  Text(r['status'] as String, style: _sub),
                ],
              ),
            ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return AppShell(
      items: const [
        NavItem(Icons.photo_library_outlined, 'Library'),
        NavItem(Icons.bar_chart, 'Dashboard'),
        NavItem(Icons.category_outlined, 'Brands & campaigns'),
        NavItem(Icons.brush_outlined, 'Creative requests'),
        NavItem(Icons.calendar_month_outlined, 'Content calendar'),
      ],
      selected: 1,
      onSelect: (i) {
        if (i == 0) {
          Navigator.pop(context); // back to the library
        } else if (i == 2) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) =>
                  ManageScreen(name: widget.name, role: widget.role),
            ),
          );
        } else if (i == 3) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => CreativeRequestsScreen(
                  name: widget.name, role: widget.role),
            ),
          );
        } else if (i == 4) {
          Navigator.push(
            context,
            MaterialPageRoute(
              builder: (_) => ContentCalendarScreen(
                  name: widget.name, role: widget.role),
            ),
          );
        }
      },
      name: widget.name,
      role: widget.role,
      onUpload: _openUpload,
      onLogout: _logout,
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
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1100),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final w = constraints.maxWidth;
                    final cols = w >= 900 ? 4 : (w >= 560 ? 3 : 2);
                    const gap = 14.0;
                    final tileW = (w - gap * (cols - 1)) / cols;
                    final compact = w < 560;
                    final halfW = w >= 800 ? (w - 16) / 2 : w;

                    // Counts the tiles so they can fade in one after another.
                    var tileNo = 0;

                    Widget stat(
                      String label,
                      int value,
                      IconData icon, {
                      Color? color,
                      Color? background,
                    }) {
                      return FadeSlideIn(
                        delay: 60 * (tileNo++),
                        child: _statTile(
                          tileW,
                          label,
                          value,
                          icon,
                          color: color,
                          background: background,
                          compact: compact,
                        ),
                      );
                    }

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FadeSlideIn(child: _header()),
                        const SizedBox(height: 20),
                        Wrap(
                          spacing: gap,
                          runSpacing: gap,
                          children: [
                            stat('Total assets', total, Icons.folder_outlined),
                            stat('Draft', byStatus['draft'] ?? 0,
                                Icons.edit_outlined),
                            stat(
                              'Approved',
                              byStatus['approved'] ?? 0,
                              Icons.check_circle_outline,
                              color: AppColors.approved,
                              background: AppColors.approvedTint,
                            ),
                            stat('Archived', byStatus['archived'] ?? 0,
                                Icons.inventory_2_outlined),
                            stat('With colours', withColours.length,
                                Icons.palette_outlined),
                            stat('Expiring soon', soon.length, Icons.schedule),
                            stat('Expired', expired.length,
                                Icons.event_busy_outlined),
                          ],
                        ),
                        const SizedBox(height: 20),
                        FadeSlideIn(
                          delay: 420,
                          child: _attentionSection(expired, soon),
                        ),
                        const SizedBox(height: 16),
                        FadeSlideIn(delay: 480, child: _duplicateSection(rows)),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 16,
                          runSpacing: 16,
                          children: [
                            SizedBox(
                              width: halfW,
                              child: _barSection(
                                  'Assets per brand', byBrand, total),
                            ),
                            SizedBox(
                              width: halfW,
                              child: _barSection(
                                  'Assets per type', byType, total),
                            ),
                            SizedBox(
                              width: halfW,
                              child: _barSection(
                                  'Assets per status', byStatus, total),
                            ),
                            SizedBox(
                              width: halfW,
                              child: _colourSection(withColours),
                            ),
                            SizedBox(
                              width: halfW,
                              child: _brandColourSection(withColours),
                            ),
                            SizedBox(
                              width: halfW,
                              child: _recentSection(rows),
                            ),
                          ],
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

/// A small square picture of a stored image. The storage bucket is private,
/// so it asks for a temporary link once and shows an icon while waiting
/// (or if the file cannot be loaded).
class _SignedThumb extends StatefulWidget {
  final String path;
  final double size;

  const _SignedThumb({required this.path, this.size = 52});

  @override
  State<_SignedThumb> createState() => _SignedThumbState();
}

class _SignedThumbState extends State<_SignedThumb> {
  late final Future<String> _url = Supabase.instance.client.storage
      .from('assets')
      .createSignedUrl(widget.path, 3600);

  Widget _placeholder() {
    return Container(
      color: AppColors.blush,
      alignment: Alignment.center,
      child: Icon(Icons.image_outlined, color: AppColors.accent),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(10),
      child: SizedBox(
        width: widget.size,
        height: widget.size,
        child: FutureBuilder<String>(
          future: _url,
          builder: (context, snapshot) {
            if (!snapshot.hasData) return _placeholder();
            return Image.network(
              snapshot.data!,
              fit: BoxFit.cover,
              errorBuilder: (context, error, stackTrace) => _placeholder(),
            );
          },
        ),
      ),
    );
  }
}

/// A rounded progress bar that grows from empty to its value when it appears.
class _Bar extends StatelessWidget {
  final double value; // 0.0 to 1.0
  final Color color;
  final Color background;

  const _Bar({
    required this.value,
    required this.color,
    required this.background,
  });

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(6),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: value.clamp(0.0, 1.0)),
        duration: const Duration(milliseconds: 900),
        curve: Curves.easeOutCubic,
        builder: (context, v, _) => LinearProgressIndicator(
          value: v,
          minHeight: 10,
          color: color,
          backgroundColor: background,
        ),
      ),
    );
  }
}