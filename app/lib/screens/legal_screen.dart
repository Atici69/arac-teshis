import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/consent.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Yasal metinlere bağlantılar ve verilen izinlerin yönetimi.
class LegalScreen extends StatefulWidget {
  const LegalScreen({super.key});

  @override
  State<LegalScreen> createState() => _LegalScreenState();
}

class _LegalScreenState extends State<LegalScreen> {
  bool? _ai;
  DateTime? _termsAt;

  static const _pages = [
    ('kullanim-kosullari', 'Kullanım Koşulları', Icons.description_outlined),
    ('kvkk', 'KVKK Aydınlatma Metni', Icons.shield_outlined),
    ('gizlilik', 'Gizlilik Politikası', Icons.lock_outline_rounded),
    ('acik-riza', 'Açık Rıza Metni', Icons.fact_check_outlined),
    ('cerez', 'Çerez Politikası', Icons.cookie_outlined),
    ('on-bilgilendirme', 'Ön Bilgilendirme Formu', Icons.receipt_long_outlined),
    ('mesafeli-satis', 'Mesafeli Satış Sözleşmesi', Icons.handshake_outlined),
    ('iade', 'İptal, İade ve Cayma', Icons.assignment_return_outlined),
    ('guvenlik', 'Bilgi Güvenliği', Icons.security_outlined),
  ];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final ai = await Consent.instance.aiConsent();
    final at = await Consent.instance.termsAcceptedAt();
    if (!mounted) return;
    setState(() {
      _ai = ai;
      _termsAt = at;
    });
  }

  Future<void> _open(String slug) async {
    final ok = await launchUrl(Consent.legalUrl(slug), mode: LaunchMode.externalApplication);
    if (!ok && mounted) showSnack(context, 'Sayfa açılamadı.');
  }

  String _date(DateTime d) =>
      '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Yasal ve gizlilik')),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
        children: [
          const SectionLabel('İzinlerin'),
          Panel(
            padding: const EdgeInsets.fromLTRB(16, 6, 8, 6),
            child: SwitchListTile(
              contentPadding: EdgeInsets.zero,
              value: _ai == true,
              activeColor: AppColors.navy,
              title: const Text('Yapay zekâ teşhisi', style: TextStyle(fontWeight: FontWeight.w500)),
              subtitle: const Text(
                'Fotoğraf ve belirtilerin yurt dışındaki yapay zekâ sağlayıcısına gönderilmesi',
                style: TextStyle(fontSize: 12, color: AppColors.muted),
              ),
              onChanged: (v) async {
                await Consent.instance.setAiConsent(v);
                setState(() => _ai = v);
              },
            ),
          ),
          if (_termsAt != null) ...[
            const SizedBox(height: 8),
            Text('Kullanım koşullarını ${_date(_termsAt!)} tarihinde kabul ettin (sürüm ${Consent.termsVersion}).',
                style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          ],
          const SizedBox(height: 18),
          const SectionLabel('Metinler'),
          Panel(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              for (var i = 0; i < _pages.length; i++) ...[
                if (i > 0) const Divider(height: 1, indent: 56, color: AppColors.border),
                ListTile(
                  leading: Icon(_pages[i].$3, color: AppColors.navy),
                  title: Text(_pages[i].$2, style: const TextStyle(fontSize: 14)),
                  trailing: const Icon(Icons.open_in_new_rounded, size: 18, color: AppColors.muted),
                  onTap: () => _open(_pages[i].$1),
                ),
              ],
            ]),
          ),
        ],
      ),
    );
  }
}
