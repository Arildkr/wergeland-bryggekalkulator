import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'providers/settings_provider.dart';
import 'providers/batch_provider.dart';
import 'providers/mqtt_provider.dart';
import 'screens/timer_screen.dart';
import 'services/brew_notifications.dart';
import 'theme.dart';
import 'screens/home_screen.dart';
import 'screens/batch_screen.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
    statusBarColor: Colors.transparent,
    statusBarBrightness: Brightness.dark,
    statusBarIconBrightness: Brightness.light,
  ));

  await BrewNotifications.instance.init();

  final settings = SettingsProvider();
  final batches = BatchProvider();
  final mqtt = MqttProvider();
  await Future.wait([settings.load(), batches.load(), mqtt.load()]);

  runApp(
    MultiProvider(
      providers: [
        ChangeNotifierProvider.value(value: settings),
        ChangeNotifierProvider.value(value: batches),
        ChangeNotifierProvider.value(value: mqtt),
      ],
      child: const WergelandApp(),
    ),
  );
}

class WergelandApp extends StatelessWidget {
  const WergelandApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Wergeland bryggekalkulator',
      theme: AppTheme.darkTheme,
      home: const MainShell(),
      debugShowCheckedModeBanner: false,
    );
  }
}

class MainShell extends StatefulWidget {
  const MainShell({super.key});

  @override
  State<MainShell> createState() => _MainShellState();
}

class _MainShellState extends State<MainShell> {
  int _currentIndex = 0;

  static const _screens = [
    HomeScreen(),
    TimerScreen(),
    BatchScreen(),
  ];

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: IndexedStack(
        index: _currentIndex,
        children: _screens,
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _currentIndex,
        onDestinationSelected: (i) => setState(() => _currentIndex = i),
        backgroundColor: AppTheme.surface,
        indicatorColor: AppTheme.amber.withValues(alpha: 0.2),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.calculate_outlined),
            selectedIcon: Icon(Icons.calculate, color: AppTheme.amber),
            label: 'Kalkulatorer',
          ),
          NavigationDestination(
            icon: Icon(Icons.timer_outlined),
            selectedIcon: Icon(Icons.timer, color: AppTheme.amber),
            label: 'Timer',
          ),
          NavigationDestination(
            icon: Icon(Icons.list_alt_outlined),
            selectedIcon: Icon(Icons.list_alt, color: AppTheme.amber),
            label: 'Batch-logg',
          ),
        ],
      ),
    );
  }
}
