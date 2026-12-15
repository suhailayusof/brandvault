import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../color_palette.dart';
import '../expiry.dart';
import '../form_page.dart';
import '../image_hash.dart';
import '../theme.dart';

class UploadScreen extends StatefulWidget {
  const UploadScreen({super.key});

  @override
  State<UploadScreen> createState() => _UploadScreenState();
}

class _UploadScreenState extends State<UploadScreen> {
  final _client = Supabase.instance.client;
  final _titleController = TextEditingController();
  final _keywordsController = TextEditingController();
  final _notesController = TextEditingController();

  List<Map<String, dynamic>> _brands = [];
  List<Map<String, dynamic>> _campaigns = [];
  int? _brandId;
  int? _campaignId;
  String _type = 'image';

  PlatformFile? _picked;
  PaletteResult? _palette;
  DateTime? _expiry;
  String? _hash;
  List<Map<String, dynamic>> _matches = [];
  Uint8List? _bytes;
  bool _uploading = false;
  double _progress = 0; // 0.0 to 1.0, shown in the bottom bar
  String _step = '';
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadLists();
  }

  @override
  void dispose() {
    _titleController.dispose();
    _keywordsController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------
  // Logic
  // ---------------------------------------------------------------------

  Future<void> _loadLists() async {
    try {
      final brands = await _client.from('brands').select().order('name');
      final campaigns = await _client.from('campaigns').select().order('name');
      if (mounted) {
        setState(() {
          _brands = List<Map<String, dynamic>>.from(brands);
          _campaigns = List<Map<String, dynamic>>.from(campaigns);
        });
      }
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not load brands: $e');
    }
  }

  String _guessType(String name) {
    final n = name.toLowerCase();
    const images = ['.jpg', '.jpeg', '.png', '.gif', '.webp', '.heic'];
    const videos = ['.mp4', '.mov', '.webm'];
    if (images.any(n.endsWith)) return 'image';
    if (videos.any(n.endsWith)) return 'video';
    return 'document';
  }

  String _mime(String name) {
    final ext = name.split('.').last.toLowerCase();
    const map = {
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'png': 'image/png',
      'gif': 'image/gif',
      'webp': 'image/webp',
      'heic': 'image/heic',
      'mp4': 'video/mp4',
      'mov': 'video/quicktime',
      'webm': 'video/webm',
      'pdf': 'application/pdf',
    };
    return map[ext] ?? 'application/octet-stream';
  }

  Future<void> _pickFile() async {
    try {
      // file_picker v12 and newer: pickFile() returns one PlatformFile (or null)
      final file = await FilePicker.pickFile();
      if (file == null) return; // user cancelled

      final bytes = await file.readAsBytes();
      final guessed = _guessType(file.name);
      final palette = guessed == 'image' ? await extractPalette(bytes) : null;
      final hash = guessed == 'image' ? await computeImageHash(bytes) : null;
      final matches =
          hash == null ? <Map<String, dynamic>>[] : await _findSimilar(hash);
      if (!mounted) return;

      setState(() {
        _picked = file;
        _bytes = bytes;
        _palette = palette;
        _hash = hash;
        _matches = matches;
        _type = _guessType(file.name);
        _error = null;
        if (_titleController.text.isEmpty) {
          final dot = file.name.lastIndexOf('.');
          _titleController.text =
              dot > 0 ? file.name.substring(0, dot) : file.name;
        }
      });
    } catch (e) {
      if (mounted) setState(() => _error = 'Could not read the file: $e');
    }
  }

  Future<void> _upload() async {
    if (_titleController.text.trim().isEmpty) {
      setState(() => _error = 'Please enter a title.');
      return;
    }
    if (_picked == null || _bytes == null) {
      setState(() => _error = 'Please choose a file first.');
      return;
    }
    if (_brandId == null) {
      setState(() => _error = 'Please choose a brand.');
      return;
    }

    setState(() {
      _uploading = true;
      _progress = 0.1;
      _step = 'Uploading file...';
      _error = null;
    });

    try {
      final userId = _client.auth.currentUser!.id;
      final safeName =
          _picked!.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final path =
          '$userId/${DateTime.now().millisecondsSinceEpoch}_$safeName';

      // 1. Upload the file itself to Storage
      await _client.storage.from('assets').uploadBinary(
            path,
            _bytes!,
            fileOptions: FileOptions(contentType: _mime(_picked!.name)),
          );

      if (mounted) {
        setState(() {
          _progress = 0.6;
          _step = 'Saving details...';
        });
      }

      // 2. Save the details in the assets table
      final keywords = _keywordsController.text
          .split(',')
          .map((k) => k.trim())
          .where((k) => k.isNotEmpty)
          .toList();

      final inserted = await _client
          .from('assets')
          .insert({
            'title': _titleController.text.trim(),
            'brand_id': _brandId,
            'campaign_id': _campaignId,
            'asset_type': _type,
            'keywords': keywords,
            'palette': _palette?.hexColors,
            'color_tags': _palette?.tags,
            'phash': _hash,
            'expires_at': _expiry == null ? null : dateToIso(_expiry!),
            'usage_notes': _notesController.text.trim(),
            'file_path': path,
          })
          .select('id')
          .single();

      if (mounted) {
        setState(() {
          _progress = 0.85;
          _step = 'Finishing up...';
        });
      }

      // 3. Record this as version 1
      await _client.from('asset_versions').insert({
        'asset_id': inserted['id'],
        'version_no': 1,
        'file_path': path,
      });

      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = 'Upload failed: $e');
    } finally {
      if (mounted) setState(() => _uploading = false);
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

  // Compares the picked image with every image already in the vault.
  Future<List<Map<String, dynamic>>> _findSimilar(String hash) async {
    try {
      final rows =
          await _client.from('assets').select('title, phash, brands(name)');
      final found = <Map<String, dynamic>>[];
      for (final r in List<Map<String, dynamic>>.from(rows)) {
        final other = r['phash'] as String?;
        if (other == null || other.isEmpty) continue;
        final distance = hashDistance(hash, other);
        if (distance <= similarDistance) {
          found.add({
            'title': r['title'],
            'brand': (r['brands'] as Map?)?['name'] ?? 'No brand',
            'distance': distance,
          });
        }
      }
      found.sort(
        (a, b) => (a['distance'] as int).compareTo(b['distance'] as int),
      );
      return found.take(3).toList();
    } catch (_) {
      return []; // If the check fails, just let the upload continue.
    }
  }

  // ---------------------------------------------------------------------
  // Pieces of the screen
  // ---------------------------------------------------------------------

  TextStyle get _sub => GoogleFonts.poppins(fontSize: 13, color: AppColors.muted);

  // Puts equal gaps between the given widgets.
  List<Widget> _spaced(List<Widget> items, {double gap = 16}) {
    return [
      for (var i = 0; i < items.length; i++) ...[
        if (i > 0) SizedBox(height: gap),
        items[i],
      ],
    ];
  }

  Widget _fileCard() {
    final hasFile = _picked != null;
    final showImage = _type == 'image' && _bytes != null;

    Widget zone;
    if (showImage) {
      zone = Image.memory(
        _bytes!,
        fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => Center(
          child: Icon(Icons.image_outlined, size: 48, color: AppColors.accent),
        ),
      );
    } else {
      zone = Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 72,
            height: 72,
            decoration: BoxDecoration(
              color: AppColors.surface.withValues(alpha: 0.75),
              shape: BoxShape.circle,
            ),
            child: Icon(
              hasFile
                  ? Icons.insert_drive_file_outlined
                  : Icons.cloud_upload_outlined,
              size: 34,
              color: AppColors.accent,
            ),
          ),
          const SizedBox(height: 8),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Text(
              hasFile ? _picked!.name : 'Click to choose a file',
              textAlign: TextAlign.center,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: _sub,
            ),
          ),
        ],
      );
    }

    return FormCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FormSectionTitle(Icons.cloud_upload_outlined, 'File'),
          const SizedBox(height: 12),
          InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: _uploading ? null : _pickFile,
            child: Container(
              height: showImage ? 240 : 160,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  colors: [AppColors.blushLight, AppColors.blush],
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                ),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: AppColors.accent.withValues(alpha: 0.25),
                  width: 1.5,
                ),
              ),
              child: zone,
            ),
          ),
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _uploading ? null : _pickFile,
            icon: const Icon(Icons.attach_file),
            label: Text(hasFile ? 'Change file' : 'Choose file'),
          ),
          if (hasFile && showImage)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _picked!.name,
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: _sub.copyWith(fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _duplicateWarning() {
    final likely = (_matches.first['distance'] as int) <= duplicateDistance;
    final color = likely ? AppColors.danger : AppColors.amber;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.10),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: color),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.content_copy, color: color, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  likely ? 'Likely duplicate found' : 'Similar images found',
                  style: TextStyle(color: color, fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          for (final m in _matches)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Text(
                '"${m['title']}" (${m['brand']}) - '
                '${similarityPercent(m['distance'] as int)}% similar',
                style: const TextStyle(fontSize: 13),
              ),
            ),
          const SizedBox(height: 4),
          Text(
            'You can still upload it if this is a different asset.',
            style: TextStyle(color: AppColors.muted, fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _palettePreview(PaletteResult palette) {
    return FormCard(
      child: Row(
        children: [
          Icon(Icons.palette_outlined, color: AppColors.accent),
          const SizedBox(width: 10),
          const Expanded(
            child: Text('Colours detected', overflow: TextOverflow.ellipsis),
          ),
          for (final hex in palette.hexColors)
            Container(
              width: 26,
              height: 26,
              margin: const EdgeInsets.only(left: 6),
              decoration: BoxDecoration(
                color: hexToColor(hex),
                shape: BoxShape.circle,
                border: Border.all(color: AppColors.sand, width: 1.5),
              ),
            ),
        ],
      ),
    );
  }

  Widget _expiryField() {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: _pickExpiry,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: 'Expiry date (optional)',
          helperText:
              'After this date the asset is flagged as expired and cannot be shared.',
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

  Widget _detailsCard() {
    final campaignsForBrand =
        _campaigns.where((c) => c['brand_id'] == _brandId).toList();

    return FormCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FormSectionTitle(Icons.description_outlined, 'Details'),
          const SizedBox(height: 16),
          TextField(
            controller: _titleController,
            decoration: const InputDecoration(
              labelText: 'Title',
              helperText: 'A short, clear name that people can search for.',
            ),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<int>(
            initialValue: _brandId,
            decoration: const InputDecoration(
              labelText: 'Brand',
              helperText: 'The brand this asset belongs to.',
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
              helperText: 'Only campaigns of the chosen brand are listed.',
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
            // The key updates this dropdown when a file sets the type
            key: ValueKey('type-$_type'),
            initialValue: _type,
            decoration: const InputDecoration(
              labelText: 'Type',
              helperText: 'Detected from the file. Change it if it is wrong.',
            ),
            items: const [
              DropdownMenuItem<String>(value: 'image', child: Text('image')),
              DropdownMenuItem<String>(value: 'video', child: Text('video')),
              DropdownMenuItem<String>(
                  value: 'document', child: Text('document')),
            ],
            onChanged: (v) => setState(() => _type = v ?? 'image'),
          ),
        ],
      ),
    );
  }

  Widget _moreCard() {
    return FormCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const FormSectionTitle(Icons.tune, 'More information'),
          const SizedBox(height: 16),
          TextField(
            controller: _keywordsController,
            decoration: const InputDecoration(
              labelText: 'Keywords (separate with commas)',
              helperText: 'Helps people find it, e.g. summer, banner, logo.',
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _notesController,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Usage notes',
              helperText: 'Where and how this asset may be used.',
            ),
          ),
          const SizedBox(height: 16),
          _expiryField(),
        ],
      ),
    );
  }

  // Progress shown in the bottom bar while the file uploads.
  Widget _progressBar() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(child: Text(_step, style: _sub.copyWith(fontSize: 12.5))),
            Text(
              '${(_progress * 100).round()}%',
              style: _sub.copyWith(fontSize: 12.5, fontWeight: FontWeight.w600),
            ),
          ],
        ),
        const SizedBox(height: 6),
        ClipRRect(
          borderRadius: BorderRadius.circular(6),
          child: TweenAnimationBuilder<double>(
            tween: Tween<double>(begin: 0, end: _progress),
            duration: const Duration(milliseconds: 500),
            curve: Curves.easeOutCubic,
            builder: (context, value, _) => LinearProgressIndicator(
              value: value,
              minHeight: 8,
              color: AppColors.accent,
              backgroundColor: AppColors.blush,
            ),
          ),
        ),
      ],
    );
  }

  // Pinned to the bottom of the screen: errors, progress, Cancel and the main button.
  Widget _actionBar() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_error != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: ErrorBanner(_error!),
          ),
        if (_uploading)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: _progressBar(),
          ),
        Row(
          children: [
            Expanded(
              child: OutlinedButton(
                onPressed: _uploading ? null : () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              flex: 2,
              child: FilledButton(
                onPressed: _uploading ? null : _upload,
                style: FilledButton.styleFrom(
                  disabledBackgroundColor:
                      AppColors.maroon.withValues(alpha: 0.75),
                  disabledForegroundColor: Colors.white,
                ),
                child: _uploading
                    ? const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          ),
                          SizedBox(width: 10),
                          Text('Uploading...'),
                        ],
                      )
                    : const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.cloud_upload_outlined, size: 20),
                          SizedBox(width: 8),
                          Text('Upload asset'),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return FormPage(
      title: 'Upload asset',
      subtitle: 'Add a new file to your brand library.',
      maxWidth: 1000,
      bottomBar: _actionBar(),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 800;

          // Left: the file, its colours and any duplicate warning.
          final left = <Widget>[
            _fileCard(),
            if (_palette != null) _palettePreview(_palette!),
            if (_matches.isNotEmpty) _duplicateWarning(),
          ];

          // Right: the details to fill in.
          final right = <Widget>[
            _detailsCard(),
            _moreCard(),
          ];

          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 4,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _spaced(left),
                  ),
                ),
                const SizedBox(width: 20),
                Expanded(
                  flex: 5,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: _spaced(right),
                  ),
                ),
              ],
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: _spaced([...left, ...right]),
          );
        },
      ),
    );
  }
}