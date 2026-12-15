import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app_shell.dart';
import '../expiry.dart';
import '../theme.dart';
import 'calendar_screen.dart';
import 'dashboard_screen.dart';
import 'manage_screen.dart';
import 'upload_screen.dart';

// ---------------------------------------------------------------------------
// Creative Request Centre
// Departments ask for posters, social graphics, banners and campaign visuals.
// Requests are saved in the Supabase table "creative_requests".
// ---------------------------------------------------------------------------

const _statuses = ['submitted', 'in_progress', 'in_review', 'delivered'];

const _departments = [
  'Marketing',
  'Sales',
  'HR',
  'Events',
  'Product',
  'Finance',
  'Other',
];

const _materialTypes = [
  'Poster',
  'Social media graphic',
  'Banner',
  'Campaign visual',
  'Other',
];

String _statusLabel(String s) {
  switch (s) {
    case 'in_progress':
      return 'In progress';
    case 'in_review':
      return 'In review';
    case 'delivered':
      return 'Delivered';
    default:
      return 'Submitted';
  }
}

Color _statusColor(String s) {
  switch (s) {
    case 'in_progress':
      return AppColors.amber;
    case 'in_review':
      return AppColors.brown;
    case 'delivered':
      return AppColors.approved;
    default:
      return AppColors.archived;
  }
}

class CreativeRequestsScreen extends StatefulWidget {
  // Passed in so the sidebar can show who is logged in.
  final String name;
  final String role;

  const CreativeRequestsScreen({super.key, this.name = '', this.role = ''});

  @override
  State<CreativeRequestsScreen> createState() => _CreativeRequestsScreenState();
}

class _CreativeRequestsScreenState extends State<CreativeRequestsScreen> {
  final _client = Supabase.instance.client;

  List<Map<String, dynamic>> _requests = [];
  List<String> _assetTitles = []; // for the "related asset" dropdown
  String? _filter; // null = show all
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
      final rows = await _client
          .from('creative_requests')
          .select()
          .order('created_at', ascending: false);

