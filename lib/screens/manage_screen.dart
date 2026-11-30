import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class ManageScreen extends StatefulWidget {
  const ManageScreen({super.key});

  @override
  State<ManageScreen> createState() => _ManageScreenState();
}

class _ManageScreenState extends State<ManageScreen> {
  final _client = Supabase.instance.client;

  List<Map<String, dynamic>> _brands = [];
  List<Map<String, dynamic>> _campaigns = [];
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final brands = await _client.from('brands').select().order('name');
      final campaigns = await _client.from('campaigns').select().order('name');
      if (!mounted) return;
      setState(() {
        _brands = List<Map<String, dynamic>>.from(brands);
        _campaigns = List<Map<String, dynamic>>.from(campaigns);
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
          decoration: const InputDecoration(
            labelText: 'Name',
            border: OutlineInputBorder(),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Add'),
          ),
        ],
      ),
    );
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
      final rows =
          await _client.from(table).delete().eq('id', id).select();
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

  Widget _brandCard(Map<String, dynamic> brand) {
    final brandId = brand['id'] as int;
    final brandName = brand['name'] as String;
    final campaigns =
        _campaigns.where((c) => c['brand_id'] == brandId).toList();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const Icon(Icons.sell_outlined),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    brandName,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Delete brand',
                  onPressed: () => _delete('brands', brandId, brandName),
                ),
              ],
            ),
            const Divider(height: 8),
            if (campaigns.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'No campaigns yet.',
                  style: TextStyle(color: Colors.grey),
                ),
              ),
            for (final c in campaigns)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.campaign_outlined),
                title: Text(c['name'] as String),
                trailing: IconButton(
                  icon: const Icon(Icons.delete_outline),
                  tooltip: 'Delete campaign',
                  onPressed: () =>
                      _delete('campaigns', c['id'] as int, c['name'] as String),
                ),
              ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => _addCampaign(brandId, brandName),
                icon: const Icon(Icons.add),
                label: const Text('Add campaign'),
              ),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    Widget body;

    if (_loading) {
      body = const Center(child: CircularProgressIndicator());
    } else if (_error != null) {
      body = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text('Could not load data:\n$_error'),
        ),
      );
    } else if (_brands.isEmpty) {
      body = const Center(child: Text('No brands yet. Tap "Add brand".'));
    } else {
      body = Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 600),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 88),
            children: [for (final b in _brands) _brandCard(b)],
          ),
        ),
      );
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Brands & campaigns')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: _addBrand,
        icon: const Icon(Icons.add),
        label: const Text('Add brand'),
      ),
      body: body,
    );
  }
}