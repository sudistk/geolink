import 'dart:async';
import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'screens/login_screen.dart';
import 'screens/home_screen.dart';
import 'package:flutter/foundation.dart' show kDebugMode, debugPrint;
import 'package:flutter_native_splash/flutter_native_splash.dart';

// Allow values to be provided at build time via --dart-define
const String _supabaseUrlFromDefine = String.fromEnvironment('SUPABASE_URL');
const String _supabaseAnonKeyFromDefine = String.fromEnvironment(
  'SUPABASE_ANON_KEY',
);

Future<void> main() async {
  // Ensure bindings are initialized in the current zone before doing any async work
  final widgetsBinding = WidgetsFlutterBinding.ensureInitialized();
  // Keep the native/web splash up until we're done with async initialization
  FlutterNativeSplash.preserve(widgetsBinding: widgetsBinding);

  String? missingReason;
  try {
    // Load environment variables from a local .env file (see .env.example)
    var dotenvLoaded = false;
    try {
      await dotenv.load(fileName: '.env');
      dotenvLoaded = true;
    } catch (e) {
      if (kDebugMode) {
        debugPrint(
          'No .env file found or failed to load .env; falling back to --dart-define values if provided.',
        );
      }
    }

    // Prefer .env values; fall back to --dart-define values when present.
    String? urlFromEnv;
    String? anonKeyFromEnv;
    if (dotenvLoaded) {
      urlFromEnv = dotenv.env['SUPABASE_URL'];
      anonKeyFromEnv = dotenv.env['SUPABASE_ANON_KEY'];
    }

    final supabaseUrl = (urlFromEnv?.trim().isNotEmpty == true)
        ? urlFromEnv!.trim()
        : _supabaseUrlFromDefine;
    final supabaseAnonKey = (anonKeyFromEnv?.trim().isNotEmpty == true)
        ? anonKeyFromEnv!.trim()
        : _supabaseAnonKeyFromDefine;

    if (supabaseUrl.isEmpty || supabaseAnonKey.isEmpty) {
      missingReason =
          'SUPABASE_URL and SUPABASE_ANON_KEY must be provided in a .env file or via --dart-define';
    } else {
      await Supabase.initialize(url: supabaseUrl, anonKey: supabaseAnonKey);
    }
  } catch (e, st) {
    if (kDebugMode) {
      debugPrint('Initialization error: $e\n$st');
    }
    missingReason ??= 'Initialization failed: $e';
  } finally {
    // Ensure splash is removed even if initialization fails
    try {
      FlutterNativeSplash.remove();
    } catch (_) {}
  }

  // If configuration is missing or init failed, boot a minimal error UI so the app doesn't hang on splash
  if (missingReason != null) {
    runApp(
      MaterialApp(
        title: 'geolink',
        home: Scaffold(
          backgroundColor: const Color(0xFFF3F2EC),
          appBar: AppBar(title: const Text('geolink')),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.error_outline,
                      size: 48,
                      color: Colors.redAccent,
                    ),
                    const SizedBox(height: 16),
                    const Text(
                      'Configuration error',
                      style: TextStyle(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(missingReason!, textAlign: TextAlign.center),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return;
  }

  // Run the app in the same zone as bindings initialization to avoid zone mismatch warnings/errors
  try {
    runApp(const MyApp());
  } catch (e, st) {
    // Last-resort fallback UI if runApp fails synchronously
    if (kDebugMode) {
      debugPrint('Fatal startup error: $e\n$st');
    }
    runApp(
      MaterialApp(
        title: 'geolink',
        home: Scaffold(
          backgroundColor: const Color(0xFFF3F2EC),
          appBar: AppBar(title: const Text('geolink')),
          body: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 600),
              child: const Padding(
                padding: EdgeInsets.all(24),
                child: Text(
                  'A critical error prevented the app from starting. Please refresh the page. Check the browser console for details.',
                  textAlign: TextAlign.center,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class MyApp extends StatefulWidget {
  const MyApp({super.key});

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  final _navigatorKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    final auth = Supabase.instance.client.auth;

    // If user already signed in, navigate to home after first frame.
    if (auth.currentUser != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _navigatorKey.currentState?.pushReplacementNamed('/home');
      });
    }

    // Listen for auth changes to navigate.
    Supabase.instance.client.auth.onAuthStateChange.listen((data) {
      final event = data.event;
      if (event == AuthChangeEvent.signedIn) {
        _navigatorKey.currentState?.pushReplacementNamed('/home');
      } else if (event == AuthChangeEvent.signedOut) {
        _navigatorKey.currentState?.pushReplacementNamed('/');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    // App color palette (from provided ColorHunt palette):
    // - Primary: #E62727 (strong red)
    // - Background: #F3F2EC (warm off-white)
    // - Surface / muted: #DCDCDC (light grey)
    // - Secondary: #1E93AB (teal-blue)
    final appColorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: const Color(0xFF1E93AB), // teal as primary
      onPrimary: Colors.white,
      secondary: const Color(0xFFE62727), // red as accent/secondary
      onSecondary: Colors.white,
      background: const Color(0xFFF3F2EC),
      onBackground: const Color(0xFF111827),
      surface: const Color(0xFFDCDCDC),
      onSurface: const Color(0xFF111827),
      error: const Color(0xFFE62727), // keep error as red
      onError: Colors.white,
    );

    final base = ThemeData.light();
    final theme = base.copyWith(
      colorScheme: appColorScheme,
      primaryColor: appColorScheme.primary,
      scaffoldBackgroundColor: appColorScheme.background,
      appBarTheme: AppBarTheme(
        backgroundColor: appColorScheme.primary,
        foregroundColor: appColorScheme.onPrimary,
        elevation: 2,
        iconTheme: IconThemeData(color: appColorScheme.onPrimary),
        titleTextStyle: TextStyle(
          color: appColorScheme.onPrimary,
          fontSize: 20,
          fontWeight: FontWeight.w600,
        ),
      ),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
        backgroundColor: appColorScheme.surface,
        selectedItemColor: appColorScheme.primary,
        unselectedItemColor: Colors.black54,
        selectedLabelStyle: const TextStyle(fontWeight: FontWeight.w600),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: appColorScheme.surface,
        // Selected destination: primary-colored pill with white icon/label
        indicatorColor: appColorScheme.primary,
        selectedIconTheme: IconThemeData(color: appColorScheme.onPrimary),
        selectedLabelTextStyle: TextStyle(
          color: appColorScheme.onPrimary,
          fontWeight: FontWeight.w600,
        ),
        // Unselected state styles
        unselectedIconTheme: const IconThemeData(color: Colors.black54),
        unselectedLabelTextStyle: const TextStyle(color: Colors.black87),
      ),
      cardColor: Colors.white,
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: appColorScheme.secondary, // red accent FAB
        foregroundColor: appColorScheme.onSecondary,
      ),
      iconTheme: IconThemeData(color: appColorScheme.primary),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: appColorScheme.primary,
          foregroundColor: appColorScheme.onPrimary,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: appColorScheme.primary),
      ),
      textTheme: base.textTheme.apply(
        bodyColor: appColorScheme.onBackground,
        displayColor: appColorScheme.onBackground,
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
      ),
    );

    return MaterialApp(
      title: 'geolink',
      navigatorKey: _navigatorKey,
      initialRoute: Supabase.instance.client.auth.currentUser != null
          ? '/home'
          : '/',
      routes: {
        '/': (context) => const LoginScreen(),
        '/home': (context) => const HomeScreen(),
      },
      theme: theme,
      builder: (context, child) {
        return FocusTraversalGroup(
          policy: ReadingOrderTraversalPolicy(),
          child: child ?? const SizedBox.shrink(),
        );
      },
    );
  }
}
