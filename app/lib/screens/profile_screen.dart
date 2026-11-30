import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../services/auth.dart';
import '../services/garage.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'auth_screen.dart';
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
          const _AccountCard(),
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
          ListenableBuilder(
            listenable: Auth.instance,
            builder: (context, _) => Text(
              Auth.instance.loggedIn
                  ? 'Araçların, karnen, bakım ve belgelerin hesabına yedeklenir.'
                  : 'Verilerin (araçlar, karne, bakım) şu an sadece bu telefonda. Üye olursan yedeklenir.',
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
          ),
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

/// Üyelik kartı: giriş yapılmadıysa "Üye ol / giriş yap", yapıldıysa hesap, yedek, çıkış ve hesap silme.
class _AccountCard extends StatelessWidget {
  const _AccountCard();

  @override
  Widget build(BuildContext context) {
    final a = Auth.instance;
    return ListenableBuilder(
      listenable: a,
      builder: (context, _) {
        final u = a.user;
        if (u == null) {
          return Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(color: AppColors.navy, borderRadius: BorderRadius.circular(22), boxShadow: softShadow(AppColors.navy, 0.45)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text('Üye ol, kayıtların kaybolmasın',
                  style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w500)),
              const SizedBox(height: 4),
              const Text('Araçların, karnen ve belgelerin yedeklenir; başka telefonda giriş yapınca geri gelir.',
                  style: TextStyle(color: Color(0xFFC9D2DE), fontSize: 12, height: 1.4, fontWeight: FontWeight.w300)),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const AuthScreen())),
                child: const Text('Üye ol / Giriş yap'),
              ),
            ]),
          );
        }
        return Panel(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              CircleAvatar(
                radius: 22,
                backgroundColor: AppColors.navy,
                child: Text(u.display.characters.first.toUpperCase(),
                    style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w500)),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(u.display, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                  if (u.email.isNotEmpty) Text(u.email, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                  Text(u.google ? 'Google hesabıyla' : 'E-posta ile', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Icon(a.syncing ? Icons.sync_rounded : Icons.cloud_done_outlined, size: 18, color: AppColors.ok),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  a.syncing
                      ? 'Yedekleniyor…'
                      : a.syncedAt == null
                          ? 'Henüz yedeklenmedi'
                          : 'Son yedek: ${trDate(a.syncedAt!)} ${a.syncedAt!.hour.toString().padLeft(2, '0')}:${a.syncedAt!.minute.toString().padLeft(2, '0')}',
                  style: const TextStyle(fontSize: 12, color: AppColors.muted),
                ),
              ),
              TextButton(onPressed: a.syncing ? null : a.uploadNow, child: const Text('Şimdi yedekle')),
            ]),
            const Divider(height: 18, color: AppColors.border),
            Wrap(spacing: 4, children: [
              TextButton(onPressed: () => _restore(context), child: const Text('Yedeği geri yükle')),
              TextButton(onPressed: () => a.logout(), child: const Text('Çıkış yap')),
              TextButton(
                onPressed: () => _delete(context),
                child: const Text('Hesabı sil', style: TextStyle(color: AppColors.danger)),
              ),
            ]),
          ]),
        );
      },
    );
  }

  static Future<void> _restore(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Yedek geri yüklensin mi?'),
        content: const Text('Hesabındaki yedek bu telefondaki araç ve kayıtların yerine geçer.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Geri yükle')),
        ],
      ),
    );
    if (ok != true) return;
    try {
      final done = await Auth.instance.restore();
      if (context.mounted) showSnack(context, done ? 'Yedek geri yüklendi.' : 'Hesabında yedek bulunamadı.');
    } catch (e) {
      if (context.mounted) showSnack(context, e.toString());
    }
  }

  static Future<void> _delete(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (d) => AlertDialog(
        title: const Text('Hesabın silinsin mi?'),
        content: const Text('Hesabın ve sunucudaki yedeğin kalıcı olarak silinir. Bu telefondaki kayıtlar kalır. Bu işlem geri alınamaz.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Hesabı sil', style: TextStyle(color: AppColors.danger))),
        ],
      ),
    );
    if (ok != true) return;
    try {
      await Auth.instance.deleteAccount();
      if (context.mounted) showSnack(context, 'Hesabın silindi.');
    } catch (e) {
      if (context.mounted) showSnack(context, e.toString());
    }
  }
}
