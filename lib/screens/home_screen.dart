import 'dart:async';

import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app_shell.dart';
import '../color_palette.dart';
import '../colour_match.dart';
import '../expiry.dart';
import '../theme.dart';
import 'asset_detail_screen.dart';
import 'calendar_screen.dart';
import 'creative_requests_screen.dart';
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
  final _hexController = TextEditingController(); // colour code typed in the filter
  Timer? _debounce;

  String _search = '';
  int? _brandId; // null = all brands
  String? _status; // null = any status
  String? _type; // null = any type
  String? _colourHex; // null = any colour, else an exact code like #C4DEE6
  String? _expiry; // null, 'soon' or 'expired'
  String _sort = 'newest'; // newest, oldest, az, za
  String _role = '';
  String _name = '';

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
    _hexController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------
  // Data
  // ---------------------------------------------------------------------

  Future<void> _loadRole() async {
    try {
      final profile = await _client
          .from('profiles')
          .select('role, full_name')
          .eq('id', _client.auth.currentUser!.id)
          .single();
      if (mounted) {
        setState(() {
          _role = profile['role'] as String;
          _name = (profile['full_name'] as String?) ?? '';
        });
      }
    } catch (_) {
      // The role badge and name are optional, so ignore errors here.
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
    var assets = List<Map<String, dynamic>>.from(rows);

    // Exact-colour filter: keep assets that have a similar shade anywhere
    // in their palette. This needs colour maths, so it runs here and not
    // in the database query.
    final wanted = _colourHex;
    if (wanted != null) {
      assets = assets.where((a) {
        final palette = ((a['palette'] as List?) ?? []).cast<String>();
        return paletteMatches(palette, wanted);
      }).toList();
    }

    await _attachThumbnails(assets);
    return assets;
  }

  // Every colour used across the whole library (not just the filtered
  // results), with near-identical shades merged. Feeds the colour picker.
  Future<List<String>> _fetchLibraryColours() async {
    final rows = await _client.from('assets').select('palette');
    final all = <String>[];
    for (final r in rows) {
      all.addAll(((r['palette'] as List?) ?? []).cast<String>());
    }
    return clusterColours(all);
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
          name: _name,
          role: _role,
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

  Future<void> _openDashboard() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => DashboardScreen(name: _name, role: _role),
      ),
    );
    // Brands may have changed while away, so refresh them.
    if (!mounted) return;
    setState(() {
      _brandId = null;
      _brandsFuture = _fetchBrands();
    });
    _reload();
  }

  Future<void> _openManage() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ManageScreen(name: _name, role: _role),
      ),
    );
    if (!mounted) return;
    setState(() {
      _brandId = null; // the selected brand may have been deleted
      _brandsFuture = _fetchBrands();
    });
    _reload();
  }

  // Open to every signed-in user, not just admins.
  Future<void> _openCreative() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => CreativeRequestsScreen(name: _name, role: _role),
      ),
    );
    if (mounted) _reload();
  }

  // Open to every signed-in user, not just admins.
  Future<void> _openCalendar() async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ContentCalendarScreen(name: _name, role: _role),
      ),
    );
    if (mounted) _reload();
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
    final label =
        status.isEmpty ? status : status[0].toUpperCase() + status.substring(1);
    return Container(
      padding: const EdgeInsets.fromLTRB(9, 4, 11, 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  // Shown when an asset has no picture (videos, documents, missing images).
  Widget _typeTile(String? type) {
    return Container(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: [AppColors.blushLight, AppColors.blush],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      alignment: Alignment.center,
      child: Container(
        width: 72,
        height: 72,
        decoration: BoxDecoration(
          color: AppColors.surface.withValues(alpha: 0.7),
          shape: BoxShape.circle,
        ),
        child: Icon(_typeIcon(type), size: 34, color: AppColors.accent),
      ),
    );
  }

  // Fills the whole top part of an asset card.
  Widget _thumbnail(Map<String, dynamic> asset) {
    final url = asset['_thumb'] as String?;
    final type = asset['asset_type'] as String?;
    if (url == null) return _typeTile(type);
    return Image.network(
      url,
      fit: BoxFit.cover,
      errorBuilder: (context, error, stackTrace) => _typeTile(type),
    );
  }

  // Number shown on the filter button (how many filters are switched on).
  int get _activeFilters =>
      [_type, _status, _colourHex, _expiry].where((e) => e != null).length +
      (_sort != 'newest' ? 1 : 0);

  // One style of chip used everywhere, so they all match.
  Widget _chip(
    String label,
    bool selected,
    VoidCallback onTap, {
    IconData? icon,
  }) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        avatar: icon == null
            ? null
            : Icon(
                icon,
                size: 16,
                color: selected ? Colors.white : AppColors.maroon,
              ),
        selected: selected,
        showCheckmark: false,
        elevation: 0,
        pressElevation: 0,
        shape: const StadiumBorder(),
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        selectedColor: AppColors.maroon,
        backgroundColor: AppColors.surface,
        side: BorderSide(color: selected ? AppColors.accent : AppColors.sand),
        labelStyle: GoogleFonts.poppins(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: selected ? Colors.white : AppColors.ink,
        ),
        onSelected: (_) => onTap(),
      ),
    );
  }

  Widget _sheetSection(String title, List<Widget> children) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleSmall),
          const SizedBox(height: 10),
          Wrap(runSpacing: 8, children: children),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Filters bottom sheet
  // ---------------------------------------------------------------------

  Future<void> _openFilters() {
    // Looked up every time the sheet opens, so new uploads show up.
    final coloursFuture = _fetchLibraryColours();

    return showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: AppColors.surface,
      constraints: const BoxConstraints(maxWidth: 600),
      builder: (_) => StatefulBuilder(
        builder: (sheetContext, setSheet) {
          // Changes a filter, redraws the sheet, and reloads the assets.
          void apply(VoidCallback change) {
            change();
            setSheet(() {});
            _reload();
          }

          return SafeArea(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                20,
                0,
                20,
                20 + MediaQuery.of(sheetContext).viewInsets.bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        'Filters',
                        style: Theme.of(sheetContext).textTheme.titleLarge,
                      ),
                      const Spacer(),
                      TextButton(
                        onPressed: () => apply(() {
                          _type = null;
                          _status = null;
                          _colourHex = null;
                          _hexController.clear();
                          _expiry = null;
                          _sort = 'newest';
                        }),
                        child: const Text('Reset'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  _sheetSection('Type', [
                    for (final t in <String?>[
                      null,
                      'image',
                      'video',
                      'document',
                    ])
                      _chip(
                        t ?? 'All',
                        _type == t,
                        () => apply(() => _type = t),
                      ),
                  ]),
                  _sheetSection('Status', [
                    for (final s in <String?>[
                      null,
                      'draft',
                      'approved',
                      'archived',
                    ])
                      _chip(
                        s ?? 'Any',
                        _status == s,
                        () => apply(() => _status = s),
                      ),
                  ]),
                  _sheetSection('Expiry', [
                    _chip(
                      'Expiring soon',
                      _expiry == 'soon',
                      () => apply(
                          () => _expiry = _expiry == 'soon' ? null : 'soon'),
                      icon: Icons.schedule,
                    ),
                    _chip(
                      'Expired',
                      _expiry == 'expired',
                      () => apply(() =>
                          _expiry = _expiry == 'expired' ? null : 'expired'),
                      icon: Icons.event_busy,
                    ),
                  ]),
                  _sheetSection('Sort by', [
                    _chip('Newest', _sort == 'newest',
                        () => apply(() => _sort = 'newest')),
                    _chip('Oldest', _sort == 'oldest',
                        () => apply(() => _sort = 'oldest')),
                    _chip('A-Z', _sort == 'az',
                        () => apply(() => _sort = 'az')),
                    _chip('Z-A', _sort == 'za',
                        () => apply(() => _sort = 'za')),
                  ]),
                  _colourFilterSection(sheetContext, coloursFuture, apply),
                  FilledButton(
                    onPressed: () => Navigator.pop(sheetContext),
                    child: const Text('Done'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  // One round colour swatch in the colour filter.
  Widget _colourDot(String hex, bool selected, VoidCallback onTap) {
    final color = hexToColor(hex);

    return Tooltip(
      message: hex,
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: color,
            shape: BoxShape.circle,
            border: Border.all(
              color: selected ? AppColors.accent : AppColors.sand,
              width: selected ? 3 : 1.5,
            ),
          ),
          child: selected
              ? Icon(
                  Icons.check,
                  size: 18,
                  // Dark tick on light colours, white tick on dark ones.
                  color: color.computeLuminance() > 0.6
                      ? Colors.black87
                      : Colors.white,
                )
              : null,
        ),
      ),
    );
  }

  // The "Colour" part of the filters sheet: swatches of the colours that
  // really exist in the library, plus a box to type any colour code.
  Widget _colourFilterSection(
    BuildContext sheetContext,
    Future<List<String>> coloursFuture,
    void Function(VoidCallback change) apply,
  ) {
    final textTheme = Theme.of(sheetContext).textTheme;

    void pick(String hex) {
      apply(() {
        if (_colourHex == hex) {
          _colourHex = null; // tapping the chosen colour again clears it
          _hexController.clear();
        } else {
          _colourHex = hex;
          _hexController.text = hex;
        }
      });
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Colour', style: textTheme.titleSmall),
          const SizedBox(height: 2),
          Text(
            'Shows assets that have a similar shade in their palette.',
            style: textTheme.bodySmall?.copyWith(color: AppColors.muted),
          ),
          const SizedBox(height: 12),
          FutureBuilder<List<String>>(
            future: coloursFuture,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const SizedBox(
                  height: 34,
                  width: 34,
                  child: Padding(
                    padding: EdgeInsets.all(6),
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                );
              }
              if (snapshot.hasError) {
                return Text(
                  'Could not load the library colours.',
                  style: textTheme.bodySmall,
                );
              }

              final colours = snapshot.data ?? [];
              if (colours.isEmpty) {
                return Text(
                  'No colours detected yet. Upload an image, or open an '
                  'asset as admin and tap "Detect colours".',
                  style: textTheme.bodySmall?.copyWith(color: AppColors.muted),
                );
              }

              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final hex in colours)
                    _colourDot(hex, _colourHex == hex, () => pick(hex)),
                ],
              );
            },
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _hexController,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: 'Or type a colour code',
              hintText: '#C4DEE6',
              helperText: '6 characters, with or without the #',
              prefixIcon: _colourHex == null
                  ? const Icon(Icons.palette_outlined)
                  : Padding(
                      padding: const EdgeInsets.all(14),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: hexToColor(_colourHex!),
                          shape: BoxShape.circle,
                          border: Border.all(color: AppColors.sand),
                        ),
                      ),
                    ),
              suffixIcon: _colourHex == null
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      tooltip: 'Clear colour',
                      onPressed: () => apply(() {
                        _colourHex = null;
                        _hexController.clear();
                      }),
                    ),
            ),
            onChanged: (value) {
              final hex = normaliseHex(value);
              if (hex != null) {
                if (hex != _colourHex) apply(() => _colourHex = hex);
              } else if (_colourHex != null) {
                // The text is no longer a full colour code, so stop filtering.
                apply(() => _colourHex = null);
              }
            },
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------
  // Pieces of the screen
  // ---------------------------------------------------------------------

  Widget _greeting() {
    final h = DateTime.now().hour;
    final hello =
        h < 12 ? 'Good morning' : (h < 18 ? 'Good afternoon' : 'Good evening');
    final first = _name.trim().split(' ').first;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            first.isEmpty ? hello : '$hello, $first',
            style: GoogleFonts.playfairDisplay(
              fontSize: MediaQuery.of(context).size.width < 600 ? 28 : 36,
              height: 1.2,
              fontWeight: FontWeight.w600,
              color: AppColors.ink,
            ),
          ),
          Text(
            "Let's find your assets.",
            style: Theme.of(context)
                .textTheme
                .bodyLarge
                ?.copyWith(color: AppColors.muted),
          ),
        ],
      ),
    );
  }

  Widget _searchHeader() {
    OutlineInputBorder pill() => OutlineInputBorder(
          borderRadius: BorderRadius.circular(30),
          borderSide: BorderSide(color: AppColors.sand),
        );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Row(
        children: [
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(30),
                boxShadow: AppStyle.softShadow,
              ),
              child: TextField(
                controller: _searchController,
                onChanged: _onSearchChanged,
                decoration: InputDecoration(
                  hintText: 'Search assets by title',
                  prefixIcon: const Icon(Icons.search),
                  border: pill(),
                  enabledBorder: pill(),
                  focusedBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(30),
                    borderSide:
                        BorderSide(color: AppColors.accent, width: 1.8),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Badge(
            isLabelVisible: _activeFilters > 0,
            label: Text('$_activeFilters'),
            backgroundColor: AppColors.amber,
            child: IconButton(
              onPressed: _openFilters,
              icon: const Icon(Icons.tune),
              style: IconButton.styleFrom(
                backgroundColor: AppColors.surface,
                foregroundColor: AppColors.accent,
                side: BorderSide(color: AppColors.sand),
                fixedSize: const Size(52, 52),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _brandChips() {
    return SizedBox(
      height: 52,
      child: FutureBuilder<List<Map<String, dynamic>>>(
        future: _brandsFuture,
        builder: (context, snapshot) {
          final brands = snapshot.data ?? [];
          return ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [
              Center(
                child: _chip('All brands', _brandId == null, () {
                  _brandId = null;
                  _reload();
                }),
              ),
              for (final b in brands)
                Center(
                  child: _chip(b['name'] as String, _brandId == b['id'], () {
                    _brandId = b['id'] as int;
                    _reload();
                  }),
                ),
            ],
          );
        },
      ),
    );
  }

  Widget _assetCard(Map<String, dynamic> a) {
    final textTheme = Theme.of(context).textTheme;
    // On phones the cards are narrower, so they use tighter spacing.
    final compact = MediaQuery.of(context).size.width < 600;
    final brand = (a['brands'] as Map?)?['name'] as String? ?? 'No brand';
    final status = a['status'] as String;
    final palette = ((a['palette'] as List?) ?? []).cast<String>();
    final expiry = expiryOf(a['expires_at'] as String?);
    final showExpiry =
        expiry.state == ExpiryState.soon || expiry.state == ExpiryState.expired;

    return _HoverLift(
      child: InkWell(
        onTap: () => _openDetail(a),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _thumbnail(a),
                  Positioned(
                    top: 8,
                    left: 8,
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: BorderRadius.circular(20),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x1A000000),
                            blurRadius: 8,
                            offset: Offset(0, 2),
                          ),
                        ],
                      ),
                      child: _statusBadge(status),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(
                compact ? 10 : 12,
                10,
                compact ? 10 : 12,
                compact ? 10 : 12,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    a['title'] as String,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: compact
                        ? textTheme.titleSmall?.copyWith(fontSize: 13)
                        : textTheme.titleSmall,
                  ),
                  Text(
                    brand,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: textTheme.bodySmall?.copyWith(
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 22,
                    child: Row(
                      children: [
                        for (final hex in palette.take(compact ? 3 : 5))
                          Container(
                            width: compact ? 12 : 14,
                            height: compact ? 12 : 14,
                            margin: const EdgeInsets.only(right: 5),
                            decoration: BoxDecoration(
                              color: hexToColor(hex),
                              shape: BoxShape.circle,
                              border: Border.all(color: AppColors.sand),
                            ),
                          ),
                        const SizedBox(width: 4),
                        Expanded(
                          child: showExpiry
                              ? Align(
                                  alignment: Alignment.centerRight,
                                  child: FittedBox(
                                    fit: BoxFit.scaleDown,
                                    child: ExpiryBadge(expiry),
                                  ),
                                )
                              : const SizedBox.shrink(),
                        ),
                      ],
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
          return Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 88,
                  height: 88,
                  decoration: BoxDecoration(
                    color: AppColors.blush,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.search_off,
                    size: 40,
                    color: AppColors.accent,
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'No assets found',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 4),
                Text(
                  'Try a different search or clear your filters.',
                  style: TextStyle(color: AppColors.muted),
                ),
              ],
            ),
          );
        }

        return GridView.builder(
          // Extra bottom space so the Upload button never covers a card.
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 96),
          // Phones get a tidy 2-column grid; larger screens fit as many
          // columns as there is room for.
          gridDelegate: MediaQuery.of(context).size.width < 600
              ? const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisExtent: 238,
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                )
              : const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 300,
                  mainAxisExtent: 280,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 16,
                ),
          itemCount: assets.length,
          // Cards fade in one after another.
          itemBuilder: (context, index) => FadeSlideIn(
            delay: (index % 12) * 45,
            child: _assetCard(assets[index]),
          ),
        );
      },
    );
  }

  // ---------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final isAdmin = _role == 'admin';

    // Admins see every page. Everyone else sees the Library and
    // Creative requests. Pages are matched by their label, so the menu can
    // change without the numbers getting mixed up.
    final items = <NavItem>[
      const NavItem(Icons.photo_library_outlined, 'Library'),
      if (isAdmin) const NavItem(Icons.bar_chart, 'Dashboard'),
      if (isAdmin) const NavItem(Icons.category_outlined, 'Brands & campaigns'),
      const NavItem(Icons.brush_outlined, 'Creative requests'),
      const NavItem(Icons.calendar_month_outlined, 'Content calendar'),
    ];

    return AppShell(
      items: items,
      selected: 0,
      onSelect: (i) {
        final label = items[i].label;
        if (label == 'Dashboard') {
          _openDashboard();
        } else if (label == 'Brands & campaigns') {
          _openManage();
        } else if (label == 'Creative requests') {
          _openCreative();
        } else if (label == 'Content calendar') {
          _openCalendar();
        }
      },
      name: _name,
      role: _role,
      onUpload: _openUpload,
      onLogout: () => _client.auth.signOut(),
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FadeSlideIn(child: _greeting()),
              FadeSlideIn(delay: 80, child: _searchHeader()),
              FadeSlideIn(delay: 160, child: _brandChips()),
              Expanded(child: _assetList()),
            ],
          ),
        ),
      ),
    );
  }
}

/// A white rounded card that lifts up slightly and gets a deeper shadow
/// when the mouse hovers over it.
class _HoverLift extends StatefulWidget {
  final Widget child;
  const _HoverLift({required this.child});

  @override
  State<_HoverLift> createState() => _HoverLiftState();
}

class _HoverLiftState extends State<_HoverLift> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hover = true),
      onExit: (_) => setState(() => _hover = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
        transform: Matrix4.translationValues(0, _hover ? -4 : 0, 0),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: _hover ? AppColors.rose.withValues(alpha: 0.5) : AppColors.sand,
          ),
          boxShadow: _hover ? AppStyle.liftedShadow : AppStyle.softShadow,
        ),
        child: Material(color: Colors.transparent, child: widget.child),
      ),
    );
  }
}