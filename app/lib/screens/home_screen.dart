import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../config.dart';
import '../main.dart';
import '../obd/models.dart';
import '../obd/obd_service.dart';
import '../services/garage.dart';
import '../theme.dart';
import '../widgets/app_download.dart';
import '../widgets/common.dart';
import 'checks_screen.dart';
import 'garage_screen.dart';
import 'legal_screen.dart';
import 'no_adapter_screen.dart';
import 'scan_screen.dart';
import 'splash_screen.dart';

/// Ana sayfa: "Şimdi ne yapmalıyım?" Araç kartı, uyarılar, arızayı bulma yolları ve hızlı kontroller.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final obd = ObdService.instance;
    final g = Garage.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([obd, g]),
      builder: (context, _) {
        final v = g.active;
        final alerts = v == null ? const <GarageAlert>[] : g.alerts(v);
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
          children: [
            Row(children: [
              SizedBox(
                width: 26,
                height: 26,
                child: CustomPaint(painter: GaugeLogoPainter(ringColor: AppColors.navy)),
              ),
              const SizedBox(width: 9),
              const Text('Göstergem', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w300, letterSpacing: -0.2)),
              const Spacer(),
              if (AppConfig.demoMode)
                Tooltip(
                  message: 'Sunucu henüz bağlı değil; teşhislerde örnek sonuç gösterilir.',
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: AppColors.accentBg, borderRadius: BorderRadius.circular(999)),
                    child: const Text('Deneme modu',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.warn)),
                  ),
                ),
            ]),
            const SizedBox(height: 16),
            if (kIsWeb) ...[
              const AppDownloadBanner(),
              const SizedBox(height: 12),
            ],
            _VehicleCard(g: g, v: v, obd: obd),
            if (alerts.isNotEmpty) ...[
              const SizedBox(height: 10),
              for (final a in alerts.take(3)) _AlertRow(a),
            ],
            const SizedBox(height: 18),
            const Text('Arızanı bul', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
            const SizedBox(height: 10),
            Row(children: [
              _FindTile(
                icon: Icons.settings_input_component_outlined,
                label: 'Adaptör',
                primary: true,
                onTap: () => openScan(context),
              ),
              const SizedBox(width: 10),
              _FindTile(
                icon: Icons.photo_camera_outlined,
                label: 'Kamera',
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NoAdapterScreen(initialTab: 0))),
              ),
              const SizedBox(width: 10),
              _FindTile(
                icon: Icons.notes_rounded,
                label: 'Yazı',
                onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const NoAdapterScreen(initialTab: 1))),
              ),
              const SizedBox(width: 10),
              _FindTile(icon: Icons.graphic_eq_rounded, label: 'Ses', onTap: () => _soundSoon(context)),
            ]),
            const SizedBox(height: 18),
            const Text('Hızlı kontroller', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
            const SizedBox(height: 10),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 2.0,
              children: [
                _CheckTile('Yola hazır mı?', 'Uzun yol öncesi kontrol', CheckKind.road),
                _CheckTile('Muayeneden geçer mi?', 'TÜVTÜRK ön kontrolü', CheckKind.inspection),
                _CheckTile('Araç alırken', 'Gizli ve silinmiş arızalar', CheckKind.buyer),
                _CheckTile('Test sürüşü', 'Sürüşü kaydet, özetlesin', CheckKind.drive),
              ],
            ),
            const SizedBox(height: 14),
            Panel(
              onTap: () => RootShell.of(context)?.goTo(3),
              padding: const EdgeInsets.fromLTRB(18, 14, 14, 14),
              child: Row(children: [
                const Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Adaptörün yok mu?', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                    SizedBox(height: 2),
                    Text('iPhone ve Android uyumlu adaptörler', style: TextStyle(fontWeight: FontWeight.w500)),
                  ]),
                ),
                Container(
                  height: 36,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(999)),
                  child: const Text('Mağaza', style: TextStyle(color: Colors.white, fontSize: 13, fontWeight: FontWeight.w500)),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            Center(
              child: TextButton.icon(
                icon: const Icon(Icons.shield_outlined, size: 16, color: AppColors.muted),
                label: const Text('Yasal ve gizlilik', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LegalScreen())),
              ),
            ),
          ],
        );
      },
    );
  }

  static void _soundSoon(BuildContext context) => showDialog<void>(
        context: context,
        builder: (d) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: const Text('Sesle teşhis', style: TextStyle(fontWeight: FontWeight.w500)),
          content: const Text(
            'Motor, fren veya süspansiyon sesini kaydedip yorumlatma özelliği hazırlanıyor. '
            'Şimdilik sesi "Yazı" bölümünde tarif edebilirsin (örn. "soğukken motordan tıkırtı geliyor").',
            style: TextStyle(fontSize: 14, height: 1.5),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(d), child: const Text('Kapat')),
            TextButton(
              onPressed: () {
                Navigator.pop(d);
                Navigator.push(context, MaterialPageRoute(builder: (_) => const NoAdapterScreen(initialTab: 2)));
              },
              child: const Text('Tarif et'),
            ),
          ],
        ),
      );
}

