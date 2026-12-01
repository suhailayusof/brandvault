import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../color_palette.dart';
import '../expiry.dart';
import '../image_hash.dart';
import '../share_sheet.dart';
import '../theme.dart';
import 'edit_asset_screen.dart';

class AssetDetailScreen extends StatefulWidget {
  final Map<String, dynamic> asset;
  final bool isAdmin;

  const AssetDetailScreen({
    super.key,
    required this.asset,
    required this.isAdmin,
  });

  @override
  State<AssetDetailScreen> createState() => _AssetDetailScreenState();
}

class _AssetDetailScreenState extends State<AssetDetailScreen> {
  final _client = Supabase.instance.client;

  late Map<String, dynamic> _asset;
  late String _status;
  late String _filePath;

  String? _signedUrl;
  String? _fileError;
  bool _loadingFile = true;
  bool _saving = false;

  List<Map<String, dynamic>> _versions = [];
  bool _loadingVersions = true;
  bool _uploadingVersion = false;
  bool _analysing = false;

  @override
  void initState() {
    super.initState();
    _asset = widget.asset;
    _status = widget.asset['status'] as String;
    _filePath = widget.asset['file_path'] as String;
    _loadSignedUrl();
    _loadVersions();
  }

  // Re-reads this asset from the database (used after editing details)
  Future<void> _refreshAsset() async {
    try {
      final row = await _client
          .from('assets')
          .select(
              '*, brands(name), campaigns(name), profiles!created_by(full_name, email)')
          .eq('id', widget.asset['id'])
          .single();
      if (mounted) {
        setState(() {
          _asset = Map<String, dynamic>.from(row);
          _status = row['status'] as String;
        });
      }
    } catch (_) {
      // Keep showing the old details if the refresh fails
    }
  }

