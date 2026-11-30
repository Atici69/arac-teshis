import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../main.dart';
import '../services/auth.dart';
import '../services/consent.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'splash_screen.dart' show GaugeLogoPainter;

/// Üye ol / giriş yap. [onboarding] true ise ilk açılışta gösterilir ve "Şimdilik atla" ile ana sayfaya geçilir.
class AuthScreen extends StatefulWidget {
  final bool onboarding;
  const AuthScreen({super.key, this.onboarding = false});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _name = TextEditingController();
  bool _emailMode = false;
  bool _register = true;
  bool _busy = false;
  bool _hidePw = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _error = Auth.instance.lastError;
    Auth.instance.lastError = null;
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _name.dispose();
    super.dispose();
  }

  void _done() {
    if (widget.onboarding) {
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => const RootShell()));
    } else {
      Navigator.of(context).pop(true);
    }
  }

  Future<void> _run(Future<void> Function() f) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await f();
      if (mounted && Auth.instance.loggedIn) {
        showSnack(context, 'Hoş geldin, ${Auth.instance.user!.display}');
        _done();
      }
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _google() => _run(() async {
        await Auth.instance.signInWithGoogle();
      });

  Future<void> _submitEmail() async {
    final email = _email.text.trim();
    final pw = _password.text;
    if (!email.contains('@')) return setState(() => _error = 'Geçerli bir e-posta adresi yaz.');
    if (pw.length < 8) return setState(() => _error = 'Şifre en az 8 karakter olmalı.');
    await _run(() => _register
        ? Auth.instance.register(email: email, password: pw, name: _name.text.trim())
        : Auth.instance.login(email: email, password: pw));
  }

  Future<void> _skip() async {
    await Auth.instance.setPrompted();
    _done();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: widget.onboarding ? null : AppBar(),
      body: SafeArea(
        child: ListView(
          padding: EdgeInsets.fromLTRB(24, widget.onboarding ? 36 : 4, 24, 24),
          children: [
            Row(children: [
              SizedBox(width: 30, height: 30, child: CustomPaint(painter: GaugeLogoPainter(ringColor: AppColors.navy))),
              const SizedBox(width: 10),
              const Text('Göstergem', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w300)),
            ]),
            const SizedBox(height: 22),
            Text(_emailMode ? (_register ? 'Üye ol' : 'Giriş yap') : 'Hesabınla devam et',
                style: const TextStyle(fontSize: 26, fontWeight: FontWeight.w300, letterSpacing: -0.3)),
            const SizedBox(height: 8),
            const Text('Üyelik ücretsiz ve isteğe bağlı.', style: TextStyle(fontSize: 13, color: AppColors.muted)),
            const SizedBox(height: 18),
            if (!_emailMode) ...[
              for (final (icon, text) in const [
                (Icons.cloud_done_outlined, 'Araçların, karnen ve belgelerin yedeklenir'),
                (Icons.phonelink_rounded, 'Telefon değişse de kayıtların kaybolmaz'),
                (Icons.receipt_long_outlined, 'Teklif ve sipariş taleplerini takip edersin'),
              ])
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Row(children: [
                    Container(
                      width: 32,
                      height: 32,
                      decoration: const BoxDecoration(color: AppColors.accentBg, shape: BoxShape.circle),
                      child: Icon(icon, size: 17, color: AppColors.navy),
                    ),
                    const SizedBox(width: 12),
                    Expanded(child: Text(text, style: const TextStyle(fontSize: 14))),
                  ]),
                ),
              const SizedBox(height: 18),
              _GoogleButton(onPressed: _busy ? null : _google),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                icon: const Icon(Icons.mail_outline_rounded, size: 20),
                label: const Text('E-posta ile üye ol'),
                onPressed: _busy ? null : () => setState(() => _emailMode = true),
              ),
              const SizedBox(height: 6),
              Center(
                child: TextButton(
                  onPressed: _busy
                      ? null
                      : () => setState(() {
                            _emailMode = true;
                            _register = false;
                          }),
                  child: const Text('Zaten üyeyim, e-postayla giriş yap', style: TextStyle(fontSize: 13)),
                ),
              ),
            ] else ...[
              if (_register) ...[
                TextField(controller: _name, textCapitalization: TextCapitalization.words, decoration: const InputDecoration(labelText: 'Adın (isteğe bağlı)')),
                const SizedBox(height: 10),
              ],
              TextField(
                controller: _email,
                keyboardType: TextInputType.emailAddress,
                autofillHints: const [AutofillHints.email],
                decoration: const InputDecoration(labelText: 'E-posta'),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _password,
                obscureText: _hidePw,
                autofillHints: [_register ? AutofillHints.newPassword : AutofillHints.password],
                onSubmitted: (_) => _submitEmail(),
                decoration: InputDecoration(
                  labelText: _register ? 'Şifre (en az 8 karakter)' : 'Şifre',
                  suffixIcon: IconButton(
                    tooltip: _hidePw ? 'Şifreyi göster' : 'Şifreyi gizle',
                    icon: Icon(_hidePw ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                    onPressed: () => setState(() => _hidePw = !_hidePw),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy ? null : _submitEmail,
                child: _busy
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                    : Text(_register ? 'Üye ol' : 'Giriş yap'),
              ),
              const SizedBox(height: 6),
              Center(
                child: TextButton(
                  onPressed: () => setState(() => _register = !_register),
                  child: Text(_register ? 'Zaten üyeyim, giriş yap' : 'Hesabın yok mu? Üye ol', style: const TextStyle(fontSize: 13)),
                ),
              ),
              Center(
                child: TextButton(
                  onPressed: () => setState(() => _emailMode = false),
                  child: const Text('Google ile devam et', style: TextStyle(fontSize: 13, color: AppColors.muted)),
                ),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 8),
              Panel(color: AppColors.dangerBg, child: Text(_error!, style: const TextStyle(color: AppColors.danger, fontSize: 13))),
            ],
            if (_busy && !_emailMode) ...[
              const SizedBox(height: 14),
              const Center(child: CircularProgressIndicator()),
            ],
            const SizedBox(height: 18),
            Text.rich(
              TextSpan(
                style: const TextStyle(fontSize: 11, height: 1.5, color: AppColors.muted),
                children: [
                  const TextSpan(text: 'Devam ederek '),
                  WidgetSpan(child: _Link('Kullanım Koşulları', 'kullanim-kosullari')),
                  const TextSpan(text: ' ve '),
                  WidgetSpan(child: _Link('KVKK Aydınlatma Metni', 'kvkk')),
                  const TextSpan(text: '\'ni kabul etmiş olursun. Hesabını istediğin zaman Profil\'den silebilirsin.'),
                ],
              ),
            ),
            if (widget.onboarding) ...[
              const SizedBox(height: 14),
              Center(
                child: TextButton(
                  onPressed: _busy ? null : _skip,
                  child: const Text('Şimdilik atla', style: TextStyle(color: AppColors.muted)),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _Link extends StatelessWidget {
  final String text;
  final String slug;
  const _Link(this.text, this.slug);

  @override
  Widget build(BuildContext context) => GestureDetector(
        onTap: () => launchUrl(Consent.legalUrl(slug), mode: LaunchMode.externalApplication),
        child: Text(text,
            style: const TextStyle(fontSize: 11, color: AppColors.navy, decoration: TextDecoration.underline, decorationColor: AppColors.amber)),
      );
}

/// Beyaz, kenarlıklı "Google ile devam et" butonu (renkli "G" harfi ile).
class _GoogleButton extends StatelessWidget {
  final VoidCallback? onPressed;
  const _GoogleButton({required this.onPressed});

  @override
  Widget build(BuildContext context) => OutlinedButton(
        style: OutlinedButton.styleFrom(
          backgroundColor: Colors.white,
          side: const BorderSide(color: Color(0xFFD5DBE3)),
          minimumSize: const Size.fromHeight(56),
        ),
        onPressed: onPressed,
        child: const Row(mainAxisAlignment: MainAxisAlignment.center, children: [
          Text('G', style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF4285F4))),
          SizedBox(width: 12),
          Text('Google ile devam et', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w500, color: AppColors.navy)),
        ]),
      );
}
