part of 'main.dart';

const _ink = Color(0xFF24332D);
const _green = Color(0xFF3C684F);
const _cream = Color(0xFFF7F5EF);
// Mic colours from the help sketch: green = listening, grey = not listening.
const _micOn = Color(0xFF2E9D57);
const _micOff = Color(0xFF7A7F78);

class KitchenApp extends StatelessWidget {
  const KitchenApp({super.key});

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Küchenstimme',
    debugShowCheckedModeBanner: false,
    theme: ThemeData(
      useMaterial3: true,
      scaffoldBackgroundColor: _cream,
      colorScheme: ColorScheme.fromSeed(
        seedColor: _green,
        primary: _green,
        surface: _cream,
      ),
      fontFamily: 'Roboto',
    ),
    home: const _StartGate(),
  );
}

/// Shows the permission screen until the mic is allowed or skipped, and
/// rechecks when the user returns from the system settings.
class _StartGate extends StatefulWidget {
  const _StartGate();

  @override
  State<_StartGate> createState() => _StartGateState();
}

class _StartGateState extends State<_StartGate> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onResume: () {
        final kitchen = context.read<KitchenController>();
        if (!(kitchen.micStatus?.isGranted ?? true)) {
          unawaited(kitchen.checkMicPermission());
        }
      },
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Consumer<KitchenController>(
    builder: (context, kitchen, _) => kitchen.needsPermissionScreen
        ? const PermissionPage()
        : const KitchenHomePage(),
  );
}
