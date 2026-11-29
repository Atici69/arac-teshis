import 'package:flutter/material.dart';

import '../config.dart';
import '../main.dart';
import '../obd/dtc_database.dart';
import '../obd/models.dart';
import '../obd/obd_service.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'connect_sheet.dart';
import 'legal_screen.dart';
import 'no_adapter_screen.dart';
import 'shop_screen.dart';
import 'splash_screen.dart';

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final obd = ObdService.instance;
    return ListenableBuilder(
      listenable: obd,
      builder: (context, _) {
        final scan = obd.lastScan;
        final infos = scan?.allCodes.map(lookupDtc).toList() ?? const <DtcInfo>[];
        final urgent = infos.where((i) => i.severity == Severity.urgent).length;
        final watch = infos.length - urgent;
        final score = scan == null ? null : (100 - urgent * 25 - watch * 10).clamp(0, 100);

        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
          children: [
            Row(children: [
              SizedBox(
                width: 28,
                height: 28,
                child: CustomPaint(painter: GaugeLogoPainter(ringColor: AppColors.navy)),
              ),
              const SizedBox(width: 9),
              const Text('Göstergem', style: TextStyle(fontSize: 23, fontWeight: FontWeight.w300, letterSpacing: -0.2)),
              if (AppConfig.demoMode) ...[
                const Spacer(),
                Tooltip(
                  message: 'Sunucu henüz bağlı değil; fotoğraf ve belirti teşhisinde örnek sonuç gösterilir.',
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(color: AppColors.accentBg, borderRadius: BorderRadius.circular(999)),
                    child: const Text('Deneme modu',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: AppColors.warn)),
                  ),
                ),
              ],
            ]),
            const SizedBox(height: 18),
            Text(obd.connectedName ?? 'Aracım',
                style: const TextStyle(fontSize: 21, fontWeight: FontWeight.w500)),
            const SizedBox(height: 14),
            _ConnectionPill(obd: obd),
            const SizedBox(height: 18),
            Panel(
              padding: const EdgeInsets.all(20),
              child: Row(children: [
                SizedBox(
                  width: 96,
                  height: 96,
                  child: Stack(alignment: Alignment.center, children: [
                    SizedBox.expand(
                      child: CircularProgressIndicator(
                        value: (score ?? 0) / 100,
                        strokeWidth: 9,
                        backgroundColor: AppColors.border,
                        color: score == null
                            ? AppColors.border
                            : urgent > 0
                                ? AppColors.danger
                                : watch > 0
                                    ? AppColors.warn
                                    : AppColors.ok,
                      ),
                    ),
                    Text(score?.toString() ?? '–',
                        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w600)),
                  ]),
                ),
                const SizedBox(width: 20),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text('Araç sağlığı', style: TextStyle(fontSize: 13, color: AppColors.muted)),
                    const SizedBox(height: 6),
                    Text(
                      scan == null
                          ? 'Henüz tarama yapılmadı'
                          : infos.isEmpty
                              ? 'Kayıtlı arıza yok'
                              : '${infos.length} arıza bulundu',
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
                    ),
                    if (scan != null) ...[
                      const SizedBox(height: 6),
                      Text('Son tarama: ${_ago(scan.at)}',
                          style: const TextStyle(fontSize: 13, color: AppColors.muted)),
                    ],
                  ]),
                ),
              ]),
            ),
            const SizedBox(height: 16),
            DecoratedBox(
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(999),
                boxShadow: softShadow(AppColors.amber, 0.85),
              ),
              child: FilledButton.icon(
                icon: const Icon(Icons.search),
                label: Text(obd.isReady ? 'Arıza Taraması Başlat' : 'Adaptöre Bağlan ve Tara'),
                onPressed: () async {
                  if (!ObdService.isSupportedPlatform) {
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const NoAdapterScreen()));
                    return;
                  }
                  if (!obd.isReady && !await showConnectSheet(context)) return;
                  if (!context.mounted) return;
                  RootShell.of(context)?.goTo(1);
                },
              ),
            ),
            const SizedBox(height: 22),
            const SectionLabel('Adaptörsüz tespit'),
            Row(children: [
              Expanded(
                child: _ActionCard(
                  icon: Icons.photo_camera_outlined,
                  title: 'Kamerayla',
                  subtitle: 'Yanan lambanın fotoğrafını çek',
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const NoAdapterScreen(initialTab: 0))),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _ActionCard(
                  icon: Icons.notes_rounded,
                  title: 'Yazarak',
                  subtitle: 'Arıza kodu ya da belirti',
                  onTap: () => Navigator.push(context,
                      MaterialPageRoute(builder: (_) => const NoAdapterScreen(initialTab: 1))),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            Panel(
              onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ShopScreen())),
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
            const SizedBox(height: 12),
            Panel(
              onTap: () => RootShell.of(context)?.goTo(3),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: const Row(children: [
                Icon(Icons.place_outlined, color: AppColors.ok),
                SizedBox(width: 12),
                Expanded(child: Text('Yakındaki servisleri gör', style: TextStyle(fontWeight: FontWeight.w500))),
                Text('Gör ›', style: TextStyle(color: AppColors.muted)),
              ]),
            ),
            const SizedBox(height: 20),
            Center(
              child: TextButton.icon(
                icon: const Icon(Icons.shield_outlined, size: 16, color: AppColors.muted),
                label: const Text('Yasal ve gizlilik', style: TextStyle(color: AppColors.muted, fontSize: 13)),
                onPressed: () =>
                    Navigator.push(context, MaterialPageRoute(builder: (_) => const LegalScreen())),
              ),
            ),
          ],
        );
      },
    );
  }

  static String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'az önce';
    if (d.inHours < 1) return '${d.inMinutes} dk önce';
    if (d.inDays < 1) return '${d.inHours} sa önce';
    return '${d.inDays} gün önce';
  }
}

class _ConnectionPill extends StatelessWidget {
  final ObdService obd;
  const _ConnectionPill({required this.obd});

  @override
  Widget build(BuildContext context) {
    final (text, color, bg) = !ObdService.isSupportedPlatform
        ? ('Web sürümü · adaptör mobil uygulamada', AppColors.info, AppColors.infoBg)
        : switch (obd.state) {
            ObdState.ready => ('Adaptör bağlı · Bluetooth LE', AppColors.ok, AppColors.okBg),
            ObdState.connecting || ObdState.initializing => ('Bağlanıyor…', AppColors.warn, AppColors.warnBg),
            _ => ('Adaptör bağlı değil', AppColors.muted, AppColors.surface),
          };
    return Align(
      alignment: Alignment.centerLeft,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(999)),
        child: Row(mainAxisSize: MainAxisSize.min, children: [
          Container(width: 8, height: 8, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: color)),
        ]),
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  const _ActionCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Panel(
        onTap: onTap,
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 46,
            height: 46,
            decoration: const BoxDecoration(color: Color(0xFFEEF2F8), shape: BoxShape.circle),
            child: Icon(icon, size: 22, color: AppColors.navy),
          ),
          const SizedBox(height: 14),
          Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
          const SizedBox(height: 3),
          Text(subtitle, style: const TextStyle(fontSize: 12, height: 1.4, color: AppColors.muted)),
        ]),
      );
}