  Future<void> _openEdit() async {
    final changed = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => EditAssetScreen(asset: _asset)),
    );
    if (changed == true) {
      await _refreshAsset();
      if (mounted) _snack('Details updated.');
    }
  }

  // ---------------------------------------------------------------------
  // Loading
  // ---------------------------------------------------------------------

  // The bucket is private, so we ask for a temporary link (valid 10 minutes)
  Future<void> _loadSignedUrl() async {
    setState(() {
      _loadingFile = true;
      _fileError = null;
      _signedUrl = null;
    });
    try {
      final url =
          await _client.storage.from('assets').createSignedUrl(_filePath, 600);
      if (mounted) {
        setState(() {
          _signedUrl = url;
          _loadingFile = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _fileError = 'File not available (this may be a demo record).';
          _loadingFile = false;
        });
      }
    }
  }

  Future<void> _loadVersions() async {
    try {
      final rows = await _client
          .from('asset_versions')
          .select()
          .eq('asset_id', widget.asset['id'])
          .order('version_no', ascending: false);
      if (mounted) {
        setState(() {
          _versions = List<Map<String, dynamic>>.from(rows);
          _loadingVersions = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _loadingVersions = false);
    }
  }

  // ---------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------

  Future<void> _updateStatus(String newStatus) async {
    setState(() => _saving = true);
    try {
      final rows = await _client
          .from('assets')
          .update({'status': newStatus})
          .eq('id', widget.asset['id'])
          .select();

      if (!mounted) return;
      if (rows.isEmpty) {
        _snack('Not allowed: only admins can change the status.');
      } else {
        setState(() => _status = newStatus);
        _snack('Status updated to $newStatus.');
      }
    } catch (e) {
      if (mounted) _snack('Could not update status: $e');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Future<void> _openUrlFor(String path) async {
    try {
      final url =
          await _client.storage.from('assets').createSignedUrl(path, 600);
      await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
    } catch (_) {
      if (mounted) _snack('This file is not available (demo record?).');
    }
  }

  Future<void> _uploadNewVersion() async {
    try {
      // file_picker v12 and newer: pickFile() returns one PlatformFile or null
      final file = await FilePicker.pickFile();
      if (file == null) return; // user cancelled

      setState(() => _uploadingVersion = true);

      final bytes = await file.readAsBytes();
      final userId = _client.auth.currentUser!.id;

      // Old assets (e.g. demo rows) may have no history yet:
      // record the existing file as version 1 first.
      int nextNo;
      if (_versions.isEmpty) {
        await _client.from('asset_versions').insert({
          'asset_id': widget.asset['id'],
          'version_no': 1,
          'file_path': _filePath,
        });
        nextNo = 2;
      } else {
        nextNo = (_versions.first['version_no'] as int) + 1;
      }

      final safeName = file.name.replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');
      final path =
          '$userId/${DateTime.now().millisecondsSinceEpoch}_v${nextNo}_$safeName';

      // 1. Upload the new file
      await _client.storage.from('assets').uploadBinary(
            path,
            bytes,
            fileOptions: FileOptions(contentType: _mime(file.name)),
          );

      // 2. Record the new version
      await _client.from('asset_versions').insert({
        'asset_id': widget.asset['id'],
        'version_no': nextNo,
        'file_path': path,
      });

      // 3. Point the asset at the newest file (admins only, enforced by RLS).
      // For images, also refresh the colour palette.
      final isImage = (_asset['asset_type'] as String?) == 'image';
      final palette = isImage ? await extractPalette(bytes) : null;
      final hash = isImage ? await computeImageHash(bytes) : null;
      final rows = await _client
          .from('assets')
          .update({
            'file_path': path,
            if (palette != null) 'palette': palette.hexColors,
            if (palette != null) 'color_tags': palette.tags,
            if (hash != null) 'phash': hash,
          })
          .eq('id', widget.asset['id'])
          .select();

      if (!mounted) return;
      if (rows.isEmpty) {
        _snack('Only admins can replace the current file.');
      } else {
        setState(() => _filePath = path);
        await _loadSignedUrl();
        await _loadVersions();
        await _refreshAsset();
        if (mounted) _snack('Version $nextNo uploaded.');
      }
    } catch (e) {
      if (mounted) _snack('Version upload failed: $e');
    } finally {
      if (mounted) setState(() => _uploadingVersion = false);
    }
  }

  // ---------------------------------------------------------------------
  // Helpers
  // ---------------------------------------------------------------------

  String _mime(String name) {
    final ext = name.split('.').last.toLowerCase();
    const map = {
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'png': 'image/png',
      'gif': 'image/gif',
      'webp': 'image/webp',
      'mp4': 'video/mp4',
      'mov': 'video/quicktime',
      'webm': 'video/webm',
      'pdf': 'application/pdf',
    };
    return map[ext] ?? 'application/octet-stream';
  }

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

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

  Widget _statusBadge(String status) {
    final color = _statusColor(status);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status,
        style: TextStyle(color: color, fontWeight: FontWeight.w600),
      ),
    );
  }

  Future<void> _copyHex(String hex) async {
    await Clipboard.setData(ClipboardData(text: hex));
    if (mounted) _snack('Copied $hex');
  }

  // Downloads the image, finds its main colours and saves them (admins only).
  Future<void> _generatePalette() async {
    setState(() => _analysing = true);
    try {
      final bytes = await _client.storage.from('assets').download(_filePath);
      final result = await extractPalette(bytes);
      final hash = await computeImageHash(bytes);
      if (result == null) {
        if (mounted) _snack('Could not read colours from this file.');
        return;
      }

      final rows = await _client
          .from('assets')
          .update({
            'palette': result.hexColors,
            'color_tags': result.tags,
            if (hash != null) 'phash': hash,
          })
          .eq('id', widget.asset['id'])
          .select();

      if (!mounted) return;
      if (rows.isEmpty) {
        _snack('Not allowed: only admins can update colours.');
      } else {
        await _refreshAsset();
        if (mounted) _snack('Colours updated.');
      }
    } catch (e) {
      if (mounted) _snack('Could not detect colours: $e');
    } finally {
      if (mounted) setState(() => _analysing = false);
    }
  }

  Widget _paletteSection() {
    final palette = ((_asset['palette'] as List?) ?? []).cast<String>();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Colour palette',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 12),
        if (palette.isEmpty)
          const Text(
            'No colours detected yet.',
            style: TextStyle(color: Colors.grey),
          )
        else ...[
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              for (final hex in palette)
                InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: () => _copyHex(hex),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Column(
                      children: [
                        Container(
                          width: 52,
                          height: 52,
                          decoration: BoxDecoration(
                            color: hexToColor(hex),
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: AppColors.sand,
                              width: 2,
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(hex, style: const TextStyle(fontSize: 11)),
                      ],
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          const Text(
            'Tap a colour to copy its code.',
            style: TextStyle(color: Colors.grey, fontSize: 12),
          ),
        ],
        if (widget.isAdmin) ...[
          const SizedBox(height: 12),
          OutlinedButton.icon(
            onPressed: _analysing ? null : _generatePalette,
            icon: _analysing
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.palette_outlined),
            label: Text(
              _analysing
                  ? 'Analysing...'
                  : (palette.isEmpty ? 'Detect colours' : 'Re-detect colours'),
            ),
          ),
        ],
      ],
    );
  }

  Widget _expiryRow(Expiry expiry, String? date) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          const SizedBox(
            width: 110,
            child: Text(
              'Expires',
              style: TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(
            child: expiry.state == ExpiryState.none
                ? const Text('No expiry date')
                : Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [Text(date ?? ''), ExpiryBadge(expiry)],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 110,
            child: Text(
              label,
              style: const TextStyle(fontWeight: FontWeight.bold),
            ),
          ),
          Expanded(child: Text(value)),
        ],
      ),
    );
  }

  Widget _preview() {
    final type = _asset['asset_type'] as String?;

    if (_loadingFile) {
      return const SizedBox(
        height: 220,
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_fileError != null) {
      return Container(
        height: 160,
        alignment: Alignment.center,
        color: AppColors.blush,
        child: Text(_fileError!, textAlign: TextAlign.center),
      );
    }
    if (type == 'image' && _signedUrl != null) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Image.network(
          _signedUrl!,
          height: 260,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => const SizedBox(
            height: 120,
            child: Center(child: Text('Preview could not be displayed.')),
          ),
        ),
      );
    }
    return Container(
      height: 160,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: AppColors.blush,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(
        type == 'video' ? Icons.videocam_outlined : Icons.description_outlined,
        size: 72,
        color: AppColors.maroon,
      ),
    );
  }

  Widget _versionSection() {
    Widget content;

    if (_loadingVersions) {
      content = const Padding(
        padding: EdgeInsets.all(12),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (_versions.isEmpty) {
      content = const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: Text(
          'No version history recorded yet.',
          style: TextStyle(color: Colors.grey),
        ),
      );
    } else {
      content = Column(
        children: [
          for (final v in _versions)
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.history),
              title: Text('Version ${v['version_no']}'),
              subtitle: Text(
                (v['created_at'] as String?)?.substring(0, 10) ?? '',
              ),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (v['file_path'] == _filePath)
                    const Chip(
                      label: Text('current'),
                      visualDensity: VisualDensity.compact,
                    ),
                  IconButton(
                    icon: const Icon(Icons.open_in_new),
                    tooltip: 'Open this version',
                    onPressed: () => _openUrlFor(v['file_path'] as String),
                  ),
                ],
              ),
            ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'Version history',
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        content,
        const SizedBox(height: 8),
        if (widget.isAdmin)
          OutlinedButton.icon(
            onPressed: _uploadingVersion ? null : _uploadNewVersion,
            icon: _uploadingVersion
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.upload_file),
            label: Text(
              _uploadingVersion ? 'Uploading...' : 'Upload new version',
            ),
          )
        else
          const Text(
            'Only admins can upload a new version.',
            style: TextStyle(color: Colors.grey),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final a = _asset;
    final expiry = expiryOf(a['expires_at'] as String?);

    // Rule: only approved assets that have not expired may be shared.
    final canShare =
        _status == 'approved' && expiry.state != ExpiryState.expired;
    final shareBlockedReason = _status != 'approved'
        ? 'Only approved assets can be shared.'
        : 'Expired assets cannot be shared.';

    String creator = 'Unknown';
    final p = a['profiles'] as Map?;
    if (p != null) {
      final name = (p['full_name'] as String?) ?? '';
      final email = (p['email'] as String?) ?? '';
      creator = name.isNotEmpty ? name : (email.isNotEmpty ? email : 'Unknown');
    }

    final brand = (a['brands'] as Map?)?['name'] as String? ?? 'No brand';
    final campaign = (a['campaigns'] as Map?)?['name'] as String? ?? '-';
    final keywords = ((a['keywords'] as List?) ?? []).join(', ');
    final notes = (a['usage_notes'] as String?) ?? '-';
    final created = (a['created_at'] as String?)?.substring(0, 10) ?? '-';

    return Scaffold(
      appBar: AppBar(
        title: Text(a['title'] as String),
        actions: [
          if (widget.isAdmin)
            IconButton(
              icon: const Icon(Icons.edit_outlined),
              tooltip: 'Edit details',
              onPressed: _openEdit,
            ),
        ],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (expiry.state == ExpiryState.expired)
                  Container(
                    margin: const EdgeInsets.only(bottom: 12),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFDECEA),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFC62828)),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.warning_amber_rounded,
                          color: Color(0xFFC62828),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'This asset expired on ${a['expires_at']}. '
                            'Do not use it in new materials.',
                            style: const TextStyle(color: Color(0xFFC62828)),
                          ),
                        ),
                      ],
                    ),
                  ),
                _preview(),
                const SizedBox(height: 16),
                FilledButton.icon(
                  onPressed:
                      _signedUrl == null ? null : () => _openUrlFor(_filePath),
                  icon: const Icon(Icons.download),
                  label: const Text('Open / Download'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: canShare
                      ? () => showShareSheet(
                            context,
                            filePath: _filePath,
                            title: a['title'] as String,
                          )
                      : null,
                  icon: const Icon(Icons.qr_code_2),
                  label: const Text('Share link & QR code'),
                ),
                if (!canShare)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      shareBlockedReason,
                      textAlign: TextAlign.center,
                      style: const TextStyle(color: Colors.grey, fontSize: 12),
                    ),
                  ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _row('Brand', brand),
                        _row('Campaign', campaign),
                        _row('Type', (a['asset_type'] as String?) ?? '-'),
                        _row('Keywords', keywords.isEmpty ? '-' : keywords),
                        _row('Usage notes', notes.isEmpty ? '-' : notes),
                        _row('Uploaded', created),
                        _row('Uploaded by', creator),
                        _expiryRow(expiry, a['expires_at'] as String?),
                        const Divider(height: 28),
                        Row(
                          children: [
                            const SizedBox(
                              width: 110,
                              child: Text(
                                'Status',
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                            ),
                            if (widget.isAdmin)
                              DropdownButton<String>(
                                value: _status,
                                items: const [
                                  DropdownMenuItem<String>(
                                      value: 'draft', child: Text('draft')),
                                  DropdownMenuItem<String>(
                                      value: 'approved',
                                      child: Text('approved')),
                                  DropdownMenuItem<String>(
                                      value: 'archived',
                                      child: Text('archived')),
                                ],
                                onChanged: _saving
                                    ? null
                                    : (v) {
                                        if (v != null && v != _status) {
                                          _updateStatus(v);
                                        }
                                      },
                              )
                            else
                              _statusBadge(_status),
                          ],
                        ),
                        if (!widget.isAdmin)
                          const Padding(
                            padding: EdgeInsets.only(top: 6),
                            child: Text(
                              'Only admins can change the status.',
                              style: TextStyle(color: Colors.grey),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
                if ((a['asset_type'] as String?) == 'image') ...[
                  const SizedBox(height: 8),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: _paletteSection(),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: _versionSection(),
                  ),
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
      ),
    );
  }
}