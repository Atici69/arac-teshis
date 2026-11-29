import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/api_client.dart';
import '../services/garage.dart';
import '../services/telemetry.dart';
import '../theme.dart';
import '../widgets/ai_consent.dart';
import '../widgets/common.dart';
import 'diagnosis_result_screen.dart';
import 'fault_detail_screen.dart';

/// Adaptör olmadan teşhis: gösterge paneli fotoğrafı, arıza kodu yazma veya belirti anlatma.
class NoAdapterScreen extends StatefulWidget {
  /// 0: Fotoğraf (kamera), 1: Kod yaz, 2: Belirti anlat.
  final int initialTab;

  /// Android kamera açıkken uygulamayı kapattıysa, geri dönüşte kurtarılan fotoğraf.
  /// Verilirse fotoğraf sekmesi açılır ve fotoğraf hemen incelenir.
  final XFile? recoveredPhoto;
  const NoAdapterScreen({super.key, this.initialTab = 0, this.recoveredPhoto});

  @override
  State<NoAdapterScreen> createState() => _NoAdapterScreenState();
}

class _NoAdapterScreenState extends State<NoAdapterScreen> {
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      initialIndex: widget.initialTab.clamp(0, 2),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Adaptörsüz teşhis'),
          bottom: const TabBar(
            tabs: [Tab(text: 'Fotoğraf'), Tab(text: 'Kod yaz'), Tab(text: 'Belirti anlat')],
          ),
        ),
        body: SafeArea(
          child: TabBarView(children: [_PhotoTab(recovered: widget.recoveredPhoto), const _CodeTab(), const _SymptomTab()]),
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------------- Fotoğraf

class _PhotoTab extends StatefulWidget {
  final XFile? recovered;
  const _PhotoTab({this.recovered});

  @override
  State<_PhotoTab> createState() => _PhotoTabState();
}

class _PhotoTabState extends State<_PhotoTab> {
  final _picker = ImagePicker();
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    final r = widget.recovered;
    if (r != null) WidgetsBinding.instance.addPostFrameCallback((_) => _analyze(r));
  }

  Future<void> _pick(ImageSource source) async {
    if (!await ensureAiConsent(context)) return;
    if (!mounted) return;
    final XFile? file;
    try {
      file = await _picker.pickImage(source: source, maxWidth: 1600, imageQuality: 80);
    } catch (e) {
      if (mounted) showSnack(context, 'Kamera açılamadı. Kamera iznini kontrol edip tekrar dene.');
      return;
    }
    if (file == null) return;
    await _analyze(file);
  }

  Future<void> _analyze(XFile file) async {
    if (!mounted) return;
    // Kurtarılan fotoğrafta da rıza kontrolü (normalde çekmeden önce sorulmuştur).
    if (!await ensureAiConsent(context) || !mounted) return;
    setState(() => _loading = true);
    try {
      final bytes = await file.readAsBytes();
      final mime = file.mimeType ?? (file.name.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg');
      final result = await ApiClient.instance.analyzeDashboardPhoto(bytes, mime);
      Telemetry.instance.track('photo_analysis', category: result.serviceCategory);
      await recordDiagnosis('photo', 'Fotoğraf teşhisi', result);
      if (!mounted) return;
      Navigator.push(context, MaterialPageRoute(
        builder: (_) => DiagnosisResultScreen(result: result, fromPhoto: true),
      ));
    } catch (e) {
      if (mounted) showSnack(context, e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        Container(
          height: 300,
          decoration: BoxDecoration(
            color: AppColors.navy,
            borderRadius: BorderRadius.circular(28),
            boxShadow: softShadow(AppColors.navy, 0.45),
          ),
          child: Stack(children: [
            // Vizör köşeleri
            for (final a in const [Alignment.topLeft, Alignment.topRight, Alignment.bottomLeft, Alignment.bottomRight])
              Align(alignment: a, child: Padding(padding: const EdgeInsets.all(20), child: _Corner(a))),
            Center(
              child: _loading
                  ? const Column(mainAxisSize: MainAxisSize.min, children: [
                      CircularProgressIndicator(color: AppColors.amber, strokeWidth: 2),
                      SizedBox(height: 14),
                      Text('Lambalar tanınıyor…', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w300)),
                    ])
                  : const Column(mainAxisSize: MainAxisSize.min, children: [
                      Icon(Icons.dashboard_outlined, size: 52, color: AppColors.amber),
                      SizedBox(height: 14),
                      Text('Yanan lambayı çerçeveye al',
                          style: TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w400)),
                    ]),
            ),
          ]),
        ),
        const SizedBox(height: 14),
        const Text(
          'Kontağı açık tut, yanan tüm lambalar görünsün. Fotoğraf sadece teşhis için kullanılır, saklanmaz.',
          style: TextStyle(fontSize: 13, height: 1.45, color: AppColors.muted),
        ),
        const SizedBox(height: 20),
        Row(children: [
          Expanded(
            child: OutlinedButton(
              onPressed: _loading ? null : () => _pick(ImageSource.gallery),
              child: const Text('Galeriden seç'),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(
              onPressed: _loading ? null : () => _pick(ImageSource.camera),
              child: const Text('Fotoğraf çek'),
            ),
          ),
        ]),
      ],
    );
  }
}

// ----------------------------------------------------------------------- Kod yaz

class _CodeTab extends StatefulWidget {
  const _CodeTab();

  @override
  State<_CodeTab> createState() => _CodeTabState();
}

class _CodeTabState extends State<_CodeTab> {
  final _ctrl = TextEditingController();
  static final _valid = RegExp(r'^[PCBU][0-3][0-9A-F]{3}$');

