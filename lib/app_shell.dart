import 'dart:ui' as ui;

import 'package:google_fonts/google_fonts.dart';
import 'package:material_ui/material_ui.dart';

import 'theme.dart';

/// Dark burgundy used for the Upload button and the staff badge.
const kDeepMaroon = Color(0xFF41161C);

/// One entry in the sidebar (an icon and a label).
class NavItem {
  final IconData icon;
  final String label;
  const NavItem(this.icon, this.label);
}

/// The "frame" of the app: maroon sidebar + top bar + your content.
/// On wide screens the sidebar is always visible.
/// On narrow screens (phones) it becomes a drawer opened by the menu button.
class AppShell extends StatelessWidget {
  final List<NavItem> items;
  final int selected;
  final ValueChanged<int> onSelect;
  final String name;
  final String role;
  final VoidCallback onUpload;
  final VoidCallback onLogout;
  final Widget body;

  const AppShell({
    super.key,
    required this.items,
    required this.selected,
    required this.onSelect,
    required this.name,
    required this.role,
    required this.onUpload,
    required this.onLogout,
    required this.body,
  });

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.of(context).size.width >= 900;

    return Scaffold(
      drawer: wide
          ? null
          : Drawer(
              backgroundColor: kDeepMaroon,
              child: Builder(
                builder: (drawerContext) => _sidebar((i) {
                  Navigator.pop(drawerContext); // close the drawer
                  onSelect(i);
                }),
              ),
            ),
      // Upload button sits at the bottom right, with a gradient and glow.
      floatingActionButton: DecoratedBox(
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [kDeepMaroon, AppColors.maroon],
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: AppStyle.glowShadow,
        ),
        child: FloatingActionButton.extended(
          onPressed: onUpload,
          backgroundColor: Colors.transparent,
          foregroundColor: Colors.white,
          elevation: 0,
          focusElevation: 0,
          hoverElevation: 0,
          highlightElevation: 0,
          disabledElevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          icon: const Icon(Icons.upload_file),
          label: Text(
            'Upload',
            style: GoogleFonts.poppins(fontWeight: FontWeight.w600),
          ),
        ),
      ),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [AppColors.pageTop, AppColors.pageBottom],
          ),
        ),
        child: Stack(
          children: [
            // Soft glows behind everything. The see-through sidebar lets the
            // bottom-left one show through.
            Positioned(
              left: -160,
              bottom: -180,
              child: _glow(600, const Color(0xCC9B1B33)),
            ),
            Positioned(
              left: -120,
              top: -140,
              child: _glow(420, const Color(0x99B04A5A)),
            ),
            Positioned(
              right: -120,
              top: -140,
              child: _glow(460, const Color(0x33B04A5A)),
            ),
            Positioned.fill(
              child: Row(
          children: [
            if (wide) SizedBox(width: 232, child: _sidebar(onSelect)),
            Expanded(
              child: SafeArea(
                child: Column(
                  children: [
                    _topBar(context, wide),
                    Expanded(child: body),
                  ],
                ),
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

  // A big soft circle of colour that fades out at the edges.
  Widget _glow(double size, Color color) {
    return IgnorePointer(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: RadialGradient(
            colors: [color, color.withValues(alpha: 0)],
          ),
        ),
      ),
    );
  }

  Widget _logo() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(8, 20, 8, 16),
      child: SizedBox(
        height: 80,
        child: Image.asset(
          'assets/images/logo_white.png',
          fit: BoxFit.contain,
          alignment: Alignment.centerLeft,
          // If the logo file is missing, show the text name instead.
          errorBuilder: (context, error, stackTrace) => Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(left: 12),
              child: Text(
                'BrandVault',
                style: GoogleFonts.playfairDisplay(
                  color: Colors.white,
                  fontSize: 26,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _sidebar(ValueChanged<int> onTap) {
    return ClipRect(
      child: BackdropFilter(
        filter: ui.ImageFilter.blur(sigmaX: 16, sigmaY: 16),
        child: Container(
      decoration: const BoxDecoration(gradient: AppStyle.sidebarGradient),
      child: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _logo(),
            for (var i = 0; i < items.length; i++)
              _navTile(items[i], i == selected, () => onTap(i)),
            const Spacer(),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 18),
              child: Text(
                'Organize.\nShare. Grow.',
                style: GoogleFonts.playfairDisplay(
                  color: Colors.white70,
                  fontSize: 16,
                  fontStyle: FontStyle.italic,
                ),
              ),
            ),
            _profileCard(),
          ],
        ),
      ),
        ),
      ),
    );
  }

  Widget _navTile(NavItem item, bool active, VoidCallback onTap) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
      child: Material(
        color: active ? const Color(0x24FFFFFF) : Colors.transparent,
        borderRadius: BorderRadius.circular(14),
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          hoverColor: const Color(0x0FFFFFFF),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(8, 12, 14, 12),
            child: Row(
              children: [
                // Little bar that marks the page you are on.
                AnimatedContainer(
                  duration: const Duration(milliseconds: 250),
                  width: 4,
                  height: 22,
                  decoration: BoxDecoration(
                    color:
                        active ? const Color(0xFFE8B4BC) : Colors.transparent,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                const SizedBox(width: 10),
                Icon(
                  item.icon,
                  color: active ? Colors.white : Colors.white70,
                  size: 22,
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Text(
                    item.label,
                    style: GoogleFonts.poppins(
                      color: active ? Colors.white : Colors.white70,
                      fontSize: 14,
                      fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _cap(String s) =>
      s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

  // The text shown in the badge: first name if we have one,
  // otherwise the role (for example "Staff").
  String get _badgeLabel {
    final first = name.trim().split(' ').first;
    if (first.isNotEmpty) return first;
    if (role.isNotEmpty) return _cap(role);
    return 'Staff';
  }

  // Small "who is signed in" card at the bottom of the sidebar.
  Widget _profileCard() {
    final full = name.trim().isEmpty ? _badgeLabel : name.trim();
    return Container(
      margin: const EdgeInsets.fromLTRB(12, 0, 12, 16),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0x14FFFFFF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0x1FFFFFFF)),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                colors: [AppColors.rose, AppColors.maroonBright],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
            child: Text(
              full[0].toUpperCase(),
              style: GoogleFonts.poppins(
                color: Colors.white,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  full,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.poppins(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (role.isNotEmpty)
                  Text(
                    _cap(role),
                    style: GoogleFonts.poppins(
                      color: Colors.white54,
                      fontSize: 11.5,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _topBar(BuildContext context, bool wide) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Row(
        children: [
          if (!wide)
            Builder(
              builder: (ctx) => IconButton(
                icon: const Icon(Icons.menu),
                onPressed: () => Scaffold.of(ctx).openDrawer(),
              ),
            ),
          const Spacer(),
          PopupMenuButton<String>(
            tooltip: 'Account',
            offset: const Offset(0, 52),
            onSelected: (value) {
              if (value == 'theme') {
                AppTheme.toggle();
              } else {
                onLogout();
              }
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                enabled: false,
                child: Row(
                  children: [
                    const Icon(Icons.badge_outlined, size: 18),
                    const SizedBox(width: 10),
                    Text(role.isEmpty ? 'Signed in' : _cap(role)),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'theme',
                child: Row(
                  children: [
                    Icon(
                      AppTheme.isDark
                          ? Icons.light_mode_outlined
                          : Icons.dark_mode_outlined,
                      size: 18,
                    ),
                    const SizedBox(width: 10),
                    Text(AppTheme.isDark ? 'Light mode' : 'Dark mode'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'logout',
                child: Row(
                  children: [
                    Icon(Icons.logout, size: 18),
                    SizedBox(width: 10),
                    Text('Log out'),
                  ],
                ),
              ),
            ],
            child: Container(
              padding: const EdgeInsets.fromLTRB(16, 10, 12, 10),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [kDeepMaroon, AppColors.maroon],
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                ),
                borderRadius: BorderRadius.circular(24),
                boxShadow: AppStyle.glowShadow,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.person_outline,
                      color: Colors.white, size: 18),
                  const SizedBox(width: 8),
                  Text(
                    _badgeLabel,
                    style: GoogleFonts.poppins(
                      color: Colors.white,
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 2),
                  const Icon(Icons.keyboard_arrow_down,
                      color: Colors.white70, size: 18),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}