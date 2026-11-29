import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';
import '../services/consent.dart';
import '../services/telemetry.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// İlk kullanımda (ve koşullar değiştiğinde) çıkan kullanım koşulları ve risk onayı.
/// Zorunlu onay verilmeden uygulamaya girilemez. Yapay zekâ için yurt dışı aktarım
/// rızası ayrı ve isteğe bağlıdır (KVKK: açık rıza sözleşme şartına bağlanamaz).
class TermsScreen extends StatefulWidget {
  const TermsScreen({super.key});

  @override
  State<TermsScreen> createState() => _TermsScreenState();
}

class _TermsScreenState extends State<TermsScreen> {
  bool _accepted = false;
  bool _ai = false;
  bool _saving = false;

  static const _risks = <(IconData, String, String)>[
    (Icons.info_outline_rounded, 'Sonuç bir ön teşhistir',
        'Göstergem bilgi verir, servis muayenesinin yerini tutmaz. Yapay zekâ yorumları hatalı veya eksik olabilir.'),
    (Icons.warning_amber_rounded, 'Güvenlik uyarılarını ciddiye al',
        'Fren, direksiyon, hava yastığı, yağ basıncı ya da hararet uyarısında aracı kullanmayı bırak ve servise başvur.'),
    (Icons.local_parking_rounded, 'Adaptörü park hâlinde tak',
        'Adaptörü yalnızca araç güvenli şekilde park edilmişken tak veya çıkar. Sürüş sırasında uygulamaya bakma.'),
    (Icons.verified_user_outlined, 'Araca izinli bağlan',
        'Telefonu araca aracın sahibi ya da sahibinin izin verdiği kişi (ör. tamirci, servis çalışanı) bağlayabilir.'),
    (Icons.delete_outline_rounded, 'Kod silmek arızayı gidermez',
        'Arıza kodlarını yalnızca arıza giderildikten sonra sil; aksi hâlde sorun gizlenir ve muayeneyi etkileyebilir.'),
    (Icons.handyman_outlined, 'Kararlar senin',
        'Teşhise dayanarak yaptığın onarım, parça alımı ve sürüş kararları senin sorumluluğundadır.'),
  ];

  Future<void> _open(String slug) async {
    final ok = await launchUrl(Consent.legalUrl(slug), mode: LaunchMode.externalApplication);
    if (!ok && mounted) showSnack(context, 'Sayfa açılamadı.');
  }

  Future<void> _continue() async {
    if (!_accepted || _saving) return;
    setState(() => _saving = true);
    await Consent.instance.acceptTerms();
    if (_ai) await Consent.instance.setAiConsent(true);
    Telemetry.instance.track('terms_accept');
    if (!mounted) return;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 450),
      pageBuilder: (_, __, ___) => const RootShell(),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    ));
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
              children: [
                const Text('Kullanmadan önce',
                    style: TextStyle(fontSize: 26, fontWeight: FontWeight.w300, letterSpacing: -0.3)),
                const SizedBox(height: 6),
                const Text('Göstergem\'i güvenle kullanman için bilmen gerekenler:',
                    style: TextStyle(fontSize: 14, color: AppColors.muted)),
                const SizedBox(height: 18),
                Panel(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                  child: Column(children: [
                    for (var i = 0; i < _risks.length; i++) ...[
                      if (i > 0) const Divider(height: 1, color: AppColors.border),
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: const BoxDecoration(color: AppColors.accentBg, shape: BoxShape.circle),
                            child: Icon(_risks[i].$1, size: 19, color: AppColors.navy),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(_risks[i].$2, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
                              const SizedBox(height: 3),
                              Text(_risks[i].$3,
                                  style: const TextStyle(fontSize: 13, height: 1.45, color: AppColors.muted)),
                            ]),
                          ),
                        ]),
                      ),
                    ],
                  ]),
                ),
                const SizedBox(height: 14),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  _LinkChip('Kullanım Koşulları', () => _open('kullanim-kosullari')),
                  _LinkChip('KVKK Aydınlatma Metni', () => _open('kvkk')),
                  _LinkChip('Gizlilik', () => _open('gizlilik')),
                ]),
                const SizedBox(height: 18),
                _CheckRow(
                  value: _accepted,
                  onChanged: (v) => setState(() => _accepted = v),
                  child: const Text.rich(TextSpan(children: [
                    TextSpan(text: 'Kullanım koşullarını ve yukarıdaki riskleri okudum, '),
                    TextSpan(text: 'kabul ediyorum.', style: TextStyle(fontWeight: FontWeight.w600)),
                  ])),
                ),
                const SizedBox(height: 18),
                const Text('İSTEĞE BAĞLI',
                    style: TextStyle(fontSize: 11, letterSpacing: 0.8, color: AppColors.muted, fontWeight: FontWeight.w500)),
                const SizedBox(height: 8),
                _CheckRow(
                  value: _ai,
                  onChanged: (v) => setState(() => _ai = v),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text(
                      'Fotoğraf ve belirti teşhisi için, gönderdiğim fotoğraf ve metnin yurt dışındaki yapay zekâ '
                      'hizmet sağlayıcısına (Anthropic, ABD) aktarılmasına açık rıza veriyorum.',
                    ),
                    const SizedBox(height: 4),
                    GestureDetector(
                      onTap: () => _open('acik-riza'),
                      child: const Text('Açık Rıza Metni',
                          style: TextStyle(fontSize: 13, decoration: TextDecoration.underline)),
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Vermezsen yalnızca fotoğraf ve belirti teşhisi çalışmaz; daha sonra da verebilirsin.',
                      style: TextStyle(fontSize: 12, color: AppColors.muted),
                    ),
                  ]),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
            child: AnimatedOpacity(
              opacity: _accepted ? 1 : 0.5,
              duration: const Duration(milliseconds: 200),
              child: FilledButton(
                onPressed: _accepted && !_saving ? _continue : null,
                child: const Text('Kabul et ve başla'),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _CheckRow extends StatelessWidget {
  final bool value;
  final ValueChanged<bool> onChanged;
  final Widget child;
  const _CheckRow({required this.value, required this.onChanged, required this.child});

  @override
  Widget build(BuildContext context) => Panel(
        onTap: () => onChanged(!value),
        padding: const EdgeInsets.fromLTRB(8, 10, 16, 10),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Checkbox(
            value: value,
            onChanged: (v) => onChanged(v ?? false),
            activeColor: AppColors.navy,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(6)),
          ),
          const SizedBox(width: 4),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(top: 12),
              child: DefaultTextStyle.merge(style: const TextStyle(fontSize: 14, height: 1.45), child: child),
            ),
          ),
        ]),
      );
}

class _LinkChip extends StatelessWidget {
  final String text;
  final VoidCallback onTap;
  const _LinkChip(this.text, this.onTap);

  @override
  Widget build(BuildContext context) => ActionChip(
        avatar: const Icon(Icons.open_in_new_rounded, size: 16, color: AppColors.navy),
        label: Text(text),
        onPressed: onTap,
      );
}
