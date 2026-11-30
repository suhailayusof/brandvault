import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../color_palette.dart';
import '../expiry.dart';
import '../theme.dart';
import 'asset_detail_screen.dart';
import 'dashboard_screen.dart';
import 'manage_screen.dart';
import 'upload_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _client = Supabase.instance.client;
  final _searchController = TextEditingController();
  Timer? _debounce;

  String _search = '';
  int? _brandId; // null = all brands
  String? _status; // null = any status
  String? _type; // null = any type
  String? _colour; // null = any colour
  String? _expiry; // null, 'soon' or 'expired'
  String _sort = 'newest'; // newest, oldest, az, za
  String _role = '';

  late Future<List<Map<String, dynamic>>> _brandsFuture;
  late Future<List<Map<String, dynamic>>> _assetsFuture;

  @override
  void initState() {
    super.initState();
    _brandsFuture = _fetchBrands();
    _assetsFuture = _fetchAssets();
    _loadRole();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------
  // Data
  // ---------------------------------------------------------------------

  Future<void> _loadRole() async {
    try {
      final profile = await _client
          .from('profiles')
          .select('role')
          .eq('id', _client.auth.currentUser!.id)
          .single();
      if (mounted) setState(() => _role = profile['role'] as String);
    } catch (_) {
      // The role badge is optional, so ignore errors here.
    }
  }

  Future<List<Map<String, dynamic>>> _fetchBrands() async {
    final rows = await _client.from('brands').select().order('name');
    return List<Map<String, dynamic>>.from(rows);
  }

  Future<List<Map<String, dynamic>>> _fetchAssets() async {
    var query = _client.from('assets').select(
        '*, brands(name), campaigns(name), profiles!created_by(full_name, email)');

    if (_search.isNotEmpty) query = query.ilike('title', '%$_search%');
    if (_brandId != null) query = query.eq('brand_id', _brandId!);
    if (_status != null) query = query.eq('status', _status!);
    if (_type != null) query = query.eq('asset_type', _type!);
    if (_colour != null) {
      query = query.contains('color_tags', [_colour!]);
    }
    if (_expiry == 'expired') {
      query = query.lt('expires_at', dateToIso(DateTime.now()));
    } else if (_expiry == 'soon') {
      final now = DateTime.now();
      query = query
          .gte('expires_at', dateToIso(now))
          .lte('expires_at', dateToIso(now.add(const Duration(days: 30))));
    }

    final column = (_sort == 'az' || _sort == 'za') ? 'title' : 'created_at';
    final ascending = _sort == 'oldest' || _sort == 'az';

    final rows = await query.order(column, ascending: ascending);
    final assets = List<Map<String, dynamic>>.from(rows);
    await _attachThumbnails(assets);
    return assets;
  }

  // Images are stored in a private bucket, so each thumbnail needs a
  // temporary link. If a link cannot be made, the card shows an icon instead.
  Future<void> _attachThumbnails(List<Map<String, dynamic>> assets) async {
    await Future.wait(
      assets.where((a) => a['asset_type'] == 'image').map((a) async {
        try {
          a['_thumb'] = await _client.storage
              .from('assets')
              .createSignedUrl(a['file_path'] as String, 3600);
        } catch (_) {
          a['_thumb'] = null;
        }
      }),
    );
  }

  void _reload() {
    setState(() {
      _assetsFuture = _fetchAssets();
    });
  }

  void _onSearchChanged(String value) {
    // Wait 400 ms after the last keystroke before searching.
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      _search = value.trim();
      _reload();
    });
  }

  // ---------------------------------------------------------------------
  // Navigation
  // ---------------------------------------------------------------------

  Future<void> _openDetail(Map<String, dynamic> asset) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => AssetDetailScreen(
          asset: asset,
          isAdmin: _role == 'admin',
        ),
      ),
    );
    if (mounted) _reload();
  }

  Future<void> _openUpload() async {
    final added = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const UploadScreen()),
    );
    if (added == true && mounted) _reload();
  }

  Future<void> _openManage() async {
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const ManageScreen()),
    );
    if (!mounted) return;
    setState(() {
      _brandId = null; // the selected brand may have been deleted
      _brandsFuture = _fetchBrands();
    });
    _reload();
  }

  // ---------------------------------------------------------------------
  // Small helpers
  // ---------------------------------------------------------------------

  Color _statusColor(String status) {
    switch (status) {
      case 'approved':
        return AppColors.approved;
      case 'draft':
        return AppColors.amber;
      default:
        return AppColors.archived;
    }
  }

  IconData _typeIcon(String? type) {
    switch (type) {
      case 'image':
        return Icons.image_outlined;
      case 'video':
        return Icons.videocam_outlined;
      default:
        return Icons.description_outlined;
    }
  }

  Widget _statusBadge(String status) {
    final color = _statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: color,
          fontSize: 12,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _typeTile(String? type) {
    return Container(
      color: AppColors.blush,
      alignment: Alignment.center,
      child: Icon(_typeIcon(type), size: 32, color: AppColors.maroon),
    );
  }

  Widget _thumbnail(Map<String, dynamic> asset) {
    final url = asset['_thumb'] as String?;
    final type = asset['asset_type'] as String?;

    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: 76,
        height: 76,
        child: url != null
            ? Image.network(
                url,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => _typeTile(type),
              )
            : _typeTile(type),
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Pieces of the screen
  // ---------------------------------------------------------------------

  Widget _searchHeader() {
    OutlineInputBorder none() => OutlineInputBorder(
          borderRadius: BorderRadius.circular(30),
          borderSide: BorderSide.none,
        );

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
      decoration: const BoxDecoration(
        color: AppColors.maroon,
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 800),
          child: TextField(
            controller: _searchController,
            onChanged: _onSearchChanged,
            decoration: InputDecoration(
              hintText: 'Search assets by title',
              prefixIcon: const Icon(Icons.search),
              border: none(),
              enabledBorder: none(),
              focusedBorder: none(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _typeAndSortRow() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          Expanded(
            child: DropdownButton<String?>(
              isExpanded: true,
              value: _type,
              hint: const Text('All types'),
              items: [
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('All types'),
                ),
                for (final t in ['image', 'video', 'document'])
                  DropdownMenuItem<String?>(value: t, child: Text(t)),
              ],
              onChanged: (v) {
                _type = v;
                _reload();
              },
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: DropdownButton<String>(
              isExpanded: true,
              value: _sort,
              items: const [
                DropdownMenuItem<String>(
                    value: 'newest', child: Text('Newest first')),
                DropdownMenuItem<String>(
                    value: 'oldest', child: Text('Oldest first')),
                DropdownMenuItem<String>(
                    value: 'az', child: Text('Title A-Z')),
                DropdownMenuItem<String>(
                    value: 'za', child: Text('Title Z-A')),
              ],
              onChanged: (v) {
                _sort = v ?? 'newest';
                _reload();
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _brandChips() {
    return SizedBox(
      height: 48,
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _brandsFuture,
        builder: (context, snapshot) {
          final brands = snapshot.data ?? [];
          return ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: ChoiceChip(
                  label: const Text('All brands'),
                  selected: _brandId == null,
                  onSelected: (_) {
                    _brandId = null;
                    _reload();
                  },
                ),
              ),
              for (final b in brands)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(b['name'] as String),
                    selected: _brandId == b['id'],
                    onSelected: (_) {
                      _brandId = b['id'] as int;
                      _reload();
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _statusChips() {
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          for (final s in <String?>[null, 'draft', 'approved', 'archived'])
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(s ?? 'Any status'),
                selected: _status == s,
                onSelected: (_) {
                  _status = s;
                  _reload();
                },
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(left: 4, right: 12),
            child: Center(
              child: Container(width: 1, height: 24, color: AppColors.sand),
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              avatar: const Icon(Icons.schedule, size: 16),
              label: const Text('Expiring soon'),
              selected: _expiry == 'soon',
              onSelected: (selected) {
                _expiry = selected ? 'soon' : null;
                _reload();
              },
            ),
          ),
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              avatar: const Icon(Icons.event_busy, size: 16),
              label: const Text('Expired'),
              selected: _expiry == 'expired',
              onSelected: (selected) {
                _expiry = selected ? 'expired' : null;
                _reload();
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _colourFilter() {
    return SizedBox(
      height: 52,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 10),
            child: Center(
              child: ChoiceChip(
                label: const Text('Any colour'),
                selected: _colour == null,
                onSelected: (_) {
                  _colour = null;
                  _reload();
                },
              ),
            ),
          ),
          for (final family in colourFamilies)
            Padding(
              padding: const EdgeInsets.only(right: 10),
              child: Center(
                child: Tooltip(
                  message: family,
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () {
                      _colour = (_colour == family) ? null : family;
                      _reload();
                    },
                    child: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: Color(familySwatch[family]!),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: _colour == family
                              ? AppColors.maroon
                              : AppColors.sand,
                          width: _colour == family ? 3 : 1.5,
                        ),
                      ),
                      child: _colour == family
                          ? Icon(
                              Icons.check,
                              size: 18,
                              color: (family == 'white' || family == 'yellow')
                                  ? Colors.black87
                                  : Colors.white,
                            )
                          : null,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _assetCard(Map<String, dynamic> a) {
    final textTheme = Theme.of(context).textTheme;
    final brand = (a['brands'] as Map?)?['name'] as String? ?? 'No brand';
    final campaign = (a['campaigns'] as Map?)?['name'] as String?;
    final status = a['status'] as String;
    final type = a['asset_type'] as String?;
    final keywords = ((a['keywords'] as List?) ?? []).join(', ');
    final line1 = [brand, if (campaign != null) campaign].join('  •  ');
    final palette = ((a['palette'] as List?) ?? []).cast<String>();
    final expiry = expiryOf(a['expires_at'] as String?);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _openDetail(a),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(
            children: [
              _thumbnail(a),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      a['title'] as String,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      line1,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: textTheme.bodySmall?.copyWith(
                        color: Colors.black54,
                      ),
                    ),
                    if (keywords.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          keywords,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: textTheme.bodySmall?.copyWith(
                            color: AppColors.rose,
                          ),
                        ),
                      ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        _statusBadge(status),
                        const SizedBox(width: 8),
                        Text(
                          type ?? '',
                          style: textTheme.bodySmall?.copyWith(
                            color: Colors.black54,
                          ),
                        ),
                      ],
                    ),
                    if (expiry.state == ExpiryState.soon ||
                        expiry.state == ExpiryState.expired)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: ExpiryBadge(expiry),
                        ),
                      ),
                    if (palette.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Row(
                          children: [
                            for (final hex in palette)
                              Container(
                                width: 14,
                                height: 14,
                                margin: const EdgeInsets.only(right: 5),
                                decoration: BoxDecoration(
                                  color: hexToColor(hex),
                                  shape: BoxShape.circle,
                                  border: Border.all(color: AppColors.sand),
                                ),
                              ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right, color: Colors.black38),
            ],
          ),
        ),
      ),
    );
  }

  Widget _assetList() {
    return FutureBuilder<List<Map<String, dynamic>>>(
      future: _assetsFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Center(child: CircularProgressIndicator());
        }
        if (snapshot.hasError) {
          return Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text('Could not load assets:\n${snapshot.error}'),
            ),
          );
        }

        final assets = snapshot.data ?? [];
        if (assets.isEmpty) {
          return const Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.search_off, size: 48, color: Colors.black38),
                SizedBox(height: 8),
                Text('No assets found.'),
              ],
            ),
          );
        }

        return ListView.builder(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 88),
          itemCount: assets.length,
          itemBuilder: (context, index) => _assetCard(assets[index]),
        );
      },
    );
  }

  // ---------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('BrandVault'),
        actions: [
          if (_role.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(right: 4),
              child: Chip(
                label: Text(_role),
                visualDensity: VisualDensity.compact,
              ),
            ),
          if (_role == 'admin')
            IconButton(
              icon: const Icon(Icons.bar_chart),
              tooltip: 'Dashboard',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const DashboardScreen()),
              ),
            ),
          if (_role == 'admin')
            IconButton(
              icon: const Icon(Icons.category_outlined),
              tooltip: 'Brands & campaigns',
              onPressed: _openManage,
            ),
          IconButton(
            icon: const Icon(Icons.logout),
            tooltip: 'Log out',
            onPressed: () => _client.auth.signOut(),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _openUpload,
        icon: const Icon(Icons.upload_file),
        label: const Text('Upload'),
      ),
      body: Column(
        children: [
          _searchHeader(),
          Expanded(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 800),
                child: Column(
                  children: [
                    const SizedBox(height: 8),
                    _typeAndSortRow(),
                    _brandChips(),
                    _colourFilter(),
                    _statusChips(),
                    const Divider(height: 1),
                    Expanded(child: _assetList()),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}