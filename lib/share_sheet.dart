import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'expiry.dart';
import 'theme.dart';

/// Opens a bottom sheet where the user can create a temporary share link
/// (and QR code) for a file in the private storage bucket.
Future<void> showShareSheet(
  BuildContext context, {
  required String filePath,
  required String title,
}) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    backgroundColor: Colors.white,
    builder: (_) => _ShareSheet(filePath: filePath, title: title),
  );
}

class _ShareSheet extends StatefulWidget {
  final String filePath;
  final String title;

  const _ShareSheet({required this.filePath, required this.title});

  @override
  State<_ShareSheet> createState() => _ShareSheetState();
}

class _ShareSheetState extends State<_ShareSheet> {
  final _client = Supabase.instance.client;

  // How long a link stays valid, in seconds
  static const _options = <String, int>{
    '1 hour': 3600,
    '1 day': 86400,
    '7 days': 604800,
  };

  String _choice = '1 day';
  String? _url;
  DateTime? _validUntil;
  bool _busy = false;
  String? _error;

  Future<void> _generate() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final seconds = _options[_choice]!;
      final url = await _client.storage
          .from('assets')
          .createSignedUrl(widget.filePath, seconds);
      if (!mounted) return;
      setState(() {
        _url = url;
        _validUntil = DateTime.now().add(Duration(seconds: seconds));
      });
    } catch (e) {
      if (mounted) {
        setState(() => _error = 'Could not create the link: $e');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _copy() async {
    if (_url == null) return;
    await Clipboard.setData(ClipboardData(text: _url!));
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Link copied.')),
    );
  }

  String _format(DateTime d) {
    final h = d.hour.toString().padLeft(2, '0');
    final m = d.minute.toString().padLeft(2, '0');
    return '${dateToIso(d)} $h:$m';
  }

  @override
  Widget build(BuildContext context) {
    final bottom = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(24, 0, 24, 24 + bottom),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Share "${widget.title}"',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            const Text(
              'Anyone with the link or QR code can open this file until '
              'the link expires.',
              style: TextStyle(color: Colors.black54, fontSize: 13),
            ),
            const SizedBox(height: 16),
            const Text(
              'Link is valid for',
              style: TextStyle(fontWeight: FontWeight.w600),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                for (final label in _options.keys)
                  ChoiceChip(
                    label: Text(label),
                    selected: _choice == label,
                    onSelected: _busy
                        ? null
                        : (_) => setState(() {
                              _choice = label;
                              _url = null; // old link no longer matches
                            }),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            FilledButton.icon(
              onPressed: _busy ? null : _generate,
              icon: _busy
                  ? const SizedBox(
                      height: 18,
                      width: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Icon(Icons.link),
              label: Text(_url == null ? 'Create link' : 'Create new link'),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: 12),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
            if (_url != null) ...[
              const SizedBox(height: 20),
              Center(
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: AppColors.sand, width: 2),
                  ),
                  child: QrImageView(
                    data: _url!,
                    version: QrVersions.auto,
                    size: 260,
                    backgroundColor: Colors.white,
                    errorCorrectionLevel: QrErrorCorrectLevel.L,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Center(
                child: Text(
                  'Valid until ${_format(_validUntil!)}',
                  style: const TextStyle(color: Colors.black54, fontSize: 12),
                ),
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: _copy,
                icon: const Icon(Icons.copy),
                label: const Text('Copy link'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}