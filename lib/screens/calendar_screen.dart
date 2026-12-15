import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app_shell.dart';
import '../theme.dart';
import 'creative_requests_screen.dart';
import 'dashboard_screen.dart';
import 'manage_screen.dart';
import 'upload_screen.dart';

// ---------------------------------------------------------------------------
// Content Calendar & Publishing Planner
// Plan when approved assets go live on each platform.
// Plans are saved in the Supabase table "content_plans".
// ---------------------------------------------------------------------------

const _platforms = [
  'Instagram',
  'Facebook',
  'TikTok',
  'LinkedIn',
  'X',
  'YouTube',
  'Website',
  'Newsletter',
];

const _planStatuses = ['planned', 'published', 'cancelled'];

const _monthNames = [
  'January', 'February', 'March', 'April', 'May', 'June',
  'July', 'August', 'September', 'October', 'November', 'December',
];

const _shortDays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

const _fullDays = [
  'Monday', 'Tuesday', 'Wednesday', 'Thursday',
  'Friday', 'Saturday', 'Sunday',
];

Color _platformColor(String platform) {
  switch (platform) {
    case 'Instagram':
      return const Color(0xFFC13584);
    case 'Facebook':
      return const Color(0xFF1877F2);
    case 'TikTok':
      return const Color(0xFF00A3A3);
    case 'LinkedIn':
      return const Color(0xFF0A66C2);
    case 'X':
      return const Color(0xFF6B6B6B);
    case 'YouTube':
      return const Color(0xFFD32F2F);
    case 'Website':
      return AppColors.brown;
    default:
      return AppColors.amber; // Newsletter and anything else
  }
}

String _planStatusLabel(String s) {
  switch (s) {
    case 'published':
      return 'Published';
    case 'cancelled':
      return 'Cancelled';
    default:
      return 'Planned';
  }
}

Color _planStatusColor(String s) {
  switch (s) {
    case 'published':
      return AppColors.approved;
    case 'cancelled':
      return AppColors.archived;
    default:
      return AppColors.rose;
  }
}

