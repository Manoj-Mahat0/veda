import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'core/app_state.dart';
import 'core/theme.dart';
import 'features/admin/admin_screen.dart';
import 'features/auth/auth_screen.dart';
import 'features/home/home_screen.dart';
import 'features/onboarding/occupation_screen.dart';
import 'features/splash/splash_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final appState = AppState();
  await appState.bootstrap();
  runApp(VedaApp(appState: appState));
}

class VedaApp extends StatelessWidget {
  const VedaApp({super.key, required this.appState});

  final AppState appState;

  @override
  Widget build(BuildContext context) {
    return ChangeNotifierProvider.value(
      value: appState,
      child: MaterialApp(
        title: 'VEDA',
        debugShowCheckedModeBanner: false,
        theme: VedaTheme.light(),
        home: const _RootGate(),
      ),
    );
  }
}

class _RootGate extends StatelessWidget {
  const _RootGate();

  @override
  Widget build(BuildContext context) {
    final app = context.watch<AppState>();
    if (!app.splashDone) {
      return SplashScreen(onFinished: () => context.read<AppState>().completeSplash());
    }
    if (app.user == null) return const AuthScreen();
    if (app.isAdmin) return const AdminScreen();
    if (app.needsOnboarding) return const OccupationScreen();
    return const HomeScreen();
  }
}
