import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app_shell.dart';
import '../theme.dart';
import 'calendar_screen.dart';
import 'creative_requests_screen.dart';
import 'dashboard_screen.dart';
import 'upload_screen.dart';

class ManageScreen extends StatefulWidget {
  // Passed in so the sidebar can show who is logged in.
  final String name;
  final String role;

  const ManageScreen({super.key, this.name = '', this.role = ''});

  @override
  State<ManageScreen> createState() => _ManageScreenState();
}

class _ManageScreenState extends State<ManageScreen> {
  final _client = Supabase.instance.client;

  List<Map<String, dynamic>> _brands = [];
  List<Map<String, dynamic>> _campaigns = [];
  Map<int, int> _assetCounts = {}; // brand id -> number of assets
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  // ---------------------------------------------------------------------
  // Data
  // ---------------------------------------------------------------------

  Future<void> _load() async {
    try {
      final brands = await _client.from('brands').select().order('name');
      final campaigns = await _client.from('campaigns').select().order('name');

      // How many assets each brand has (nice to show, but optional).
      final counts = <int, int>{};
      try {
        final assets = await _client.from('assets').select('brand_id');
        for (final r in assets) {
          final id = r['brand_id'];
          if (id is int) counts[id] = (counts[id] ?? 0) + 1;
        }
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _brands = List<Map<String, dynamic>>.from(brands);
        _campaigns = List<Map<String, dynamic>>.from(campaigns);
        _assetCounts = counts;
        _loading = false;
        _error = null;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = '$e';
          _loading = false;
        });
      }
    }
  }

  // ---------------------------------------------------------------------
  // Navigation
  // ---------------------------------------------------------------------

  Future<void> _openUpload() async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const UploadScreen()),
    );
    if (mounted) _load(); // asset counts may have changed
  }

  Future<void> _logout() async {
    await _client.auth.signOut();
    // Close this page so the login screen can show.
    if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
  }

  // ---------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  // Shows a small pop-up asking for a name. Returns null if cancelled/empty.
  Future<String?> _askName(String title) async {
    final controller = TextEditingController();
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: const InputDecoration(labelText: 'Name'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          // The theme gives FilledButton an infinite minimum width,
          // so it is overridden here.
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 20),
            ),
            child: const Text('Add'),
          ),
        ],
      ),
    );
    controller.dispose();
    if (result == null || result.isEmpty) return null;
    return result;
  }

  Future<bool> _confirm(String message) async {
    final result = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Are you sure?'),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: FilledButton.styleFrom(
              backgroundColor: const Color(0xFFC62828),
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 20),
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    return result == true;
  }

  Future<void> _addBrand() async {
    final name = await _askName('New brand');
    if (name == null) return;
    try {
      await _client.from('brands').insert({'name': name});
      await _load();
      if (mounted) _snack('Brand "$name" added.');
    } catch (e) {
      if (mounted) {
        _snack('Could not add brand (is the name already used?): $e');
      }
    }
  }

  Future<void> _addCampaign(int brandId, String brandName) async {
    final name = await _askName('New campaign for $brandName');
    if (name == null) return;
    try {
      await _client
          .from('campaigns')
          .insert({'brand_id': brandId, 'name': name});
      await _load();
      if (mounted) _snack('Campaign "$name" added.');
    } catch (e) {
      if (mounted) _snack('Could not add campaign: $e');
    }
  }

  Future<void> _delete(String table, int id, String label) async {
    final ok = await _confirm('Delete "$label"? This cannot be undone.');
    if (!ok) return;
    try {
      final rows = await _client.from(table).delete().eq('id', id).select();
      if (!mounted) return;
      if (rows.isEmpty) {
        _snack('Not allowed: only admins can delete.');
      } else {
        await _load();
        if (mounted) _snack('"$label" deleted.');
      }
    } on PostgrestException catch (e) {
      // 23503 = still referenced by other rows (assets or campaigns)
      if (!mounted) return;
      if (e.code == '23503') {
        _snack(
          'Cannot delete "$label": it is still used by assets or campaigns.',
        );
      } else {
        _snack('Could not delete: ${e.message}');
      }
    } catch (e) {
      if (mounted) _snack('Could not delete: $e');
    }
  }

  // ---------------------------------------------------------------------
  // Pieces of the screen
  // ---------------------------------------------------------------------

  TextStyle get _sub => GoogleFonts.poppins(fontSize: 13, color: Colors.black54);

  Widget _header() {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Brand Hub',
                style: GoogleFonts.playfairDisplay(
                  fontSize: 32,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Manage your brands and their campaigns.',
                style: GoogleFonts.poppins(fontSize: 15, color: Colors.black54),
              ),
              const SizedBox(height: 12),
              Container(
                width: 56,
                height: 3,
                decoration: BoxDecoration(
                  color: AppColors.maroon,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        // The theme gives FilledButton an infinite minimum width,
        // so it is overridden when the button sits inside a Row.
        FilledButton.icon(
          onPressed: _addBrand,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('Add brand'),
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 46),
            padding: const EdgeInsets.symmetric(horizontal: 20),
          ),
        ),
      ],
    );
  }

  Widget _campaignRow(Map<String, dynamic> c) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          const Icon(Icons.campaign_outlined, size: 20, color: AppColors.rose),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              c['name'] as String,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: GoogleFonts.poppins(fontSize: 14, color: AppColors.ink),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.delete_outline, size: 20),
            tooltip: 'Delete campaign',
            visualDensity: VisualDensity.compact,
            onPressed: () =>
                _delete('campaigns', c['id'] as int, c['name'] as String),
          ),
        ],
      ),
    );
  }

  Widget _brandCard(Map<String, dynamic> brand, double width) {
    final brandId = brand['id'] as int;
    final brandName = brand['name'] as String;
    final campaigns =
        _campaigns.where((c) => c['brand_id'] == brandId).toList();
    final count = _assetCounts[brandId] ?? 0;

    return SizedBox(
      width: width,
      child: Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 48,
                    height: 48,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.sell_outlined,
                      color: AppColors.maroon,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          brandName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        Text(
                          '$count ${count == 1 ? 'asset' : 'assets'}',
                          style: _sub,
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.delete_outline),
                    tooltip: 'Delete brand',
                    onPressed: () => _delete('brands', brandId, brandName),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              const Divider(height: 1),
              const SizedBox(height: 8),
              if (campaigns.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Text('No campaigns yet.', style: _sub),
                ),
              for (final c in campaigns) _campaignRow(c),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => _addCampaign(brandId, brandName),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add campaign'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _content() {
    if (_loading) {
      return const Center(child: CircularProgressIndicator());
    }
    if (_error != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Could not load data:\n$_error'),
        ),
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final cols = w >= 900 ? 3 : (w >= 600 ? 2 : 1);
              const gap = 16.0;
              final cardWidth = (w - gap * (cols - 1)) / cols;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(),
                  const SizedBox(height: 28),
                  Text(
                    'Our Brands',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                  const SizedBox(height: 14),
                  if (_brands.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 32),
                      child: Center(
                        child: Text(
                          'No brands yet. Tap "Add brand" to create one.',
                          style: _sub,
                        ),
                      ),
                    )
                  else
                    Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (final b in _brands) _brandCard(b, cardWidth),
                      ],
                    ),
                ],
              );
            },
          ),
        ),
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
      selected: 2,
      onSelect: (i) {
        // Grab the navigator first, because this page closes itself.
        final nav = Navigator.of(context);
        if (i == 0) {
          nav.popUntil((route) => route.isFirst); // back to the library
        } else if (i == 1) {
          nav.popUntil((route) => route.isFirst);
          nav.push(
            MaterialPageRoute(
              builder: (_) =>
                  DashboardScreen(name: widget.name, role: widget.role),
            ),
          );
        } else if (i == 3) {
          nav.popUntil((route) => route.isFirst);
          nav.push(
            MaterialPageRoute(
              builder: (_) => CreativeRequestsScreen(
                  name: widget.name, role: widget.role),
            ),
          );
        } else if (i == 4) {
          nav.popUntil((route) => route.isFirst);
          nav.push(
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
      body: _content(),
    );
  }
}