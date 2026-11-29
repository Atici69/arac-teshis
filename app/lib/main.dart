import 'package:flutter/material.dart';

import 'screens/home_screen.dart';
import 'screens/live_data_screen.dart';
import 'screens/scan_screen.dart';
import 'screens/services_screen.dart';
import 'screens/splash_screen.dart';
import 'services/telemetry.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  Telemetry.instance.track('app_open');
  runApp(const AracTeshisApp());
}

class AracTeshisApp extends StatelessWidget {
  const AracTeshisApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Göstergem',
      debugShowCheckedModeBanner: false,
      theme: buildTheme(),
      // Açılışta logo animasyonu, ardından ana iskelet.
      home: const SplashScreen(),
    );
  }
}

/// Alt menülü ana iskelet: Ana sayfa, Tarama, Canlı veri, Servisler.
class RootShell extends StatefulWidget {
  const RootShell({super.key});

  static RootShellState? of(BuildContext context) =>
      context.findAncestorStateOfType<RootShellState>();

  @override
  State<RootShell> createState() => RootShellState();
}

class RootShellState extends State<RootShell> {
  int _index = 0;
  // Sekmeler ilk açıldıklarında oluşturulur (örn. konum izni uygulama açılır açılmaz istenmesin).
  final Set<int> _visited = {0};

  void goTo(int index) => setState(() {
        _index = index;
        _visited.add(index);
      });

  @override
  Widget build(BuildContext context) {
    const pages = [
      HomeScreen(),
      ScanScreen(),
      LiveDataScreen(),
      ServicesScreen(),
    ];
    return Scaffold(
      body: SafeArea(
        child: IndexedStack(
          index: _index,
          children: [
            for (var i = 0; i < pages.length; i++) _visited.contains(i) ? pages[i] : const SizedBox.shrink(),
          ],
        ),
      ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: _index,
        onDestinationSelected: goTo,
        destinations: const [
          NavigationDestination(icon: Icon(Icons.home_outlined), label: 'Ana sayfa'),
          NavigationDestination(icon: Icon(Icons.search), label: 'Tarama'),
          NavigationDestination(icon: Icon(Icons.monitor_heart_outlined), label: 'Canlı veri'),
          NavigationDestination(icon: Icon(Icons.place_outlined), label: 'Servisler'),
        ],
      ),
    );
  }
}
