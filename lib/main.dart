import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'supabase_config.dart';
import 'theme.dart';

// The app starts here. This is the function Flutter looks for.
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(url: supabaseUrl, publishableKey: supabaseKey);
  runApp(const BrandVaultApp());
}

class BrandVaultApp extends StatelessWidget {
  const BrandVaultApp({super.key});

  @override
  Widget build(BuildContext context) {
    final auth = Supabase.instance.client.auth;

    return ValueListenableBuilder<bool>(
      valueListenable: AppTheme.darkMode,
      builder: (context, dark, _) {
        return MaterialApp(
          // The key makes the whole app redraw when the mode changes.
          key: ValueKey(dark),
          title: 'BrandVault',
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(),
          // Shows the login screen when logged out, home screen when logged in
          home: StreamBuilder<AuthState>(
            stream: auth.onAuthStateChange,
            builder: (context, snapshot) {
              final session = auth.currentSession;
              if (session == null) {
                // The login page is always light.
                if (AppTheme.isDark) {
                  WidgetsBinding.instance.addPostFrameCallback(
                      (_) => AppTheme.darkMode.value = false);
                }
                return LoginScreen();
              }
              return const HomeScreen();
            },
          ),
        );
      },
    );
  }
}