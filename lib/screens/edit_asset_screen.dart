import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../expiry.dart';

class EditAssetScreen extends StatefulWidget {
  final Map<String, dynamic> asset;

  const EditAssetScreen({super.key, required this.asset});

  @override
  State<EditAssetScreen> createState() => _EditAssetScreenState();
}

class _EditAssetScreenState extends State<EditAssetScreen> {
  final _client = Supabase.instance.client;

  late final TextEditingController _titleController;
  late final TextEditingController _keywordsController;
  late final TextEditingController _notesController;

  List<Map<String, dynamic>> _brands = [];
  List<Map<String, dynamic>> _campaigns = [];
  int? _brandId;
  int? _campaignId;
  late String _type;
  DateTime? _expiry;

  bool _loading = true;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final a = widget.asset;
    _titleController = TextEditingController(text: a['title'] as String);
    _keywordsController = TextEditingController(
      text: ((a['keywords'] as List?) ?? []).join(', '),
    );
    _notesController = TextEditingController(
      text: (a['usage_notes'] as String?) ?? '',
    );
    _brandId = a['brand_id'] as int?;
    _campaignId = a['campaign_id'] as int?;
    final t = a['asset_type'] as String?;
    _type = ['image', 'video', 'document'].contains(t) ? t! : 'document';
    _expiry = DateTime.tryParse((a['expires_at'] as String?) ?? '');
    _loadLists();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _keywordsController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadLists() async {
    try {
      final brands = await _client.from('brands').select().order('name');
      final campaigns = await _client.from('campaigns').select().order('name');
      if (!mounted) return;

      final campaignList = List<Map<String, dynamic>>.from(campaigns);

      // Make sure the saved campaign really belongs to the saved brand
      final valid = campaignList.any(
        (c) => c['id'] == _campaignId && c['brand_id'] == _brandId,
      );

      setState(() {
        _brands = List<Map<String, dynamic>>.from(brands);
        _campaigns = campaignList;
        if (!valid) _campaignId = null;
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Could not load brands: $e';
          _loading = false;
        });
      }
    }
  }

  Future<void> _save() async {
    if (_titleController.text.trim().isEmpty) {
      setState(() => _error = 'Please enter a title.');
      return;
    }
    if (_brandId == null) {
      setState(() => _error = 'Please choose a brand.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      final keywords = _keywordsController.text
          .split(',')
          .map((k) => k.trim())
          .where((k) => k.isNotEmpty)
          .toList();

      final rows = await _client
          .from('assets')
          .update({
            'title': _titleController.text.trim(),
            'brand_id': _brandId,
            'campaign_id': _campaignId,
            'asset_type': _type,
            'keywords': keywords,
            'usage_notes': _notesController.text.trim(),
            'expires_at': _expiry == null ? null : dateToIso(_expiry!),
          })
          .eq('id', widget.asset['id'])
          .select();

      if (!mounted) return;
      if (rows.isEmpty) {
        setState(() => _error = 'Not allowed: only admins can edit details.');
      } else {
        Navigator.pop(context, true);
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not save: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _pickExpiry() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _expiry ?? now.add(const Duration(days: 30)),
      firstDate: DateTime(now.year - 1),
      lastDate: DateTime(now.year + 10),
    );
    if (picked != null) setState(() => _expiry = picked);
  }

  Widget _expiryField() {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: _pickExpiry,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: 'Expiry date (optional)',
          prefixIcon: const Icon(Icons.event_outlined),
          suffixIcon: _expiry == null
              ? null
              : IconButton(
                  icon: const Icon(Icons.clear),
                  tooltip: 'Remove date',
                  onPressed: () => setState(() => _expiry = null),
                ),
        ),
        child: Text(_expiry == null ? 'No expiry' : dateToIso(_expiry!)),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final campaignsForBrand =
        _campaigns.where((c) => c['brand_id'] == _brandId).toList();

    return Scaffold(
      appBar: AppBar(title: const Text('Edit details')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : SingleChildScrollView(
              padding: const EdgeInsets.all(16),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 500),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      TextField(
                        controller: _titleController,
                        decoration: const InputDecoration(
                          labelText: 'Title',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<int>(
                        initialValue: _brandId,
                        decoration: const InputDecoration(
                          labelText: 'Brand',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          for (final b in _brands)
                            DropdownMenuItem<int>(
                              value: b['id'] as int,
                              child: Text(b['name'] as String),
                            ),
                        ],
                        onChanged: (v) => setState(() {
                          _brandId = v;
                          _campaignId = null;
                        }),
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<int>(
                        // The key resets this dropdown whenever the brand changes
                        key: ValueKey('campaign-$_brandId'),
                        initialValue: _campaignId,
                        decoration: const InputDecoration(
                          labelText: 'Campaign (optional)',
                          border: OutlineInputBorder(),
                        ),
                        items: [
                          for (final c in campaignsForBrand)
                            DropdownMenuItem<int>(
                              value: c['id'] as int,
                              child: Text(c['name'] as String),
                            ),
                        ],
                        onChanged: (v) => setState(() => _campaignId = v),
                      ),
                      const SizedBox(height: 16),
                      DropdownButtonFormField<String>(
                        initialValue: _type,
                        decoration: const InputDecoration(
                          labelText: 'Type',
                          border: OutlineInputBorder(),
                        ),
                        items: const [
                          DropdownMenuItem<String>(
                              value: 'image', child: Text('image')),
                          DropdownMenuItem<String>(
                              value: 'video', child: Text('video')),
                          DropdownMenuItem<String>(
                              value: 'document', child: Text('document')),
                        ],
                        onChanged: (v) => setState(() => _type = v ?? _type),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _keywordsController,
                        decoration: const InputDecoration(
                          labelText: 'Keywords (separate with commas)',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _notesController,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Usage notes',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 16),
                      _expiryField(),
                      const SizedBox(height: 16),
                      if (_error != null)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 12),
                          child: Text(
                            _error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                            ),
                          ),
                        ),
                      FilledButton(
                        onPressed: _saving ? null : _save,
                        child: _saving
                            ? const SizedBox(
                                height: 20,
                                width: 20,
                                child:
                                    CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Text('Save changes'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
    );
  }
}