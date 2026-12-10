import 'package:material_ui/material_ui.dart';

import 'core/theme/app_theme.dart';
import 'core/widgets/common.dart';
import 'data/app_state.dart';
import 'features/admin/admin_shell.dart';
import 'features/onboarding/onboarding_screens.dart';
import 'features/shell/user_shell.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(CFootNoteApp(state: AppState()));
}

class CFootNoteApp extends StatelessWidget {
  const CFootNoteApp({super.key, required this.state});
  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: Builder(
        builder: (context) {
          final s = AppScope.of(context);
          return MaterialApp(
            title: 'CFootNote',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light(),
            darkTheme: AppTheme.dark(),
            themeMode: s.themeMode,
            home: const RootGate(),
          );
        },
      ),
    );
  }
}

/// Initializes SQLite via [FutureBuilder], then routes to onboarding,
/// user shell, or admin shell.
class RootGate extends StatefulWidget {
  const RootGate({super.key});

  @override
  State<RootGate> createState() => _RootGateState();
}

class _RootGateState extends State<RootGate> {
  bool _splashDone = false;
  Future<void>? _initFuture;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final s = AppScope.read(context);
    _initFuture ??= s.initialized ? Future<void>.value() : s.initialize();
  }

  void _retryInit() {
    final s = AppScope.read(context);
    setState(() {
      _initFuture = s.initialize();
    });
  }

  @override
  Widget build(BuildContext context) {
    final s = AppScope.of(context);
    return FutureBuilder<void>(
      future: _initFuture,
      builder: (context, snapshot) {
        final Widget child;
        if (snapshot.hasError) {
          child = Scaffold(
            body: ErrorState(
              title: 'Could not open local database',
              message: '${snapshot.error}',
              onRetry: _retryInit,
            ),
          );
        } else if (!_splashDone || snapshot.connectionState == ConnectionState.waiting) {
          child = SplashScreen(
            onDone: () {
              if (mounted) setState(() => _splashDone = true);
            },
          );
        } else if (s.currentUser == null) {
          child = const OnboardingScreen();
        } else if (s.isAdmin) {
          child = const AdminShell();
        } else {
          child = const UserShell();
        }
        return AnimatedSwitcher(
          duration: const Duration(milliseconds: 500),
          child: KeyedSubtree(key: ValueKey(child.runtimeType), child: child),
        );
      },
    );
  }
}