// Turns a date into a text key like 2026-12-10, used to group plans by day.
String _key(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String _clock(DateTime d) =>
    '${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';

String _prettyDate(DateTime d) =>
    '${_fullDays[d.weekday - 1]}, ${d.day} ${_monthNames[d.month - 1]} ${d.year}';

class ContentCalendarScreen extends StatefulWidget {
  // Passed in so the sidebar can show who is logged in.
  final String name;
  final String role;

  const ContentCalendarScreen({super.key, this.name = '', this.role = ''});

  @override
  State<ContentCalendarScreen> createState() => _ContentCalendarScreenState();
}

class _ContentCalendarScreenState extends State<ContentCalendarScreen> {
  final _client = Supabase.instance.client;

  late DateTime _month; // the first day of the month being shown
  late DateTime _selected; // the day whose posts are listed

  List<Map<String, dynamic>> _plans = [];
  List<Map<String, dynamic>> _approved = []; // approved assets to choose from
  bool _loading = true;
  String? _error;

  bool get _isAdmin => widget.role == 'admin';

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
    _selected = DateTime(now.year, now.month, now.day);
    _load();
  }

  // ---------------------------------------------------------------------
  // Data
  // ---------------------------------------------------------------------

  Future<void> _load() async {
    try {
      final plans =
          await _client.from('content_plans').select().order('scheduled_at');

      // Only approved assets can be planned for publishing.
      var approved = <Map<String, dynamic>>[];
      try {
        final rows = await _client
            .from('assets')
            .select('id, title, expires_at')
            .eq('status', 'approved')
            .order('title');
        approved = List<Map<String, dynamic>>.from(rows);
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _plans = List<Map<String, dynamic>>.from(plans);
        _approved = approved;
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

  DateTime _when(Map<String, dynamic> p) =>
      DateTime.parse('${p['scheduled_at']}').toLocal();

  // All plans grouped by the day they are scheduled for.
  Map<String, List<Map<String, dynamic>>> get _byDay {
    final map = <String, List<Map<String, dynamic>>>{};
    for (final p in _plans) {
      map.putIfAbsent(_key(_when(p)), () => []).add(p);
    }
    return map;
  }

  int get _plannedThisMonth => _plans.where((p) {
        final w = _when(p);
        return p['status'] == 'planned' &&
            w.year == _month.year &&
            w.month == _month.month;
      }).length;

  bool _canDelete(Map<String, dynamic> p) {
    if (_isAdmin) return true;
    final mine = p['created_by'] == _client.auth.currentUser?.id;
    return mine && p['status'] == 'planned';
  }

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
      builder: (_) => _PlanForm(approved: _approved, initialDate: _selected),
    );
    if (saved == true) {
      await _load();
      if (mounted) _snack('Post added to the calendar.');
    }
  }

  Future<void> _setStatus(Map<String, dynamic> p, String status) async {
    if (p['status'] == status) return;
    try {
      final rows = await _client
          .from('content_plans')
          .update({'status': status})
          .eq('id', p['id'])
          .select();
      if (!mounted) return;
      if (rows.isEmpty) {
        _snack('Only admins can change a post\'s status.');
      } else {
        await _load();
      }
    } catch (e) {
      if (mounted) _snack('Could not update the status: $e');
    }
  }

  Future<void> _delete(Map<String, dynamic> p) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Remove this post?'),
        content: Text(
          'Remove "${p['asset_title']}" on ${p['platform']} from the calendar?',
        ),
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
            child: const Text('Remove'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final rows = await _client
          .from('content_plans')
          .delete()
          .eq('id', p['id'])
          .select();
      if (!mounted) return;
      if (rows.isEmpty) {
        _snack('You are not allowed to remove this post.');
      } else {
        await _load();
      }
    } catch (e) {
      if (mounted) _snack('Could not remove the post: $e');
    }
  }

  Future<void> _openUpload() async {
    await Navigator.push<bool>(
      context,
      MaterialPageRoute(builder: (_) => const UploadScreen()),
    );
    if (mounted) _load(); // new approved assets may be available
  }

  Future<void> _logout() async {
    await _client.auth.signOut();
    if (mounted) Navigator.of(context).popUntil((route) => route.isFirst);
  }

  void _changeMonth(int delta) {
    setState(() => _month = DateTime(_month.year, _month.month + delta));
  }

  void _goToday() {
    final now = DateTime.now();
    setState(() {
      _month = DateTime(now.year, now.month);
      _selected = DateTime(now.year, now.month, now.day);
    });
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
                'Content Calendar',
                style: GoogleFonts.playfairDisplay(
                  fontSize: 32,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Plan when approved assets go live on each platform.',
                style:
                    GoogleFonts.poppins(fontSize: 15, color: AppColors.muted),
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
          label: const Text('Plan a post'),
          style: FilledButton.styleFrom(
            minimumSize: const Size(0, 46),
            padding: const EdgeInsets.symmetric(horizontal: 20),
          ),
        ),
      ],
    );
  }

  Widget _monthBar() {
    return Row(
      children: [
        IconButton(
          icon: const Icon(Icons.chevron_left),
          tooltip: 'Previous month',
          onPressed: () => _changeMonth(-1),
        ),
        Expanded(
          child: Column(
            children: [
              Text(
                '${_monthNames[_month.month - 1]} ${_month.year}',
                style: GoogleFonts.playfairDisplay(
                  fontSize: 22,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
              Text('$_plannedThisMonth planned this month', style: _sub),
            ],
          ),
        ),
        IconButton(
          icon: const Icon(Icons.chevron_right),
          tooltip: 'Next month',
          onPressed: () => _changeMonth(1),
        ),
        TextButton(onPressed: _goToday, child: const Text('Today')),
      ],
    );
  }

  Widget _weekdayRow() {
    return Row(
      children: [
        for (final d in _shortDays)
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  d,
                  style: GoogleFonts.poppins(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppColors.muted,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }

  Widget _dayCell(int? day, Map<String, List<Map<String, dynamic>>> byDay) {
    if (day == null) return const SizedBox(height: 64);

    final date = DateTime(_month.year, _month.month, day);
    final plans = byDay[_key(date)] ?? [];
    final selected = _key(date) == _key(_selected);
    final today = _key(date) == _key(DateTime.now());

    // One dot per platform used that day (up to 3), then a "+n" if there are more.
    final platformsUsed = <String>[];
    for (final p in plans) {
      final name = '${p['platform']}';
      if (!platformsUsed.contains(name)) platformsUsed.add(name);
    }

    return Padding(
      padding: const EdgeInsets.all(2.5),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => setState(() => _selected = date),
        child: Container(
          height: 59,
          padding: const EdgeInsets.fromLTRB(4, 6, 4, 4),
          decoration: BoxDecoration(
            color: selected ? AppColors.maroon : AppColors.surface,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: today && !selected ? AppColors.accent : AppColors.sand,
              width: today && !selected ? 1.8 : 1,
            ),
          ),
          child: Column(
            children: [
              Text(
                '$day',
                style: GoogleFonts.poppins(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : AppColors.ink,
                ),
              ),
              const Spacer(),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  for (final name in platformsUsed.take(3))
                    Container(
                      width: 8,
                      height: 8,
                      margin: const EdgeInsets.symmetric(horizontal: 1.5),
                      decoration: BoxDecoration(
                        color: _platformColor(name),
                        shape: BoxShape.circle,
                        border: selected
                            ? Border.all(color: Colors.white, width: 1)
                            : null,
                      ),
                    ),
                  if (platformsUsed.length > 3)
                    Text(
                      '+${platformsUsed.length - 3}',
                      style: TextStyle(
                        fontSize: 9,
                        color: selected ? Colors.white : AppColors.muted,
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

  Widget _calendarCard() {
    final byDay = _byDay;
    final first = DateTime(_month.year, _month.month, 1);
    final daysInMonth = DateTime(_month.year, _month.month + 1, 0).day;
    final lead = first.weekday - 1; // Monday is the first column
    final rowCount = ((lead + daysInMonth) / 7).ceil();

    return SoftCard(
      padding: const EdgeInsets.all(14),
      child: Column(
        children: [
          _monthBar(),
          const SizedBox(height: 4),
          _weekdayRow(),
          for (var r = 0; r < rowCount; r++)
            Row(
              children: [
                for (var c = 0; c < 7; c++)
                  Expanded(
                    child: Builder(
                      builder: (_) {
                        final day = r * 7 + c - lead + 1;
                        final valid = day >= 1 && day <= daysInMonth;
                        return _dayCell(valid ? day : null, byDay);
                      },
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _statusPill(Map<String, dynamic> p) {
    final status = (p['status'] as String?) ?? 'planned';

    final pill = Container(
      padding: EdgeInsets.fromLTRB(12, 5, _isAdmin ? 6 : 12, 5),
      decoration: BoxDecoration(
        color: _planStatusColor(status),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            _planStatusLabel(status),
            style: GoogleFonts.poppins(
              color: Colors.white,
              fontSize: 12,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (_isAdmin)
            const Icon(Icons.arrow_drop_down, color: Colors.white, size: 18),
        ],
      ),
    );

    // Only admins can mark a post as published or cancelled.
    if (!_isAdmin) return pill;

    return PopupMenuButton<String>(
      tooltip: 'Change status',
      onSelected: (s) => _setStatus(p, s),
      itemBuilder: (_) => [
        for (final s in _planStatuses)
          PopupMenuItem<String>(value: s, child: Text(_planStatusLabel(s))),
      ],
      child: pill,
    );
  }

  Widget _planCard(Map<String, dynamic> p) {
    final when = _when(p);
    final status = (p['status'] as String?) ?? 'planned';
    final platform = '${p['platform']}';
    final color = _platformColor(platform);
    final late = status == 'planned' && when.isBefore(DateTime.now());
    final caption = (p['caption'] as String?) ?? '';

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: SoftCard(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: color.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    platform,
                    style: GoogleFonts.poppins(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: color,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Icon(Icons.schedule, size: 16, color: AppColors.rose),
                const SizedBox(width: 4),
                Text(_clock(when), style: _sub),
                const Spacer(),
                if (_canDelete(p))
                  IconButton(
                    icon: const Icon(Icons.delete_outline, size: 20),
                    tooltip: 'Remove from calendar',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _delete(p),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              '${p['asset_title']}',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            if (caption.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                caption,
                style: GoogleFonts.poppins(
                    fontSize: 13.5, height: 1.4, color: AppColors.ink),
              ),
            ],
            const SizedBox(height: 12),
            Row(
              children: [
                _statusPill(p),
                if (late) ...[
                  const SizedBox(width: 10),
                  Icon(Icons.warning_amber_rounded,
                      size: 18, color: AppColors.danger),
                  const SizedBox(width: 4),
                  Text(
                    'Past its time and not published',
                    style: GoogleFonts.poppins(
                        fontSize: 12, color: AppColors.danger),
                  ),
                ],
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _dayPanel() {
    final items = _byDay[_key(_selected)] ?? [];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          _prettyDate(_selected),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 2),
        Text(
          items.isEmpty
              ? 'Nothing planned for this day.'
              : '${items.length} ${items.length == 1 ? 'post' : 'posts'} planned.',
          style: _sub,
        ),
        const SizedBox(height: 14),
        if (items.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 24),
            child: Column(
              children: [
                Icon(Icons.event_available_outlined,
                    size: 40, color: AppColors.accent),
                const SizedBox(height: 8),
                Text('Tap "Plan a post" to schedule an approved asset.',
                    textAlign: TextAlign.center, style: _sub),
              ],
            ),
          )
        else
          for (final p in items) _planCard(p),
      ],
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
            'Could not load the calendar. Check that the content_plans '
            'table exists in Supabase.\n\n$_error',
          ),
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
              final wide = constraints.maxWidth >= 900;

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _header(),
                  const SizedBox(height: 24),
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(flex: 6, child: _calendarCard()),
                        const SizedBox(width: 20),
                        Expanded(flex: 5, child: _dayPanel()),
                      ],
                    )
                  else ...[
                    _calendarCard(),
                    const SizedBox(height: 20),
                    _dayPanel(),
                  ],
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
    // Admins see every page. Everyone else sees the pages open to all.
    final items = <NavItem>[
      const NavItem(Icons.photo_library_outlined, 'Library'),
      if (_isAdmin) const NavItem(Icons.bar_chart, 'Dashboard'),
      if (_isAdmin) const NavItem(Icons.category_outlined, 'Brands & campaigns'),
      const NavItem(Icons.brush_outlined, 'Creative requests'),
      const NavItem(Icons.calendar_month_outlined, 'Content calendar'),
    ];

    return AppShell(
      items: items,
      selected: items.length - 1,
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
        } else if (label == 'Creative requests') {
          nav.popUntil((route) => route.isFirst);
          nav.push(
            MaterialPageRoute(
              builder: (_) => CreativeRequestsScreen(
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
// The "Plan a post" form (opens as a bottom sheet)
// ---------------------------------------------------------------------------

class _PlanForm extends StatefulWidget {
  final List<Map<String, dynamic>> approved;
  final DateTime initialDate;

  const _PlanForm({required this.approved, required this.initialDate});

  @override
  State<_PlanForm> createState() => _PlanFormState();
}

class _PlanFormState extends State<_PlanForm> {
  final _client = Supabase.instance.client;
  final _captionController = TextEditingController();

  String? _assetId;
  String? _platform;
  late DateTime _date;
  TimeOfDay _time = const TimeOfDay(hour: 9, minute: 0);
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    _date = widget.initialDate.isBefore(today) ? today : widget.initialDate;
  }

  @override
  void dispose() {
    _captionController.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date,
      firstDate: DateTime(now.year, now.month, now.day),
      lastDate: DateTime(now.year + 2),
    );
    if (picked != null) setState(() => _date = picked);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(context: context, initialTime: _time);
    if (picked != null) setState(() => _time = picked);
  }

  Future<void> _submit() async {
    if (_assetId == null) {
      setState(() => _error = 'Please choose an approved asset.');
      return;
    }
    if (_platform == null) {
      setState(() => _error = 'Please choose a platform.');
      return;
    }

    final when =
        DateTime(_date.year, _date.month, _date.day, _time.hour, _time.minute);
    if (when.isBefore(DateTime.now())) {
      setState(() => _error = 'Please choose a date and time in the future.');
      return;
    }

    final asset =
        widget.approved.firstWhere((a) => a['id'].toString() == _assetId);

    // An expired asset must not be published, so block dates after its expiry.
    final expiry = DateTime.tryParse('${asset['expires_at']}');
    if (expiry != null &&
        when.isAfter(DateTime(expiry.year, expiry.month, expiry.day, 23, 59, 59))) {
      setState(() => _error =
          'This asset expires on ${_key(expiry)}. Choose a date on or before it.');
      return;
    }

    setState(() {
      _saving = true;
      _error = null;
    });

    try {
      await _client.from('content_plans').insert({
        'asset_id': _assetId,
        'asset_title': asset['title'],
        'platform': _platform,
        'scheduled_at': when.toUtc().toIso8601String(),
        'caption': _captionController.text.trim(),
      });
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Could not save the post: $e';
          _saving = false;
        });
      }
    }
  }

  Widget _picker(IconData icon, String label, String value, VoidCallback onTap) {
    return InkWell(
      borderRadius: BorderRadius.circular(14),
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: label,
          prefixIcon: Icon(icon),
        ),
        child: Text(value),
      ),
    );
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
                'Plan a post',
                style: GoogleFonts.playfairDisplay(
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 16),
              if (widget.approved.isEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 24),
                  child: Text(
                    'There are no approved assets yet. Approve an asset in '
                    'the Library first, then come back to plan it.',
                    style: GoogleFonts.poppins(
                        fontSize: 14, color: AppColors.muted),
                  ),
                )
              else ...[
                DropdownButtonFormField<String>(
                  initialValue: _assetId,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Approved asset',
                    helperText: 'Only approved assets can be scheduled.',
                  ),
                  items: [
                    for (final a in widget.approved)
                      DropdownMenuItem<String>(
                        value: a['id'].toString(),
                        child: Text('${a['title']}',
                            overflow: TextOverflow.ellipsis),
                      ),
                  ],
                  onChanged: (v) => setState(() => _assetId = v),
                ),
                const SizedBox(height: 16),
                DropdownButtonFormField<String>(
                  initialValue: _platform,
                  decoration: const InputDecoration(labelText: 'Platform'),
                  items: [
                    for (final p in _platforms)
                      DropdownMenuItem<String>(value: p, child: Text(p)),
                  ],
                  onChanged: (v) => setState(() => _platform = v),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: _picker(Icons.event_outlined, 'Publish date',
                          _key(_date), _pickDate),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: _picker(Icons.schedule, 'Time',
                          _time.format(context), _pickTime),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _captionController,
                  maxLines: 3,
                  decoration: const InputDecoration(
                    labelText: 'Caption or notes (optional)',
                    helperText: 'The text that will go out with the post.',
                    alignLabelWithHint: true,
                  ),
                ),
              ],
              if (_error != null) ...[
                const SizedBox(height: 12),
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
                  if (widget.approved.isNotEmpty) ...[
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 2,
                      child: FilledButton(
                        onPressed: _saving ? null : _submit,
                        child: Text(_saving ? 'Saving...' : 'Add to calendar'),
                      ),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}