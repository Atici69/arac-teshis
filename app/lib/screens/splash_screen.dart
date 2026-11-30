import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../main.dart';
import '../services/consent.dart';
import '../theme.dart';
import 'auth_screen.dart';
import 'terms_screen.dart';
import '../services/auth.dart';

/// Açılış ekranı: gösterge halkası çizilir, ibre dönerek yerine oturur,
/// ardından "Göstergem" yazısı ve slogan yumuşakça belirir.
///
/// İlk girişte altta "Başla" butonu çıkar; sonraki açılışlarda animasyon
/// bitince uygulama kendiliğinden ana sayfaya geçer.
class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  static const slogan = 'Arızanı telefonundan öğren';
  static const _seenKey = 'splash_seen_v1';

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 2800));

  /// null: henüz bilinmiyor, true: ilk giriş (Başla butonu gösterilir).
  bool? _firstLaunch;
  bool _leaving = false;

  Animation<double> _seg(double from, double to, [Curve curve = Curves.easeOutCubic]) =>
      CurvedAnimation(parent: _c, curve: Interval(from, to, curve: curve));

  late final _ring = _seg(0.05, 0.55, Curves.easeInOutCubic);
  late final _hub = _seg(0.30, 0.45);
  late final _needle = _seg(0.33, 0.78, Curves.easeOutBack);
  late final _glow = _seg(0.45, 0.95);
  late final _word = _seg(0.58, 0.92);
  late final _tag = _seg(0.75, 1.0);
  late final _bar = _seg(0.02, 1.0, Curves.easeInOutCubic);

  @override
  void initState() {
    super.initState();
    _loadFirstLaunch();
    _c.addStatusListener((s) {
      if (s == AnimationStatus.completed && _firstLaunch == false) _continue();
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Telefonda "hareketi azalt" açıksa animasyonu atla.
    if (MediaQuery.of(context).disableAnimations) {
      _c.value = 1;
    } else if (!_c.isAnimating && _c.value == 0) {
      _c.forward();
    }
  }

  Future<void> _loadFirstLaunch() async {
    var first = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      first = !(prefs.getBool(SplashScreen._seenKey) ?? false);
    } catch (_) {
      // Depolama okunamazsa ilk giriş gibi davran (Başla butonu görünür).
    }
    if (!mounted) return;
    setState(() => _firstLaunch = first);
    if (!first && _c.isCompleted) _continue();
  }

  Future<void> _continue() async {
    if (_leaving) return;
    _leaving = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(SplashScreen._seenKey, true);
    } catch (_) {}
    // Kullanım koşulları kabul edilmediyse (veya değiştiyse) önce onay ekranı.
    final accepted = await Consent.instance.termsAccepted();
    await Auth.instance.ensureLoaded();
    final askLogin = !Auth.instance.loggedIn && !await Auth.instance.prompted();
    if (!mounted) return;
    Navigator.of(context).pushReplacement(PageRouteBuilder(
      transitionDuration: const Duration(milliseconds: 600),
      pageBuilder: (_, __, ___) => !accepted
          ? const TermsScreen()
          : askLogin
              ? const AuthScreen(onboarding: true)
              : const RootShell(),
      transitionsBuilder: (_, a, __, child) => FadeTransition(
        opacity: CurvedAnimation(parent: a, curve: Curves.easeOut),
        child: child,
      ),
    ));
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.navy,
      body: SafeArea(
        child: AnimatedBuilder(
          animation: _c,
          builder: (context, _) {
            final showButton = _firstLaunch == true && _c.value > 0.85;
            return Padding(
              padding: const EdgeInsets.fromLTRB(32, 0, 32, 36),
              child: Column(children: [
                const Spacer(flex: 3),
                // Logo
                SizedBox(
                  width: 190,
                  height: 190,
                  child: Stack(alignment: Alignment.center, children: [
                    Opacity(
                      opacity: _glow.value * 0.9,
                      child: Transform.scale(
                        scale: 0.6 + 0.4 * _glow.value,
                        child: Container(
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: RadialGradient(colors: [
                              AppColors.amber.withValues(alpha: 0.35),
                              AppColors.amber.withValues(alpha: 0),
                            ], stops: const [0, 0.7]),
                          ),
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 128,
                      height: 128,
                      child: CustomPaint(
                        painter: GaugeLogoPainter(ring: _ring.value, needle: _needle.value, hub: _hub.value),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 18),
                // Marka adı: geniş aralıkla başlar, toplanarak yükselir.
                Opacity(
                  opacity: _word.value,
                  child: Transform.translate(
                    offset: Offset(0, 12 * (1 - _word.value)),
                    child: Text(
                      'Göstergem',
                      style: GoogleFonts.manrope(
                        color: Colors.white,
                        fontSize: 40,
                        fontWeight: FontWeight.w200,
                        letterSpacing: 0.4 + 6 * (1 - _word.value),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Opacity(
                  opacity: _tag.value,
                  child: Transform.translate(
                    offset: Offset(0, 8 * (1 - _tag.value)),
                    child: Text(
                      SplashScreen.slogan,
                      style: GoogleFonts.manrope(
                        color: const Color(0xFFC9D2DE),
                        fontSize: 15,
                        fontWeight: FontWeight.w300,
                        letterSpacing: 0.6,
                      ),
                    ),
                  ),
                ),
                const Spacer(flex: 4),
                AnimatedOpacity(
                  opacity: showButton ? 1 : 0,
                  duration: const Duration(milliseconds: 500),
                  child: AnimatedSlide(
                    offset: showButton ? Offset.zero : const Offset(0, 0.3),
                    duration: const Duration(milliseconds: 500),
                    curve: Curves.easeOutCubic,
                    child: IgnorePointer(
                      ignoring: !showButton,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(999),
                          boxShadow: softShadow(AppColors.amber, 0.8),
                        ),
                        child: SizedBox(
                          width: double.infinity,
                          child: FilledButton(onPressed: _continue, child: const Text('Başla')),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 22),
                // İnce ilerleme çizgisi
                ClipRRect(
                  borderRadius: BorderRadius.circular(1),
                  child: SizedBox(
                    width: 96,
                    height: 2,
                    child: LinearProgressIndicator(
                      value: _bar.value,
                      backgroundColor: const Color(0xFF24364F),
                      color: AppColors.amber,
                    ),
                  ),
                ),
              ]),
            );
          },
        ),
      ),
    );
  }
}

/// Göstergem logosu: halka + turuncu ibre + merkez göbek.
/// [ring], [needle], [hub] 0..1 arası animasyon değerleridir (1 = tam logo).
class GaugeLogoPainter extends CustomPainter {
  final double ring;
  final double needle;
  final double hub;
  final Color ringColor;

  GaugeLogoPainter({this.ring = 1, this.needle = 1, this.hub = 1, this.ringColor = Colors.white});

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.shortestSide / 28; // logo 28 birimlik ızgarada çizildi
    final c = size.center(Offset.zero);
    final r = 12 * s;
    final stroke = 1.1 * s;

    canvas.drawCircle(
      c,
      r,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..color = ringColor.withValues(alpha: 0.14),
    );
    if (ring > 0) {
      canvas.drawArc(
        Rect.fromCircle(center: c, radius: r),
        math.pi * 0.75, // sol alttan başlar, gösterge gibi
        math.pi * 2 * ring,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = stroke
          ..strokeCap = StrokeCap.round
          ..color = ringColor.withValues(alpha: 0.2 + 0.8 * ring),
      );
    }

    if (needle > 0) {
      // -135°'den başlayıp (hafif taşarak) 0°'ye oturur; 0° = sağ üste bakış.
      final angle = (-135 + 135 * needle) * math.pi / 180;
      canvas.save();
      canvas.translate(c.dx, c.dy);
      canvas.rotate(angle);
      canvas.drawLine(
        Offset.zero,
        Offset(6 * s, -6 * s),
        Paint()
          ..strokeWidth = 1.5 * s
          ..strokeCap = StrokeCap.round
          ..color = AppColors.amber.withValues(alpha: needle.clamp(0.0, 1.0)),
      );
      canvas.restore();
    }

    if (hub > 0) {
      canvas.drawCircle(c, 1.6 * s * hub, Paint()..color = ringColor);
    }
  }

  @override
  bool shouldRepaint(covariant GaugeLogoPainter old) =>
      old.ring != ring || old.needle != needle || old.hub != hub || old.ringColor != ringColor;
}