/// Adaptörle tarama ekranını açar.
void openScan(BuildContext context) => Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => Scaffold(appBar: AppBar(title: const Text('Adaptörle tarama')), body: const SafeArea(child: ScanScreen())),
      ),
    );

class _VehicleCard extends StatelessWidget {
  final Garage g;
  final Vehicle? v;
  final ObdService obd;
  const _VehicleCard({required this.g, required this.v, required this.obd});

  @override
  Widget build(BuildContext context) {
    final score = v == null ? null : g.healthScore(v!);
    final connected = obd.isReady;
    return Material(
      color: AppColors.navy,
      borderRadius: BorderRadius.circular(24),
      child: InkWell(
        borderRadius: BorderRadius.circular(24),
        onTap: () {
          garageTab.value = 0;
          RootShell.of(context)?.goTo(1);
        },
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Row(children: [
            SizedBox(
              width: 68,
              height: 68,
              child: Stack(alignment: Alignment.center, children: [
                SizedBox.expand(
                  child: CircularProgressIndicator(
                    value: (score ?? 0) / 100,
                    strokeWidth: 5,
                    strokeCap: StrokeCap.round,
                    backgroundColor: const Color(0xFF24364F),
                    color: score == null
                        ? const Color(0xFF24364F)
                        : score >= 80
                            ? const Color(0xFF7FE0A8)
                            : score >= 50
                                ? AppColors.amber
                                : const Color(0xFFFF8A80),
                  ),
                ),
                Text(score?.toString() ?? '–',
                    style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w300)),
              ]),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(g.mode == AppMode.surucu ? 'ARACIM' : g.mode == AppMode.usta ? 'SEÇİLİ MÜŞTERİ ARACI' : 'SEÇİLİ ARAÇ',
                    style: const TextStyle(color: Color(0xFFB8C2D1), fontSize: 11, letterSpacing: 0.8)),
                const SizedBox(height: 3),
                Text(v?.title ?? 'Aracını ekle',
                    style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w500)),
                const SizedBox(height: 3),
                Text(
                  score == null ? 'Sağlık puanı için adaptörle tara' : 'Sağlık puanı · karneyi gör',
                  style: const TextStyle(color: Color(0xFFC9D2DE), fontSize: 12, fontWeight: FontWeight.w300),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: connected ? const Color(0x247FE0A8) : const Color(0xFF18283F),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(connected ? 'Adaptör bağlı' : 'Adaptör bağlı değil',
                      style: TextStyle(fontSize: 11, color: connected ? const Color(0xFF8FE8B4) : const Color(0xFFB8C2D1))),
                ),
              ]),
            ),
            const Icon(Icons.chevron_right_rounded, color: Color(0xFFC9D2DE)),
          ]),
        ),
      ),
    );
  }
}

class _AlertRow extends StatelessWidget {
  final GarageAlert a;
  const _AlertRow(this.a);

  @override
  Widget build(BuildContext context) {
    final color = switch (a.severity) {
      Severity.urgent => AppColors.danger,
      Severity.watch => AppColors.amber,
      Severity.info => AppColors.info,
    };
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Panel(
        onTap: () {
          garageTab.value = a.tab;
          RootShell.of(context)?.goTo(1);
        },
        padding: const EdgeInsets.fromLTRB(14, 11, 10, 11),
        child: Row(children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 12),
          Expanded(child: Text(a.text, style: const TextStyle(fontSize: 13))),
          const Icon(Icons.chevron_right_rounded, size: 18, color: AppColors.muted),
        ]),
      ),
    );
  }
}

class _FindTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool primary;
  final VoidCallback onTap;
  const _FindTile({required this.icon, required this.label, required this.onTap, this.primary = false});

  @override
  Widget build(BuildContext context) => Expanded(
        child: Material(
          color: primary ? AppColors.amber : AppColors.surface,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: onTap,
            child: Container(
              padding: const EdgeInsets.symmetric(vertical: 12),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(20),
                boxShadow: primary ? softShadow(AppColors.amber, 0.7) : softShadow(),
              ),
              child: Column(children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(color: primary ? AppColors.navy : const Color(0xFFEEF2F8), shape: BoxShape.circle),
                  child: Icon(icon, size: 21, color: primary ? AppColors.amber : AppColors.navy),
                ),
                const SizedBox(height: 8),
                Text(label, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500)),
              ]),
            ),
          ),
        ),
      );
}

class _CheckTile extends StatelessWidget {
  final String title;
  final String sub;
  final CheckKind kind;
  const _CheckTile(this.title, this.sub, this.kind);

  @override
  Widget build(BuildContext context) => Panel(
        onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ChecksScreen(kind: kind))),
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(sub, maxLines: 2, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, height: 1.3, color: AppColors.muted)),
        ]),
      );
}
