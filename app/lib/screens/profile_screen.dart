import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../services/garage.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'lamps_screen.dart';
import 'legal_screen.dart';

/// Profil sekmesi: kullanım modu (Sürücü / Usta / Filo) ve ayarlar.
class ProfileScreen extends StatelessWidget {
  const ProfileScreen({super.key});

  static const _modeText = {
    AppMode.surucu: ('Kendi aracın ve ailenin araçları.', ['Sağlık karnesi', 'Bakım hatırlatıcı', 'İlan raporu']),
    AppMode.usta: (
      'Müşteri araçlarını kaydet, taramayı servis adınla rapor olarak WhatsApp\'tan gönder. Aracım sekmesi "Müşteri araçları" olur.',
      ['Müşteri araçları', 'Servis adıyla rapor', 'Talepler']
    ),
    AppMode.filo: (
      'Şirket, taksi veya kurye araçlarını tek listede izle; her aracın uyarı sayısı tek ekranda.',
      ['Araç listesi', 'Toplu uyarılar', 'Karne ve belgeler']
    ),
  };

  @override
  Widget build(BuildContext context) {
    final g = Garage.instance;
    return ListenableBuilder(
      listenable: g,
      builder: (context, _) {
        final info = _modeText[g.mode]!;
        return ListView(padding: const EdgeInsets.fromLTRB(20, 18, 20, 32), children: [
          const Text('Profil', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w300)),
          const SizedBox(height: 14),
          Panel(
            padding: const EdgeInsets.all(16),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('KULLANIM MODU', style: TextStyle(fontSize: 11, letterSpacing: 0.8, color: AppColors.muted)),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                child: SegmentedButton<AppMode>(
                  showSelectedIcon: false,
                  segments: [for (final m in AppMode.values) ButtonSegment(value: m, label: Text(m.label))],
                  selected: {g.mode},
                  onSelectionChanged: (s) => g.setMode(s.first),
                  style: ButtonStyle(
                    shape: const WidgetStatePropertyAll(StadiumBorder()),
                    backgroundColor: WidgetStateProperty.resolveWith(
                        (s) => s.contains(WidgetState.selected) ? AppColors.navy : AppColors.surface),
                    foregroundColor: WidgetStateProperty.resolveWith(
                        (s) => s.contains(WidgetState.selected) ? Colors.white : AppColors.navy),
                    side: const WidgetStatePropertyAll(BorderSide(color: AppColors.border)),
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Text(info.$1, style: const TextStyle(fontSize: 13, height: 1.5)),
              const SizedBox(height: 10),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final f in info.$2)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                    decoration: BoxDecoration(color: AppColors.accentBg, borderRadius: BorderRadius.circular(999)),
                    child: Text(f, style: const TextStyle(fontSize: 12)),
                  ),
              ]),
              if (g.mode == AppMode.usta) ...[
                const SizedBox(height: 14),
                _WorkshopField(g),
              ],
            ]),
          ),
          const SizedBox(height: 14),
          Panel(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              _Row(Icons.menu_book_outlined, 'Lamba sözlüğü', 'Tüm gösterge lambaları · internetsiz',
                  () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LampsScreen()))),
              const Divider(height: 1, indent: 56, color: AppColors.border),
              _Row(Icons.chat_outlined, 'WhatsApp ile teşhis', 'Lamba fotoğrafını WhatsApp\'tan gönder', () => _whatsapp(context)),
              const Divider(height: 1, indent: 56, color: AppColors.border),
              _Row(Icons.family_restroom_outlined, 'Aile paylaşımı', 'Ailendeki araçların durumu',
                  () => _soon(context, 'Aile paylaşımı',
                      'Ailendeki araçları kendi telefonuna ekleyip karnelerini takip edebilirsin (Aracım › Araç ekle). '
                      'Uyarıların başka telefona da gitmesi için hesap sistemi gerekiyor; hazırlanıyor. Şimdilik İlan raporu linkiyle karneyi paylaşabilirsin.')),
              const Divider(height: 1, indent: 56, color: AppColors.border),
              _Row(Icons.notifications_none_rounded, 'Bildirimler', 'Bakım, belge ve arıza uyarıları',
                  () => _soon(context, 'Bildirimler',
                      'Uyarılar şimdilik uygulamayı açtığında ana sayfada görünüyor. Telefon bildirimleri bir sonraki sürümde gelecek.')),
              const Divider(height: 1, indent: 56, color: AppColors.border),
              _Row(Icons.shield_outlined, 'Yasal ve gizlilik', 'Koşullar, KVKK, izinlerin',
                  () => Navigator.push(context, MaterialPageRoute(builder: (_) => const LegalScreen()))),
            ]),
          ),
          const SizedBox(height: 14),
          const Text('Verilerin (araçlar, karne, bakım) sadece bu telefonda saklanır.',
              style: TextStyle(fontSize: 12, color: AppColors.muted)),
        ]);
      },
    );
  }

  static Future<void> _whatsapp(BuildContext context) async {
    final n = AppConfig.whatsappOrderNumber;
    if (n.isEmpty) {
      return _soon(context, 'WhatsApp ile teşhis',
          'Uygulama indirmeden, lamba fotoğrafını WhatsApp\'tan göndererek teşhis alınabilecek. Numara yakında duyurulacak.');
    }
    final ok = await launchUrl(
      Uri.parse('https://wa.me/$n?text=${Uri.encodeComponent('Merhaba, gösterge panelimde bir lamba yandı.')}'),
      mode: LaunchMode.externalApplication,
    );
    if (!ok && context.mounted) showSnack(context, 'WhatsApp açılamadı.');
  }

  static Future<void> _soon(BuildContext context, String title, String text) => showDialog<void>(
        context: context,
        builder: (d) => AlertDialog(
          backgroundColor: AppColors.surface,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: Text(title, style: const TextStyle(fontWeight: FontWeight.w500)),
          content: Text(text, style: const TextStyle(fontSize: 14, height: 1.5)),
          actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Tamam'))],
        ),
      );
}

class _WorkshopField extends StatefulWidget {
  final Garage g;
  const _WorkshopField(this.g);

  @override
  State<_WorkshopField> createState() => _WorkshopFieldState();
}

class _WorkshopFieldState extends State<_WorkshopField> {
  late final _c = TextEditingController(text: widget.g.workshopName);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TextField(
        controller: _c,
        decoration: const InputDecoration(labelText: 'Servis adın (raporlarda görünür)'),
        onSubmitted: widget.g.setWorkshopName,
        onTapOutside: (_) {
          widget.g.setWorkshopName(_c.text);
          FocusManager.instance.primaryFocus?.unfocus();
        },
      );
}

class _Row extends StatelessWidget {
  final IconData icon;
  final String title;
  final String sub;
  final VoidCallback onTap;
  const _Row(this.icon, this.title, this.sub, this.onTap);

  @override
  Widget build(BuildContext context) => ListTile(
        leading: Icon(icon, color: AppColors.navy),
        title: Text(title, style: const TextStyle(fontSize: 14)),
        subtitle: Text(sub, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
        trailing: const Icon(Icons.chevron_right_rounded, color: AppColors.muted),
        onTap: onTap,
      );
}
