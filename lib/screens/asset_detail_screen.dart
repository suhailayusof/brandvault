import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app_shell.dart';
import '../color_palette.dart';
import '../expiry.dart';
import '../image_hash.dart';
import '../share_sheet.dart';
import '../theme.dart';
import 'dashboard_screen.dart';
import 'edit_asset_screen.dart';
import 'manage_screen.dart';
import 'upload_screen.dart';

class AssetDetailScreen extends StatefulWidget {
  final Map<String, dynamic> asset;
  final bool isAdmin;

  // Passed in so the sidebar can show who is logged in.
  final String name;
  final String role;

  const AssetDetailScreen({
    super.key,
    required this.asset,
    required this.isAdmin,
    this.name = '',
    this.role = '',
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
  bool _deleting = false;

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
  // Navigation (sidebar, upload, logout)
  // ---------------------------------------------------------------------

  Future<void> _openUpload() async {
    final added = await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const UploadScreen()),
    );
    // Go back to the library so the new asset shows up there.
    if (added == true && mounted) Navigator.pop(context, true);
  }

  Future<void> _logout() async {
    await _client.auth.signOut();
    // Close this page so the login screen can show.
    if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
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

  // Asks "are you sure?" before deleting.
  Future<void> _confirmDelete() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Delete this asset?'),
        content: Text(
          '"${_asset['title']}" and all of its versions will be '
          'permanently deleted. This cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Cancel'),
          ),
          // The theme gives FilledButton an infinite minimum width,
          // so it is overridden here.
          FilledButton(
            onPressed: () => Navigator.pop(dialogContext, true),
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.danger,
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 20),
            ),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok == true) await _deleteAsset();
  }

  Future<void> _deleteAsset() async {
    setState(() => _deleting = true);
    try {
      final id = widget.asset['id'];

      // Remember every file of this asset so it can be removed from
      // storage once the database record is gone.
      final paths = <String>{_filePath};
      for (final v in _versions) {
        final p = v['file_path'] as String?;
        if (p != null) paths.add(p);
      }

      Future<List<Map<String, dynamic>>> deleteRow() =>
          _client.from('assets').delete().eq('id', id).select();

      List<Map<String, dynamic>> rows;
      try {
        rows = await deleteRow();
      } on PostgrestException catch (e) {
        // 23503 = version rows still point at this asset.
        // Remove them first, then try again.
        if (e.code != '23503') rethrow;
        await _client.from('asset_versions').delete().eq('asset_id', id);
        rows = await deleteRow();
      }

      if (!mounted) return;
      if (rows.isEmpty) {
        _snack('Not allowed: the database refused to delete this asset.');
        return;
      }

      // Clean up the files. If this fails the asset is still deleted,
      // only the stored files are left behind.
      try {
        await _client.storage.from('assets').remove(paths.toList());
      } catch (_) {}

      if (!mounted) return;
      _snack('Asset deleted.');
      Navigator.pop(context, true);
    } catch (e) {
      if (mounted) _snack('Could not delete asset: $e');
    } finally {
      if (mounted) setState(() => _deleting = false);
    }
  }

  // Full-screen picture viewer: scroll or pinch to zoom, drag to move around.
  void _openViewer() {
    final url = _signedUrl;
    if (url == null) return;
    showDialog<void>(
      context: context,
      barrierColor: Colors.black87,
      builder: (dialogContext) => Dialog.fullscreen(
        backgroundColor: Colors.transparent,
        child: Stack(
          children: [
            Positioned.fill(
              child: InteractiveViewer(
                minScale: 0.8,
                maxScale: 6,
                child: Center(child: Image.network(url, fit: BoxFit.contain)),
              ),
            ),
            Positioned(
              top: 12,
              right: 12,
              child: SafeArea(
                child: IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Close',
                  color: Colors.white,
                  style: IconButton.styleFrom(
                    backgroundColor: const Color(0x33FFFFFF),
                  ),
                  onPressed: () => Navigator.pop(dialogContext),
                ),
              ),
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 16,
              child: SafeArea(
                child: Center(
                  child: Text(
                    '${_asset['title']}  •  scroll or pinch to zoom, drag to move',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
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

  Future<void> _copyHex(String hex) async {
    await Clipboard.setData(ClipboardData(text: hex));
    if (mounted) _snack('Copied $hex');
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

  TextStyle get _sub => GoogleFonts.poppins(fontSize: 13, color: AppColors.muted);

  TextStyle get _value => GoogleFonts.poppins(
        fontSize: 14,
        fontWeight: FontWeight.w500,
        color: AppColors.ink,
      );

  // A white rounded card with padding, used by every section.
  Widget _card(Widget child) {
    return SoftCard(child: child);
  }

  // Fades the given sections in one after another.
  List<Widget> _stagger(List<Widget> items) {
    return [
      for (var i = 0; i < items.length; i++)
        FadeSlideIn(delay: i * 70, child: items[i]),
    ];
  }

  // Puts equal gaps between the given widgets.
  List<Widget> _spaced(List<Widget> items, {double gap = 16}) {
    return [
      for (var i = 0; i < items.length; i++) ...[
        if (i > 0) SizedBox(height: gap),
        items[i],
      ],
    ];
  }

  // ---------------------------------------------------------------------
  // Pieces of the screen
  // ---------------------------------------------------------------------

  Widget _statusBadge(String status) {
    final color = _statusColor(status);
    final label =
        status.isEmpty ? status : status[0].toUpperCase() + status.substring(1);
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 5, 13, 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 7),
          Text(
            label,
            style: TextStyle(color: color, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }

  // One tappable status option (admins only).
  Widget _statusChoice(String s) {
    final color = _statusColor(s);
    final selected = _status == s;

    return ChoiceChip(
      label: Text(s),
      selected: selected,
      showCheckmark: false,
      elevation: 0,
      pressElevation: 0,
      shape: const StadiumBorder(),
      selectedColor: color.withValues(alpha: 0.15),
      backgroundColor: AppColors.surface,
      side: BorderSide(color: selected ? color : AppColors.sand),
      labelStyle: GoogleFonts.poppins(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: selected ? color : AppColors.ink,
      ),
      onSelected: _saving
          ? null
          : (_) {
              if (!selected) _updateStatus(s);
            },
    );
  }

  Widget _header() {
    final a = _asset;
    final brand = (a['brands'] as Map?)?['name'] as String? ?? 'No brand';
    final campaign = (a['campaigns'] as Map?)?['name'] as String?;
    final subtitle = [brand, if (campaign != null) campaign].join('  •  ');

    return Row(
      children: [
        IconButton(
          icon: const Icon(Icons.arrow_back),
          tooltip: 'Back to library',
          onPressed: () => Navigator.pop(context),
          style: IconButton.styleFrom(
            backgroundColor: AppColors.surface,
            foregroundColor: AppColors.accent,
            side: BorderSide(color: AppColors.sand),
            fixedSize: const Size(46, 46),
          ),
        ),
        const SizedBox(width: 4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              InkWell(
                onTap: () => Navigator.pop(context),
                borderRadius: BorderRadius.circular(6),
                child: Text(
                  'LIBRARY  /  ASSET DETAILS',
                  style: GoogleFonts.poppins(
                    fontSize: 11,
                    letterSpacing: 1.1,
                    fontWeight: FontWeight.w600,
                    color: AppColors.accent,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                a['title'] as String,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.playfairDisplay(
                  fontSize: 28,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
              Text(subtitle, style: _sub),
            ],
          ),
        ),
        if (widget.isAdmin) ...[
          const SizedBox(width: 12),
          // The theme gives buttons an infinite minimum width,
          // so it is overridden when the button sits inside a Row.
          OutlinedButton.icon(
            onPressed: _openEdit,
            icon: const Icon(Icons.edit_outlined, size: 18),
            label: const Text('Edit'),
            style: OutlinedButton.styleFrom(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 18),
              shape: const StadiumBorder(),
            ),
          ),
        ],
      ],
    );
  }

  Widget _expiredBanner() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.errorBg,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.danger),
      ),
      child: Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: AppColors.danger),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'This asset expired on ${_asset['expires_at']}. '
              'Do not use it in new materials.',
              style: TextStyle(color: AppColors.danger),
            ),
          ),
        ],
      ),
    );
  }

  Widget _preview(double height) {
    final type = _asset['asset_type'] as String?;
    Widget inner;

    if (_loadingFile) {
      inner = const Center(child: CircularProgressIndicator());
    } else if (_fileError != null) {
      inner = Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(_fileError!, textAlign: TextAlign.center),
        ),
      );
    } else if (type == 'image' && _signedUrl != null) {
      inner = Stack(
        fit: StackFit.expand,
        children: [
          MouseRegion(
            cursor: SystemMouseCursors.zoomIn,
            child: GestureDetector(
              onTap: _openViewer,
              child: Image.network(
                _signedUrl!,
                fit: BoxFit.contain,
                errorBuilder: (_, __, ___) => const Center(
                  child: Text('Preview could not be displayed.'),
                ),
              ),
            ),
          ),
          // Little hint in the corner
          Positioned(
            right: 12,
            bottom: 12,
            child: IgnorePointer(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                decoration: BoxDecoration(
                  color: const Color(0x8C000000),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.zoom_in, color: Colors.white, size: 18),
                    SizedBox(width: 6),
                    Text(
                      'Click to zoom',
                      style: TextStyle(color: Colors.white, fontSize: 12),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
    } else {
      inner = Center(
        child: Icon(
          type == 'video'
              ? Icons.videocam_outlined
              : Icons.description_outlined,
          size: 80,
          color: AppColors.accent,
        ),
      );
    }

    return SoftCard(
      padding: EdgeInsets.zero,
      child: Container(
        height: height,
        color: AppColors.blush.withValues(alpha: 0.35),
        child: inner,
      ),
    );
  }

  // "Open / Download" and "Share link & QR code" buttons.
  Widget _actions(bool wide) {
    final expiry = expiryOf(_asset['expires_at'] as String?);
    // Rule: only approved assets that have not expired may be shared.
    final canShare =
        _status == 'approved' && expiry.state != ExpiryState.expired;
    final shareBlockedReason = _status != 'approved'
        ? 'Only approved assets can be shared.'
        : 'Expired assets cannot be shared.';

    final download = FilledButton.icon(
      onPressed: _signedUrl == null ? null : () => _openUrlFor(_filePath),
      icon: const Icon(Icons.download),
      label: const Text('Open / Download'),
    );
    final share = OutlinedButton.icon(
      onPressed: canShare
          ? () => showShareSheet(
                context,
                filePath: _filePath,
                title: _asset['title'] as String,
              )
          : null,
      icon: const Icon(Icons.qr_code_2),
      label: const Text('Share link & QR code'),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (wide)
          Row(
            children: [
              Expanded(child: download),
              const SizedBox(width: 12),
              Expanded(child: share),
            ],
          )
        else ...[
          download,
          const SizedBox(height: 10),
          share,
        ],
        if (!canShare)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Text(
              shareBlockedReason,
              textAlign: TextAlign.center,
              style: _sub.copyWith(fontSize: 12),
            ),
          ),
      ],
    );
  }

  Widget _row(String label, String value) {
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SizedBox(width: 110, child: Text(label, style: _sub)),
              Expanded(child: Text(value, style: _value)),
            ],
          ),
        ),
        Divider(height: 1, color: AppColors.sand.withValues(alpha: 0.7)),
      ],
    );
  }

  Widget _expiryRow(Expiry expiry, String? date) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          SizedBox(width: 110, child: Text('Expires', style: _sub)),
          Expanded(
            child: expiry.state == ExpiryState.none
                ? Text('No expiry date', style: _value)
                : Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(date ?? '', style: _value),
                      ExpiryBadge(expiry),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  Widget _detailsCard() {
    final a = _asset;
    final expiry = expiryOf(a['expires_at'] as String?);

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

    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Details', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 8),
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
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(width: 110, child: Text('Status', style: _sub)),
              Expanded(
                child: widget.isAdmin
                    ? Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          for (final s in ['draft', 'approved', 'archived'])
                            _statusChoice(s),
                        ],
                      )
                    : Align(
                        alignment: Alignment.centerLeft,
                        child: _statusBadge(_status),
                      ),
              ),
            ],
          ),
          if (!widget.isAdmin)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Only admins can change the status.',
                style: _sub.copyWith(fontSize: 12),
              ),
            ),
        ],
      ),
    );
  }

  Widget _paletteCard() {
    final palette = ((_asset['palette'] as List?) ?? []).cast<String>();

    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Colour palette',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 12),
          if (palette.isEmpty)
            Text('No colours detected yet.', style: _sub)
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
                                color: AppColors.surface,
                                width: 3,
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x33000000),
                                  blurRadius: 8,
                                  offset: Offset(0, 3),
                                ),
                              ],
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
            Text(
              'Tap a colour to copy its code.',
              style: _sub.copyWith(fontSize: 12),
            ),
          ],
          if (widget.isAdmin) ...[
            const SizedBox(height: 14),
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
      ),
    );
  }

  // One step of the version timeline: a dot on a vertical line, with the
  // version number and date next to it.
  Widget _versionRow(
    Map<String, dynamic> v, {
    required bool first,
    required bool last,
  }) {
    final isCurrent = v['file_path'] == _filePath;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SizedBox(
            width: 30,
            child: Column(
              children: [
                Container(
                  width: 2,
                  height: 14,
                  color: first ? Colors.transparent : AppColors.sand,
                ),
                Container(
                  width: 16,
                  height: 16,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: isCurrent ? AppColors.maroon : AppColors.surface,
                    border: Border.all(
                      color: isCurrent
                          ? AppColors.accent
                          : AppColors.rose.withValues(alpha: 0.6),
                      width: 2.5,
                    ),
                    boxShadow: isCurrent ? AppStyle.glowShadow : null,
                  ),
                ),
                Expanded(
                  child: Container(
                    width: 2,
                    color: last ? Colors.transparent : AppColors.sand,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Version ${v['version_no']}', style: _value),
                        Text(
                          (v['created_at'] as String?)?.substring(0, 10) ?? '',
                          style: _sub.copyWith(fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  if (isCurrent)
                    Container(
                      margin: const EdgeInsets.only(right: 4),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.blush,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        'Current',
                        style: GoogleFonts.poppins(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppColors.accent,
                        ),
                      ),
                    ),
                  IconButton(
                    icon: const Icon(Icons.open_in_new, size: 20),
                    tooltip: 'Open this version',
                    onPressed: () => _openUrlFor(v['file_path'] as String),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _versionCard() {
    Widget content;

    if (_loadingVersions) {
      content = const Padding(
        padding: EdgeInsets.all(12),
        child: Center(child: CircularProgressIndicator()),
      );
    } else if (_versions.isEmpty) {
      content = Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Text('No version history recorded yet.', style: _sub),
      );
    } else {
      content = Column(
        children: [
          for (var i = 0; i < _versions.length; i++)
            _versionRow(
              _versions[i],
              first: i == 0,
              last: i == _versions.length - 1,
            ),
        ],
      );
    }

    return _card(
      Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Version history',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 4),
          content,
          const SizedBox(height: 10),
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
            Text(
              'Only admins can upload a new version.',
              style: _sub.copyWith(fontSize: 12),
            ),
        ],
      ),
    );
  }

  Widget _deleteButton() {
    return OutlinedButton.icon(
      onPressed: _deleting ? null : _confirmDelete,
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.danger,
        side: BorderSide(color: AppColors.danger, width: 1.5),
      ),
      icon: _deleting
          ? const SizedBox(
              height: 18,
              width: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.delete_outline),
      label: Text(_deleting ? 'Deleting...' : 'Delete asset'),
    );
  }

  // ---------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final expiry = expiryOf(_asset['expires_at'] as String?);
    final isImage = (_asset['asset_type'] as String?) == 'image';

    return AppShell(
      items: [
        const NavItem(Icons.photo_library_outlined, 'Library'),
        if (widget.isAdmin) const NavItem(Icons.bar_chart, 'Dashboard'),
        if (widget.isAdmin)
          const NavItem(Icons.category_outlined, 'Brands & campaigns'),
      ],
      selected: 0,
      onSelect: (i) {
        // Grab the navigator first, because this page closes itself.
        final nav = Navigator.of(context);
        if (i == 0) {
          nav.pop(); // back to the library
        } else if (i == 1) {
          nav.popUntil((route) => route.isFirst);
          nav.push(
            MaterialPageRoute(
              builder: (_) =>
                  DashboardScreen(name: widget.name, role: widget.role),
            ),
          );
        } else if (i == 2) {
          nav.popUntil((route) => route.isFirst);
          nav.push(
            MaterialPageRoute(
              builder: (_) => ManageScreen(name: widget.name, role: widget.role),
            ),
          );
        }
      },
      name: widget.name,
      role: widget.role,
      onUpload: _openUpload,
      onLogout: _logout,
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 860;

                // Left: the picture and its buttons.
                final left = <Widget>[
                  _preview(wide ? 440 : 280),
                  _actions(wide),
                ];

                // Right: all the information.
                final right = <Widget>[
                  _detailsCard(),
                  if (isImage) _paletteCard(),
                  _versionCard(),
                  if (widget.isAdmin) _deleteButton(),
                ];

                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _header(),
                    const SizedBox(height: 16),
                    if (expiry.state == ExpiryState.expired) ...[
                      _expiredBanner(),
                      const SizedBox(height: 16),
                    ],
                    if (wide)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: _spaced(_stagger(left), gap: 14),
                            ),
                          ),
                          const SizedBox(width: 20),
                          Expanded(
                            flex: 5,
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: _spaced(_stagger(right)),
                            ),
                          ),
                        ],
                      )
                    else
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: _spaced(_stagger([...left, ...right])),
                      ),
                  ],
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}