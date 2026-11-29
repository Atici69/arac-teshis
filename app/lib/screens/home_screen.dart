import 'package:flutter/material.dart';

import '../main.dart';
import '../obd/dtc_database.dart';
import '../obd/models.dart';
import '../obd/obd_service.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'connect_sheet.dart';
import 'no_adapter_screen.dart';
import 'shop_screen.dart';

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
            const Text('Göstergem', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800, color: AppColors.ink, letterSpacing: 0.2)),
            const SizedBox(height: 4),
            Text(obd.connectedName ?? 'Aracım',
                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w700)),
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
                                    : AppColors.accent,
                      ),
                    ),
                    Text(score?.toString() ?? '–',
                        style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w700)),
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
                      style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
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
            FilledButton.icon(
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
            const SizedBox(height: 16),
            Row(children: [
              Expanded(
                child: _ActionCard(
                  icon: Icons.photo_camera_outlined,
                  color: AppColors.info,
                  title: 'Adaptörsüz teşhis',
                  subtitle: 'Lamba fotoğrafı, kod veya belirti',
                  onTap: () => Navigator.push(
                      context, MaterialPageRoute(builder: (_) => const NoAdapterScreen())),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: _ActionCard(
                  icon: Icons.shopping_cart_outlined,
                  color: AppColors.warn,
                  title: 'Adaptör al',
                  subtitle: 'iOS + Android uyumlu',
                  onTap: () =>
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const ShopScreen())),
                ),
              ),
            ]),
            const SizedBox(height: 12),
            Panel(
              onTap: () => RootShell.of(context)?.goTo(3),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: const Row(children: [
                Icon(Icons.place_outlined, color: AppColors.accent),
                SizedBox(width: 12),
                Expanded(child: Text('Yakındaki servisleri gör', style: TextStyle(fontWeight: FontWeight.w600))),
                Text('Gör ›', style: TextStyle(color: AppColors.muted)),
              ]),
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
            ObdState.ready => ('Adaptör bağlı · Bluetooth LE', AppColors.accent, AppColors.accentBg),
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
          Text(text, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: color)),
        ]),
      ),
    );
  }
}

class _ActionCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String title;
  final String subtitle;
  final VoidCallback onTap;
  const _ActionCard({
    required this.icon,
    required this.color,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) => Panel(
        onTap: onTap,
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color),
          const SizedBox(height: 8),
          Text(title, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(subtitle, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
        ]),
      );
}
