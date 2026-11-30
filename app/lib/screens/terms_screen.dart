import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';
import '../services/auth.dart';
import '../services/consent.dart';
import 'auth_screen.dart';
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

  // Kısa, tek satırlık risk maddeleri. Ayrıntılar Kullanım Koşulları sayfasında.
  static const _risks = <(IconData, String)>[
    (Icons.info_outline_rounded, 'Sonuç ön teşhistir; servis muayenesinin yerini tutmaz.'),
    (Icons.warning_amber_rounded, 'Fren, hararet, yağ basıncı uyarısında aracı kullanma.'),
    (Icons.local_parking_rounded, 'Adaptörü park hâlinde tak; sürerken ekrana bakma.'),
    (Icons.verified_user_outlined, 'Araca sahibi ya da izin verdiği kişi (ör. tamirci) bağlanır.'),
    (Icons.delete_outline_rounded, 'Arıza kodunu silmek arızayı gidermez.'),
    (Icons.handyman_outlined, 'Onarım ve sürüş kararları senin sorumluluğunda.'),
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
    await Auth.instance.ensureLoaded();
    final askLogin = !Auth.instance.loggedIn && !await Auth.instance.prompted();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 450),
      pageBuilder: (_, __, ___) => askLogin ? const AuthScreen(onboarding: true) : const RootShell(),
      transitionsBuilder: (_, a, __, child) => FadeTransition(opacity: a, child: child),
    ));
  }

  @override
  Widget build(BuildContext context) {
    const muted = TextStyle(fontSize: 12, height: 1.4, color: AppColors.muted);
    return Scaffold(
      body: SafeArea(
        child: Column(children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(24, 28, 24, 8),
              children: [
                const Text('Kullanmadan önce',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w300, letterSpacing: -0.2)),
                const SizedBox(height: 4),
                const Text('Göstergem\'i güvenle kullanman için kısaca:', style: muted),
                const SizedBox(height: 16),
                for (final r in _risks)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 6),
                    child: Row(children: [
                      Container(
                        width: 28,
                        height: 28,
                        decoration: const BoxDecoration(color: AppColors.accentBg, shape: BoxShape.circle),
                        child: Icon(r.$1, size: 15, color: AppColors.navy),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(r.$2,
                            style: const TextStyle(fontSize: 13, height: 1.35, fontWeight: FontWeight.w400)),
                      ),
                    ]),
                  ),
                const SizedBox(height: 10),
                Wrap(spacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                  _TextLink('Kullanım Koşulları', () => _open('kullanim-kosullari')),
                  const Text('·', style: muted),
                  _TextLink('KVKK', () => _open('kvkk')),
                  const Text('·', style: muted),
                  _TextLink('Gizlilik', () => _open('gizlilik')),
                ]),
                const SizedBox(height: 14),
                const Divider(height: 1, color: AppColors.border),
                const SizedBox(height: 6),
                _CheckRow(
                  value: _accepted,
                  onChanged: (v) => setState(() => _accepted = v),
                  child: const Text('Kullanım koşullarını ve riskleri okudum, kabul ediyorum.',
                      style: TextStyle(fontSize: 13, height: 1.35, fontWeight: FontWeight.w500)),
                ),
                _CheckRow(
                  value: _ai,
                  onChanged: (v) => setState(() => _ai = v),
                  child: Text.rich(
                    TextSpan(style: muted, children: [
                      const TextSpan(text: 'İsteğe bağlı: ', style: TextStyle(fontWeight: FontWeight.w500)),
                      const TextSpan(
                          text: 'Fotoğraf ve belirtilerimin yapay zekâ teşhisi için yurt dışına (Anthropic, ABD) '
                              'aktarılmasına açık rıza veriyorum. '),
                      WidgetSpan(
                        alignment: PlaceholderAlignment.baseline,
                        baseline: TextBaseline.alphabetic,
                        child: _TextLink('Açık Rıza Metni', () => _open('acik-riza')),
                      ),
                    ]),
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 16),
            child: AnimatedOpacity(
              opacity: _accepted ? 1 : 0.45,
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
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () => onChanged(!value),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            SizedBox(
              width: 32,
              height: 32,
              child: Checkbox(
                value: value,
                onChanged: (v) => onChanged(v ?? false),
                activeColor: AppColors.navy,
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                side: const BorderSide(color: Color(0xFFB8C2D1), width: 1.4),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(child: Padding(padding: const EdgeInsets.only(top: 7), child: child)),
          ]),
        ),
      );
}

class _TextLink extends StatelessWidget {
  final String text;
  final VoidCallback onTap;
  const _TextLink(this.text, this.onTap);

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: onTap,
        child: Text(text,
            style: const TextStyle(
                fontSize: 12,
                color: AppColors.navy,
                decoration: TextDecoration.underline,
                decorationColor: AppColors.amber)),
      );
}
