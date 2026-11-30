import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../theme.dart';
import 'common.dart';

/// Web sürümünde telefon uygulamasını indirme butonları (Android ve iPhone).
class AppDownloadButtons extends StatelessWidget {
  final bool dark;
  const AppDownloadButtons({super.key, this.dark = false});

  Future<void> _open(BuildContext context, String url, String platform) async {
    if (url.isEmpty) {
      await showDialog<void>(
        context: context,
        builder: (d) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Text('$platform uygulaması', style: const TextStyle(fontWeight: FontWeight.w500)),
          content: const Text(
            'Göstergem çok yakında App Store\'da. O zamana kadar fotoğraf, kod ve belirti teşhisini bu web sürümünden kullanabilirsin.',
            style: TextStyle(fontSize: 14, height: 1.5),
          ),
          actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Tamam'))],
        ),
      );
      return;
    }
    if (!await launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication) && context.mounted) {
      showSnack(context, 'Bağlantı açılamadı.');
    }
  }

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: _StoreButton(icon: Icons.android, top: 'Hemen indir', label: 'Android', dark: dark,
            onTap: () => _open(context, AppConfig.androidUrl, 'Android'))),
        const SizedBox(width: 10),
        Expanded(child: _StoreButton(icon: Icons.apple, top: AppConfig.iosUrl.isEmpty ? 'Yakında' : 'Hemen indir', label: 'iPhone', dark: dark,
            onTap: () => _open(context, AppConfig.iosUrl, 'iPhone'))),
      ]);
}

class _StoreButton extends StatelessWidget {
  final IconData icon;
  final String top;
  final String label;
  final bool dark;
  final VoidCallback onTap;
  const _StoreButton({required this.icon, required this.top, required this.label, required this.dark, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final bg = dark ? Colors.white : AppColors.navy;
    final fg = dark ? AppColors.navy : Colors.white;
    return Material(
      color: bg,
      shape: const StadiumBorder(),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
          child: Row(mainAxisAlignment: MainAxisAlignment.center, children: [
            Icon(icon, color: fg, size: 26),
            const SizedBox(width: 8),
            Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              Text(top, style: TextStyle(color: fg.withValues(alpha: 0.75), fontSize: 10, height: 1.1)),
              Text(label, style: TextStyle(color: fg, fontSize: 15, fontWeight: FontWeight.w600, height: 1.2)),
            ]),
          ]),
        ),
      ),
    );
  }
}

/// Web ana sayfasındaki indirme kartı.
class AppDownloadBanner extends StatelessWidget {
  const AppDownloadBanner({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(22), boxShadow: softShadow(AppColors.navy, 0.45)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Telefon uygulamasını indir', style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500)),
          const SizedBox(height: 4),
          const Text('Adaptörle arıza okuma, canlı veri ve araç kontrolleri telefon uygulamasında.',
              style: TextStyle(color: Color(0xFFC9D2DE), fontSize: 12, height: 1.4, fontWeight: FontWeight.w300)),
          const SizedBox(height: 12),
          const AppDownloadButtons(dark: true),
        ]),
      );
}