  void _go([String? preset]) {
    final code = (preset ?? _ctrl.text).trim().toUpperCase().replaceAll(' ', '');
    if (!_valid.hasMatch(code)) {
      showSnack(context, 'Kod P, C, B veya U ile başlayan 5 karakter olmalı (örn. P0300).');
      return;
    }
    Navigator.push(context, MaterialPageRoute(builder: (_) => FaultDetailScreen(code: code)));
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('Arıza kodu', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
        const SizedBox(height: 8),
        TextField(
          controller: _ctrl,
          textCapitalization: TextCapitalization.characters,
          maxLength: 5,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500, letterSpacing: 1.2),
          decoration: const InputDecoration(hintText: 'Örn. P0300', counterText: ''),
          onSubmitted: (_) => _go(),
        ),
        const SizedBox(height: 10),
        const Text(
          'Servisten ya da başka bir cihazdan aldığın kodu yaz.',
          style: TextStyle(fontSize: 13, color: AppColors.muted),
        ),
        const SizedBox(height: 18),
        const SectionLabel('Sık arananlar'),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final c in ['P0300', 'P0420', 'P2002', 'P0401', 'P0171', 'P0299'])
            ActionChip(label: Text(c), onPressed: () => _go(c)),
        ]),
        const SizedBox(height: 24),
        FilledButton(onPressed: _go, child: const Text('Kodu çözümle')),
      ],
    );
  }
}

// ----------------------------------------------------------------------- Belirti

class _SymptomTab extends StatefulWidget {
  const _SymptomTab();

  @override
  State<_SymptomTab> createState() => _SymptomTabState();
}

class _SymptomTabState extends State<_SymptomTab> {
  final _ctrl = TextEditingController();
  final _vehicle = TextEditingController();
  final Set<String> _tags = {};
  bool _loading = false;

  static const _quick = ['Ses geliyor', 'Titreşim', 'Duman', 'Hararet', 'Güç kaybı', 'Marş zor alıyor', 'Koku'];

  Future<void> _go() async {
    final text = [_ctrl.text.trim(), if (_tags.isNotEmpty) 'Belirtiler: ${_tags.join(', ')}']
        .where((s) => s.isNotEmpty)
        .join('. ');
    if (text.length < 5) {
      showSnack(context, 'Aracında ne olduğunu biraz anlat.');
      return;
    }
    if (!await ensureAiConsent(context) || !mounted) return;
    setState(() => _loading = true);
    try {
      final r = await ApiClient.instance.analyzeSymptoms(
        text,
        vehicle: _vehicle.text.trim().isEmpty ? null : _vehicle.text.trim(),
      );
      Telemetry.instance.track('symptom_analysis', category: r.serviceCategory);
      await recordDiagnosis('symptom', 'Belirti teşhisi', r);
      if (!mounted) return;
      Navigator.push(context, MaterialPageRoute(builder: (_) => DiagnosisResultScreen(result: r)));
    } catch (e) {
      if (mounted) showSnack(context, e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    _vehicle.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Text('Aracında ne oluyor?', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500)),
        const SizedBox(height: 8),
        TextField(
          controller: _ctrl,
          minLines: 4,
          maxLines: 7,
          decoration: const InputDecoration(
            hintText: 'Örn. Sarı motor lambası yandı, yokuşta güç kaybı var, egzozdan siyah duman çıkıyor',
          ),
        ),
        const SizedBox(height: 12),
        Wrap(spacing: 8, runSpacing: 8, children: [
          for (final t in _quick)
            FilterChip(
              label: Text(t),
              selected: _tags.contains(t),
              onSelected: (v) => setState(() {
                if (v) {
                  _tags.add(t);
                } else {
                  _tags.remove(t);
                }
              }),
            ),
        ]),
        const SizedBox(height: 16),
        TextField(
          controller: _vehicle,
          decoration: const InputDecoration(hintText: 'Araç (isteğe bağlı): marka, model, yıl, yakıt'),
        ),
        const SizedBox(height: 24),
        FilledButton(
          onPressed: _loading ? null : _go,
          child: _loading
              ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
              : const Text('Teşhis et'),
        ),
      ],
    );
  }
}

/// Kamera vizörünün turuncu, yuvarlatılmış köşe çizgisi.
class _Corner extends StatelessWidget {
  final Alignment a;
  const _Corner(this.a);

  @override
  Widget build(BuildContext context) => SizedBox(
        width: 34,
        height: 34,
        child: CustomPaint(painter: _CornerPainter(a)),
      );
}

class _CornerPainter extends CustomPainter {
  final Alignment a;
  _CornerPainter(this.a);

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppColors.amber
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    // Sol üst köşe çizilir, diğerleri aynalanır.
    canvas.save();
    canvas.translate(a.x > 0 ? size.width : 0, a.y > 0 ? size.height : 0);
    canvas.scale(a.x > 0 ? -1 : 1, a.y > 0 ? -1 : 1);
    const r = 16.0;
    final path = Path()
      ..moveTo(1, size.height)
      ..lineTo(1, r)
      ..arcToPoint(const Offset(r, 1), radius: const Radius.circular(r - 1))
      ..lineTo(size.width, 1);
    canvas.drawPath(path, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CornerPainter old) => old.a != a;
}

/// Fotoğraf / belirti teşhisini aracın karnesine yazar.
Future<void> recordDiagnosis(String kind, String title, DiagnosisResult r) async {
  final sev = r.findings.isEmpty
      ? null
      : r.findings.map((f) => f.severity).reduce((a, b) => a.index <= b.index ? a : b);
  await Garage.instance.addHistory(
    kind: kind,
    title: r.findings.isEmpty ? title : '$title · ${r.findings.map((f) => f.name).take(2).join(', ')}',
    detail: r.summary,
    severity: sev,
  );
}
