import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'screens/home_screen.dart';
import 'services/native_bridge.dart';
import 'services/singularity_state.dart';
import 'widgets/twist_splash_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
  runApp(const VoidPullApp());
}

class VoidPullApp extends StatefulWidget {
  final bool showSplash;
  const VoidPullApp({super.key, this.showSplash = true});

  @override
  State<VoidPullApp> createState() => _VoidPullAppState();
}

class _VoidPullAppState extends State<VoidPullApp> {
  final SingularityState _state = SingularityState();

  @override
  void initState() {
    super.initState();
    _state.init();
  }

  @override
  void dispose() {
    NativeBridge.stopIntroAudio();
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const accent = Color(0xFFFF1A2E);
    final home = HomeScreen(state: _state);

    return MaterialApp(
      title: 'Void Pull',
      debugShowCheckedModeBanner: false,
      theme: ThemeData.dark().copyWith(
        scaffoldBackgroundColor: const Color(0xFF0A0A10),
        pageTransitionsTheme: const PageTransitionsTheme(
          builders: {
            TargetPlatform.android: ZoomPageTransitionsBuilder(),
            TargetPlatform.iOS: ZoomPageTransitionsBuilder(),
            TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
          },
        ),
        colorScheme: const ColorScheme.dark(
          primary: accent,
          secondary: accent,
          surface: Color(0xFF12121C),
        ),
        snackBarTheme: SnackBarThemeData(
          backgroundColor: const Color(0xFF181826),
          contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w600),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: accent.withValues(alpha: 0.75), width: 1.2),
          ),
        ),
      ),
      home: widget.showSplash
          ? Tw1sTSplashScreen(
              logoAssetPath: 'assets/twist_logo.png',
              nextScreen: home,
              onStartAudio: NativeBridge.playIntroAudio,
              onStopAudio: NativeBridge.stopIntroAudio,
            )
          : home,
    );
  }
}
