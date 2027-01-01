import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'dashboard.dart';
import 'login.dart';
import 'signup.dart'; // ✅ Added missing import
import 'supabase_config.dart';
import 'services/push_service.dart';
import 'services/subscription_service.dart';

/// Convenient shorthand for the Supabase client used across the app.
final supabase = Supabase.instance.client;

/// Root navigator key so services (e.g. push notifications) can navigate
/// without a BuildContext of their own.
final GlobalKey<NavigatorState> appNavigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Supabase.initialize(
    url: SupabaseConfig.url,
    anonKey: SupabaseConfig.anonKey,
  );
  // Best-effort: registers this device for plan-sale push notifications.
  // No-ops until lib/firebase_options.dart is filled in.
  await PushService.init();
  runApp(const AniMartApp());

  // The admin can switch free mode on or off at any time: re-read it on
  // start and each time the app returns from the background. Open screens
  // listen to SubscriptionService.enabledNotifier.
  SubscriptionService.subscriptionsEnabled();
  _appLifecycle = AppLifecycleListener(
    onResume: () => SubscriptionService.subscriptionsEnabled(),
  );
}

/// Kept for the app's lifetime; see [main].
// ignore: unused_element
AppLifecycleListener? _appLifecycle;

class AniMartApp extends StatelessWidget {
  const AniMartApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Session persistence: supabase_flutter restores the stored session
    // during initialize(), so a user who already logged in goes straight to
    // the dashboard instead of being asked to log in on every launch.
    bool loggedIn;
    try {
      loggedIn = supabase.auth.currentSession != null;
    } catch (_) {
      loggedIn = false; // Supabase not initialized (e.g. in widget tests).
    }
    return MaterialApp(
      title: 'AniMart',
      debugShowCheckedModeBanner: false,
      navigatorKey: appNavigatorKey,
      theme: ThemeData(
        fontFamily: 'Poppins',
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF0B5E3B))
            .copyWith(
              primary: const Color(0xFF0B5E3B),
              secondary: const Color(0xFF16AE4A),
              primaryContainer: const Color(0xFFA7F3D0),
              secondaryContainer: const Color(0xFFFBBF24),
              surface: Colors.white,
              onSurface: const Color(0xFF1F2937),
            ),
        scaffoldBackgroundColor: const Color(0xFFFB8F24),
        textTheme: const TextTheme(
          displayLarge: TextStyle(fontWeight: FontWeight.w700),
          displayMedium: TextStyle(fontWeight: FontWeight.w700),
          displaySmall: TextStyle(fontWeight: FontWeight.w700),
          headlineLarge: TextStyle(fontWeight: FontWeight.w700),
          headlineMedium: TextStyle(fontWeight: FontWeight.w700),
          headlineSmall: TextStyle(fontWeight: FontWeight.w700),
          titleLarge: TextStyle(fontWeight: FontWeight.w600),
          titleMedium: TextStyle(fontWeight: FontWeight.w600),
          titleSmall: TextStyle(fontWeight: FontWeight.w600),
          bodyLarge: TextStyle(fontWeight: FontWeight.w400),
          bodyMedium: TextStyle(fontWeight: FontWeight.w400),
          bodySmall: TextStyle(fontWeight: FontWeight.w400),
          labelLarge: TextStyle(fontWeight: FontWeight.w500),
          labelMedium: TextStyle(fontWeight: FontWeight.w500),
          labelSmall: TextStyle(fontWeight: FontWeight.w500),
        ),
        useMaterial3: true,
      ),
      home: loggedIn ? const DashboardPage() : const WelcomeScreen(),
    );
  }
}

class WelcomeScreen extends StatelessWidget {
  const WelcomeScreen({super.key});

  static const Color mint = Color(0xFFA7F3D0);
  static const Color dark = Color(0xFF1F2937);
  static const Color white = Colors.white;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: mint,
      body: Column(
        children: [
          // ── Top mint section ──────────────────────────────
          Expanded(
            child: Container(
              color: mint,
              width: double.infinity,
              child: SafeArea(
                bottom: false,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    // Logo circle
                    Container(
                      width: 130,
                      height: 130,
                      decoration: BoxDecoration(
                        color: white,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: dark.withOpacity(0.12),
                            blurRadius: 20,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      padding: const EdgeInsets.all(8),
                      child: Image.asset(
                        'images/animartLOGO.png',
                        width: 130,
                        height: 130,
                        fit: BoxFit.contain,
                        errorBuilder: (context, error, stackTrace) {
                          return const Icon(
                            Icons.broken_image,
                            size: 50,
                            color: Colors.grey,
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'Direct from Farmers You Can Trust',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: dark.withOpacity(0.6),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // ── Bottom dark card ──────────────────────────────
          Container(
            decoration: const BoxDecoration(
              color: dark,
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(32),
                topRight: Radius.circular(32),
              ),
            ),
            padding: const EdgeInsets.fromLTRB(28, 32, 28, 40),
            child: SafeArea(
              top: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  const Text(
                    'Welcome',
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      color: white,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Start today and enjoy a smarter, faster, and\nmore convenient way to trade.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.6,
                      color: white.withOpacity(0.55),
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 24),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () {
                        // ✅ Fixed: navigates to LoginPage
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) => const LoginPage(),
                          ),
                        );
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: mint,
                        foregroundColor: dark,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                        elevation: 0,
                      ),
                      child: const Text(
                        'Get Started',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.3,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        "Don't have an Account? ",
                        style: TextStyle(
                          fontSize: 13,
                          color: white.withOpacity(0.45),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      GestureDetector(
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (context) => const SignUpPage(),
                            ),
                          );
                        },
                        child: const Text(
                          'Sign Up',
                          style: TextStyle(
                            fontSize: 13,
                            color: mint,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
