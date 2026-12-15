import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';


class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  // Brand colours (burgundy / maroon family)
  static const _maroon = Color(0xFF6E0D1F);
  static const _maroonBright = Color(0xFF9B1B33);
  static const _ink = Color(0xFF2A0E14);
  static const _sand = Color(0xFFEDE1E3);

  // Screens at least this wide get the split-screen layout.
  static const _wideBreakpoint = 900.0;

  final _emailController = TextEditingController();
  final _passwordController = TextEditingController();
  bool _loading = false;
  bool _obscure = true;
  String? _error;

  // ---------------------------------------------------------------------------
  // Photo carousel
  // ---------------------------------------------------------------------------

  // Add your photos to assets/images/ and list them here. Any file that does
  // not exist is skipped automatically.
  static const _slidePaths = [
    'assets/images/login_bg.jpg',
    'assets/images/login_bg_2.jpg',
    'assets/images/login_bg_3.jpg',
    'assets/images/login_bg_4.jpg',
  ];
  static const _slideInterval = Duration(seconds: 5);

  List<String> _slides = const ['assets/images/login_bg.jpg'];
  int _slideIndex = 0;
  Timer? _slideTimer;
  bool _slidesChecked = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_slidesChecked) {
      _slidesChecked = true;
      _loadSlides();
    }
  }

  /// Keeps only the photos that really exist, then starts rotating them.
  Future<void> _loadSlides() async {
    final bundle = DefaultAssetBundle.of(context);
    final found = <String>[];
    for (final path in _slidePaths) {
      try {
        await bundle.load(path);
        found.add(path);
      } catch (_) {
        // File not added yet: skip it.
      }
    }
    if (!mounted || found.isEmpty) return;
    setState(() {
      _slides = found;
      _slideIndex = 0;
    });
    if (found.length < 2) return;
    _slideTimer = Timer.periodic(_slideInterval, (_) {
      if (!mounted) return;
      setState(() => _slideIndex = (_slideIndex + 1) % _slides.length);
    });
  }

  // ---------------------------------------------------------------------------
  // LOGIC (unchanged)
  // ---------------------------------------------------------------------------

  Future<void> _login() async {
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      await Supabase.instance.client.auth.signInWithPassword(
        email: _emailController.text.trim(),
        password: _passwordController.text,
      );
      // On success, main.dart automatically switches to the home screen.
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } catch (e) {
      if (mounted) {
        setState(() =>
            _error = 'Something went wrong. Check your internet connection.');
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _slideTimer?.cancel();
    _emailController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  // ---------------------------------------------------------------------------
  // UI helpers
  // ---------------------------------------------------------------------------

  InputDecoration _decoration(String label, IconData icon, {Widget? suffix}) {
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: color, width: width),
        );

    return InputDecoration(
      labelText: label,
      prefixIcon: Icon(icon, size: 22),
      prefixIconColor: const Color(0xFF8A6F75),
      suffixIcon: suffix,
      filled: true,
      fillColor: const Color(0xFFFBF8F6),
      contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
      border: border(_sand),
      enabledBorder: border(_sand),
      focusedBorder: border(_maroon, 1.8),
      floatingLabelStyle: const TextStyle(
        color: _maroon,
        fontWeight: FontWeight.w600,
      ),
    );
  }

  // Shown if the logo image has not been added yet
  Widget _textLogo({Color color = Colors.white, double size = 28}) {
    return Text(
      'BrandVault',
      style: TextStyle(
        color: color,
        fontSize: size,
        fontWeight: FontWeight.w800,
        letterSpacing: -0.5,
      ),
    );
  }

  Widget _whiteLogo({required double height, required Alignment alignment}) {
    return Image.asset(
      'assets/images/logo_white.png',
      height: height,
      alignment: alignment,
      fit: BoxFit.contain,
      errorBuilder: (context, error, stackTrace) => Align(
        alignment: alignment,
        child: _textLogo(size: height * 0.62),
      ),
    );
  }

  /// Fades and slides its child up a little when it first appears.
  Widget _entrance(Widget child, {int delayMs = 0}) {
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 650 + delayMs),
      curve: Curves.easeOutCubic,
      builder: (context, value, child) => Opacity(
        opacity: value.clamp(0.0, 1.0),
        child: Transform.translate(
          offset: Offset(0, (1 - value) * 18),
          child: child,
        ),
      ),
      child: child,
    );
  }

  /// One carousel photo, slowly zooming in (the "Ken Burns" effect).
  Widget _slide(String path) {
    return SizedBox.expand(
      key: ValueKey(path),
      child: TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 1.0, end: 1.08),
        duration: const Duration(seconds: 8),
        curve: Curves.linear,
        builder: (context, scale, child) =>
            Transform.scale(scale: scale, child: child),
        child: Image.asset(
          path,
          fit: BoxFit.cover,
          errorBuilder: (context, error, stackTrace) => Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [_maroon, Color(0xFFB04A5A)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Small progress dots showing which photo is on screen.
  Widget _slideDots() {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < _slides.length; i++)
          AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            margin: const EdgeInsets.only(left: 6),
            width: i == _slideIndex ? 24 : 8,
            height: 8,
            decoration: BoxDecoration(
              color: i == _slideIndex
                  ? Colors.white
                  : const Color(0x66FFFFFF),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
      ],
    );
  }

  /// Photo background with a maroon gradient wash and soft decorative circles.
  Widget _brandBackground({bool lighter = false}) {
    Widget circle(double size, Color color) => Container(
          width: size,
          height: size,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        );

    return Stack(
      fit: StackFit.expand,
      children: [
        ClipRect(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 1400),
            switchInCurve: Curves.easeInOut,
            switchOutCurve: Curves.easeInOut,
            child: _slide(_slides[_slideIndex]),
          ),
        ),
        // Maroon wash. Lower alpha = more of the photo shows through.
        // The wide panel keeps the bottom darker so the text stays readable.
        DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: lighter
                  ? const [Color(0x736E0D1F), Color(0xA66E0D1F)]
                  : const [
                      Color(0x8C6E0D1F),
                      Color(0xB36E0D1F),
                      Color(0xE63F0711),
                    ],
            ),
          ),
        ),
        Positioned(
          top: -90,
          right: -90,
          child: circle(320, const Color(0x0AFFFFFF)),
        ),
        Positioned(
          bottom: -140,
          left: -70,
          child: circle(400, const Color(0x08FFFFFF)),
        ),
      ],
    );
  }

  Widget _feature(IconData icon, String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 14),
      child: Row(
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: const Color(0x1FFFFFFF),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0x26FFFFFF)),
            ),
            child: Icon(icon, color: Colors.white, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                color: Color(0xE6FFFFFF),
                fontSize: 15,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Wide layout: brand panel on the left, form on the right
  // ---------------------------------------------------------------------------

  Widget _brandPanel() {
    return Stack(
      fit: StackFit.expand,
      children: [
        _brandBackground(),
        Padding(
          padding: const EdgeInsets.fromLTRB(56, 48, 56, 48),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _whiteLogo(height: 46, alignment: Alignment.centerLeft),
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    child: _entrance(
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Text(
                            'Every brand asset,\nsafe in one vault.',
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: 42,
                              height: 1.15,
                              fontWeight: FontWeight.w800,
                              letterSpacing: -1,
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Text(
                            'Store, organise and share your logos, '
                            'photos and brand files with your whole team.',
                            style: TextStyle(
                              color: Color(0xCCFFFFFF),
                              fontSize: 16,
                              height: 1.55,
                            ),
                          ),
                          const SizedBox(height: 36),
                          _feature(Icons.folder_copy_outlined,
                              'Organised, searchable asset library'),
                          _feature(Icons.palette_outlined,
                              'Automatic colour palettes for every image'),
                          _feature(Icons.event_available_outlined,
                              'Track expiry dates so nothing goes stale'),
                        ],
                      ),
                      delayMs: 150,
                    ),
                  ),
                ),
              ),
              Row(
                children: [
                  Text(
                    '© ${DateTime.now().year} BrandVault',
                    style: const TextStyle(
                      color: Color(0x99FFFFFF),
                      fontSize: 12,
                    ),
                  ),
                  const Spacer(),
                  if (_slides.length > 1) _slideDots(),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _wideLayout() {
    return Row(
      children: [
        Expanded(flex: 11, child: _brandPanel()),
        Expanded(
          flex: 9,
          child: Container(
            color: Colors.white,
            child: Center(
              child: SingleChildScrollView(
                padding:
                    const EdgeInsets.symmetric(horizontal: 48, vertical: 32),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: _entrance(_formContent()),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Narrow layout: photo header with a floating card
  // ---------------------------------------------------------------------------

  Widget _narrowLayout() {
    return SingleChildScrollView(
      child: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: 300,
            child: ClipRRect(
              borderRadius: const BorderRadius.only(
                bottomLeft: Radius.circular(48),
                bottomRight: Radius.circular(48),
              ),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  _brandBackground(lighter: true),
                  Align(
                    alignment: const Alignment(0, -0.3),
                    child: SizedBox(
                      width: 220,
                      child: _whiteLogo(
                        height: 52,
                        alignment: Alignment.center,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 190, 20, 32),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 440),
                child: _entrance(
                  Container(
                    padding: EdgeInsets.all(
                      MediaQuery.of(context).size.width < 400 ? 22 : 28,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(24),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x266E0D1F),
                          blurRadius: 40,
                          offset: Offset(0, 20),
                        ),
                        BoxShadow(
                          color: Color(0x0F000000),
                          blurRadius: 6,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: _formContent(),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // The form itself (shared by both layouts)
  // ---------------------------------------------------------------------------

  Widget _formContent() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Welcome back',
          style: TextStyle(
            color: _ink,
            fontSize: 30,
            fontWeight: FontWeight.w700,
            letterSpacing: -0.6,
          ),
        ),
        const SizedBox(height: 6),
        const Text(
          'Sign in to manage your brand assets',
          style: TextStyle(color: Colors.black54, fontSize: 15),
        ),
        const SizedBox(height: 28),
        TextField(
          controller: _emailController,
          keyboardType: TextInputType.emailAddress,
          decoration: _decoration('Email', Icons.mail_outline),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _passwordController,
          obscureText: _obscure,
          onSubmitted: (_) => _loading ? null : _login(),
          decoration: _decoration(
            'Password',
            Icons.lock_outline,
            suffix: IconButton(
              icon: Icon(_obscure
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined),
              color: const Color(0xFF8A6F75),
              onPressed: () => setState(() => _obscure = !_obscure),
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          alignment: Alignment.topCenter,
          child: _error == null
              ? const SizedBox(width: double.infinity, height: 0)
              : Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 12,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFDECEA),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFF5C6C2)),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.error_outline,
                          size: 20,
                          color: Theme.of(context).colorScheme.error,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _error!,
                            style: TextStyle(
                              color: Theme.of(context).colorScheme.error,
                              fontSize: 14,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
        ),
        const SizedBox(height: 24),
        _GradientButton(
          label: 'Log in',
          loading: _loading,
          colors: const [_maroon, _maroonBright],
          onPressed: _loading ? null : _login,
        ),
        const SizedBox(height: 24),
        const Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(Icons.lock_outline, size: 14, color: Colors.black38),
            SizedBox(width: 6),
            Text(
              'Secure sign-in',
              style: TextStyle(color: Colors.black38, fontSize: 12.5),
            ),
          ],
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFFFCFA),
      body: LayoutBuilder(
        builder: (context, constraints) =>
            constraints.maxWidth >= _wideBreakpoint
                ? _wideLayout()
                : _narrowLayout(),
      ),
    );
  }
}

/// A rounded gradient button with a soft glow, ripple and a loading spinner.
class _GradientButton extends StatelessWidget {
  const _GradientButton({
    required this.label,
    required this.loading,
    required this.colors,
    required this.onPressed,
  });

  final String label;
  final bool loading;
  final List<Color> colors;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: onPressed == null && !loading ? 0.6 : 1,
      child: Container(
        height: 54,
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: colors,
            begin: Alignment.centerLeft,
            end: Alignment.centerRight,
          ),
          borderRadius: BorderRadius.circular(14),
          boxShadow: const [
            BoxShadow(
              color: Color(0x4D6E0D1F),
              blurRadius: 18,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(14),
            onTap: onPressed,
            child: Center(
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                child: loading
                    ? const SizedBox(
                        key: ValueKey('loading'),
                        height: 22,
                        width: 22,
                        child: CircularProgressIndicator(
                          strokeWidth: 2.4,
                          color: Colors.white,
                        ),
                      )
                    : Row(
                        key: const ValueKey('label'),
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            label,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0.3,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(
                            Icons.arrow_forward_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                        ],
                      ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}