      // Asset titles for the form (nice to have, but optional).
      final titles = <String>[];
      try {
        final assets = await _client.from('assets').select('title');
        for (final a in assets) {
          final t = a['title'];
          if (t is String && t.isNotEmpty) titles.add(t);
        }
        titles.sort();
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _requests = List<Map<String, dynamic>>.from(rows);
        _assetTitles = titles;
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

  List<Map<String, dynamic>> get _visible => _filter == null
      ? _requests
      : _requests.where((r) => r['status'] == _filter).toList();

  int _count(String? status) => status == null
      ? _requests.length
      : _requests.where((r) => r['status'] == status).length;

  // ---------------------------------------------------------------------
  // Actions
  // ---------------------------------------------------------------------

  void _snack(String message) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(message)),
    );
  }

  Future<void> _openForm() async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      constraints: const BoxConstraints(maxWidth: 640),
      builder: (_) => _RequestForm(assetTitles: _assetTitles),
    );
    if (saved == true) {
      await _load();
      if (mounted) _snack('Request sent to the creative team.');
    }
  }

  Future<void> _changeStatus(Map<String, dynamic> r, String status) async {
    if (r['status'] == status) return;
    try {
      final rows = await _client
          .from('creative_requests')
          .update({'status': status})
          .eq('id', r['id'])
          .select();
      if (!mounted) return;
      if (rows.isEmpty) {
        _snack('Only admins can change a request\'s status.');
      } else {
        await _load();
      }
    } catch (e) {
      if (mounted) _snack('Could not update the status: $e');
    }
  }

  Future<void> _openUpload() async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const UploadScreen()),
    );
    if (mounted) _load(); // new assets may have been added
  }

  Future<void> _logout() async {
    await _client.auth.signOut();
    if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
  }

  // ---------------------------------------------------------------------
  // Pieces of the screen
  // ---------------------------------------------------------------------

  TextStyle get _sub =>
      GoogleFonts.poppins(fontSize: 13, color: AppColors.muted);

  Widget _header() {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Creative Requests',
                style: GoogleFonts.playfairDisplay(
                  fontSize: 32,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Ask for posters, social graphics, banners and campaign visuals.',
                style: GoogleFonts.poppins(
                    fontSize: 15, color: AppColors.muted),
              ),
              const SizedBox(height: 12),
              Container(
                width: 56,
                height: 3,
                decoration: BoxDecoration(
                  color: AppColors.accent,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 12),
        FilledButton.icon(
          onPressed: _openForm,
          icon: const Icon(Icons.add, size: 18),
          label: const Text('New request'),
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 46),
            padding: const EdgeInsets.symmetric(horizontal: 20),
          ),
        ),
      ],
    );
  }

  Widget _filters() {
    Widget chip(String label, String? status) {
      return ChoiceChip(
        label: Text('$label (${_count(status)})'),
        selected: _filter == status,
        showCheckmark: false,
        onSelected: (_) => setState(() => _filter = status),
      );
    }

    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        chip('All', null),
        for (final s in _statuses) chip(_statusLabel(s), s),
      ],
    );
  }

  Widget _meta(IconData icon, String text, {Color? color}) {
    final c = color ?? AppColors.muted;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 16, color: color ?? AppColors.rose),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            text,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.poppins(fontSize: 12.5, color: c),
          ),
        ),
      ],
    );
  }

  Widget _statusPill(Map<String, dynamic> r) {
    final status = (r['status'] as String?) ?? 'submitted';
    final isAdmin = widget.role == 'admin';

    final pill = Container(
      padding: EdgeInsets.fromLTRB(14, 6, isAdmin ? 8 : 14, 6),
      decoration: BoxDecoration(
        color: _statusColor(status),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _statusLabel(status),
            style: GoogleFonts.poppins(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (isAdmin) ...[
            const SizedBox(width: 2),
            const Icon(Icons.arrow_drop_down, color: Colors.white, size: 20),
          ],
        ],
      ),
    );

    // Only admins can move a request between stages.
    // Everyone else just sees the current status.
    if (!isAdmin) return pill;

    return PopupMenuButton<String>(
      tooltip: 'Change status',
      onSelected: (s) => _changeStatus(r, s),
      itemBuilder: (_) => [
        for (final s in _statuses)
          PopupMenuItem<String>(value: s, child: Text(_statusLabel(s))),
      ],
      child: pill,
    );
  }

  Widget _requestCard(Map<String, dynamic> r, double width) {
    final status = (r['status'] as String?) ?? 'submitted';
    final urgent = r['urgent'] == true;
    final deadline = DateTime.tryParse('${r['deadline']}');
    final today = DateTime.now();
    final overdue = deadline != null &&
        status != 'delivered' &&
        deadline.isBefore(DateTime(today.year, today.month, today.day));
    final asset = r['linked_asset'] as String?;

    return SizedBox(
      width: width,
      child: SoftCard(
        hoverLift: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Text(
                    '${r['title']}',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (urgent)
                  Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: Icon(Icons.priority_high,
                        color: AppColors.danger, size: 20),
                  ),
              ],
            ),
            const SizedBox(height: 2),
            Text('${r['department']} - ${r['material_type']}', style: _sub),
            const SizedBox(height: 10),
            Text(
              '${r['brief']}',
              style: GoogleFonts.poppins(
                  fontSize: 13.5, height: 1.4, color: AppColors.ink),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                if (deadline != null)
                  _meta(
                    Icons.event_outlined,
                    overdue
                        ? 'Overdue - was due ${dateToIso(deadline)}'
                        : 'Due ${dateToIso(deadline)}',
                    color: overdue ? AppColors.danger : null,
                  ),
                if (asset != null && asset.isNotEmpty)
                  _meta(Icons.folder_open_outlined, asset),
              ],
            ),
            const SizedBox(height: 14),
            _statusPill(r),
          ],
        ),
      ),
    );
  }

  Widget _empty() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 40),
      child: Center(
        child: Column(
          children: [
            Icon(Icons.brush_outlined, size: 44, color: AppColors.accent),
            const SizedBox(height: 10),
            Text(
              _filter == null
                  ? 'No requests yet'
                  : 'Nothing is ${_statusLabel(_filter!).toLowerCase()} right now',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 4),
            Text('Tap "New request" to ask for a new visual.', style: _sub),
          ],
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
          child: Text(
            'Could not load requests. Check that the creative_requests '
            'table exists in Supabase.\n\n$_error',
          ),
        ),
      );
    }

    final items = _visible;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 96),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1100),
          child: LayoutBuilder(
            builder: (context, constraints) {
              final w = constraints.maxWidth;
              final cols = w >= 800 ? 2 : 1;
              const gap = 16.0;
              final cardWidth = (w - gap * (cols - 1)) / cols;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(),
                  const SizedBox(height: 24),
                  _filters(),
                  const SizedBox(height: 18),
                  if (items.isEmpty)
                    _empty()
                  else
                    Wrap(
                      spacing: gap,
                      runSpacing: gap,
                      children: [
                        for (final r in items) _requestCard(r, cardWidth),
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
    final isAdmin = widget.role == 'admin';
    // Admins see every page. Everyone else sees the Library and this page.
    final items = <NavItem>[
      const NavItem(Icons.photo_library_outlined, 'Library'),
      if (isAdmin) const NavItem(Icons.bar_chart, 'Dashboard'),
      if (isAdmin) const NavItem(Icons.category_outlined, 'Brands & campaigns'),
      const NavItem(Icons.brush_outlined, 'Creative requests'),
      const NavItem(Icons.calendar_month_outlined, 'Content calendar'),
    ];

    return AppShell(
      items: items,
      selected: items.indexWhere((e) => e.label == 'Creative requests'),
      onSelect: (i) {
        // Grab the navigator first, because this page closes itself.
        final nav = Navigator.of(context);
        final label = items[i].label;
        if (label == 'Library') {
          nav.popUntil((route) => route.isFirst);
        } else if (label == 'Dashboard') {
          nav.popUntil((route) => route.isFirst);
          nav.push(
            MaterialPageRoute(
              builder: (_) =>
                  DashboardScreen(name: widget.name, role: widget.role),
            ),
          );
        } else if (label == 'Brands & campaigns') {
          nav.popUntil((route) => route.isFirst);
          nav.push(
            MaterialPageRoute(
              builder: (_) =>
                  ManageScreen(name: widget.name, role: widget.role),
            ),
          );
        } else if (label == 'Content calendar') {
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

// ---------------------------------------------------------------------------
// The "New request" form (opens as a bottom sheet)
// ---------------------------------------------------------------------------

class _RequestForm extends StatefulWidget {
  final List<String> assetTitles;

  const _RequestForm({required this.assetTitles});

  @override
  State<_RequestForm> createState() => _RequestFormState();
}

class _RequestFormState extends State<_RequestForm> {
  final _client = Supabase.instance.client;
  final _titleController = TextEditingController();
  final _briefController = TextEditingController();

  String? _department;
  String? _material;
  String? _asset;
  DateTime? _deadline;
  bool _urgent = false;
  bool _saving = false;
  String? _error;

  @override
  void dispose() {
    _titleController.dispose();
    _briefController.dispose();
    super.dispose();
  }

  Future<void> _pickDeadline() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _deadline ?? now.add(const Duration(days: 7)),
      firstDate: now,
      lastDate: DateTime(now.year + 2),
    );
    if (picked != null) setState(() => _deadline = picked);
  }

  Future<void> _submit() async {
    if (_titleController.text.trim().isEmpty) {
      setState(() => _error = 'Please enter a title.');
      return;
    }
    if (_department == null) {
      setState(() => _error = 'Please choose a department.');
      return;
    }
    if (_material == null) {
      setState(() => _error = 'Please choose what you need.');
      return;
    }
    if (_briefController.text.trim().isEmpty) {
      setState(() => _error = 'Please describe what you need in the brief.');
      return;
    }
    if (_deadline == null) {
      setState(() => _error = 'Please choose a deadline.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await _client.from('creative_requests').insert({
        'title': _titleController.text.trim(),
        'department': _department,
        'material_type': _material,
        'brief': _briefController.text.trim(),
        'deadline': dateToIso(_deadline!),
        'linked_asset': (_asset == null || _asset!.isEmpty) ? null : _asset,
        'urgent': _urgent,
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Could not send the request: $e';
          _saving = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Padding(
        // Keeps the form above the keyboard.
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'New creative request',
                style: GoogleFonts.playfairDisplay(
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _titleController,
                decoration: const InputDecoration(
                  labelText: 'Title',
                  helperText: 'A short name, e.g. "Hari Raya banner".',
                ),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _department,
                decoration: const InputDecoration(labelText: 'Department'),
                items: [
                  for (final d in _departments)
                    DropdownMenuItem<String>(value: d, child: Text(d)),
                ],
                onChanged: (v) => setState(() => _department = v),
              ),
              const SizedBox(height: 16),
              DropdownButtonFormField<String>(
                initialValue: _material,
                decoration: const InputDecoration(labelText: 'What do you need?'),
                items: [
                  for (final m in _materialTypes)
                    DropdownMenuItem<String>(value: m, child: Text(m)),
                ],
                onChanged: (v) => setState(() => _material = v),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: _briefController,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Brief',
                  helperText:
                      'Size, message, audience and where it will be used.',
                  alignLabelWithHint: true,
                ),
              ),
              if (widget.assetTitles.isNotEmpty) ...[
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _asset,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Related asset (optional)',
                    helperText: 'Pick an asset from the library to build on.',
                  ),
                  items: [
                    const DropdownMenuItem<String>(
                        value: '', child: Text('None')),
                    for (final t in widget.assetTitles)
                      DropdownMenuItem<String>(
                        value: t,
                        child: Text(t, overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => _asset = v),
                ),
              ],
              const SizedBox(height: 16),
              InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: _pickDeadline,
                child: InputDecorator(
                  decoration: const InputDecoration(
                    labelText: 'Deadline',
                    prefixIcon: Icon(Icons.event_outlined),
                  ),
                  child: Text(
                    _deadline == null
                        ? 'Choose a date'
                        : dateToIso(_deadline!),
                  ),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Mark as urgent'),
                value: _urgent,
                activeThumbColor: AppColors.maroon,
                onChanged: (v) => setState(() => _urgent = v),
              ),
              if (_error != null) ...[
                const SizedBox(height: 8),
                ErrorBanner(_error!),
              ],
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: _saving ? null : () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    flex: 2,
                    child: FilledButton(
                      onPressed: _saving ? null : _submit,
                      child: Text(_saving ? 'Sending...' : 'Send request'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}