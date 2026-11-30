import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import 'screens/garage_screen.dart';
import 'screens/home_screen.dart';
import 'screens/no_adapter_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/services_hub.dart';
import 'screens/shop_screen.dart';
import 'screens/splash_screen.dart';
import 'services/auth.dart';
import 'services/garage.dart';
import 'services/telemetry.dart';
import 'theme.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  Telemetry.instance.track('app_open');
  Garage.instance.load(); // araçlar, karne, bakım ve belgeler (telefonda)
  Auth.instance.ensureLoaded(); // üyelik (isteğe bağlı) ve yedekleme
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

/// Alt menülü ana iskelet: Ana sayfa, Aracım, Servisler, Mağaza, Profil.
/// Kural: Ana sayfa şimdi ne yapılacağını, Aracım geçmişi, Servisler ustayı, Mağaza parçayı, Profil ayarları gösterir.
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _recoverCameraPhoto());
  }

  /// Android, kamera açıkken hafıza için uygulamayı kapatabiliyor. Fotoğraf çekilip
  /// dönüldüğünde uygulama baştan açılır; çekilen fotoğrafı burada kurtarıp
  /// teşhise kaldığı yerden devam ederiz.
  Future<void> _recoverCameraPhoto() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final lost = await ImagePicker().retrieveLostData();
      if (lost.isEmpty || !mounted) return;
      final file = lost.file ?? (lost.files?.isNotEmpty == true ? lost.files!.first : null);
      if (file == null) return;
      Navigator.of(context).push(MaterialPageRoute(
        builder: (_) => NoAdapterScreen(initialTab: 0, recoveredPhoto: file),
      ));
    } catch (_) {
      // Kurtarma başarısızsa kullanıcı fotoğrafı yeniden çekebilir.
    }
  }

  void goTo(int index) => setState(() {
        _index = index;
        _visited.add(index);
      });

  @override
  Widget build(BuildContext context) {
    const pages = [
      HomeScreen(),
      GarageScreen(),
      ServicesHub(),
      ShopScreen(),
      ProfileScreen(),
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
          NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Ana sayfa'),
          NavigationDestination(icon: Icon(Icons.directions_car_outlined), selectedIcon: Icon(Icons.directions_car_rounded), label: 'Aracım'),
          NavigationDestination(icon: Icon(Icons.place_outlined), selectedIcon: Icon(Icons.place_rounded), label: 'Servisler'),
          NavigationDestination(icon: Icon(Icons.shopping_bag_outlined), selectedIcon: Icon(Icons.shopping_bag_rounded), label: 'Mağaza'),
          NavigationDestination(icon: Icon(Icons.person_outline_rounded), selectedIcon: Icon(Icons.person_rounded), label: 'Profil'),
        ],
      ),
    );
  }
}
