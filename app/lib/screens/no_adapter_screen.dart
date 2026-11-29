import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/api_client.dart';
import '../services/telemetry.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'diagnosis_result_screen.dart';
import 'fault_detail_screen.dart';

/// Adaptör olmadan teşhis: gösterge paneli fotoğrafı, arıza kodu yazma veya belirti anlatma.
class NoAdapterScreen extends StatefulWidget {
  const NoAdapterScreen({super.key});

  @override
  State<NoAdapterScreen> createState() => _NoAdapterScreenState();
}

class _NoAdapterScreenState extends State<NoAdapterScreen> {
  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 3,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Adaptörsüz teşhis'),
          bottom: const TabBar(
            indicatorColor: AppColors.accent,
            labelColor: AppColors.accent,
            unselectedLabelColor: AppColors.muted,
            tabs: [Tab(text: 'Fotoğraf'), Tab(text: 'Kod yaz'), Tab(text: 'Belirti anlat')],
          ),
        ),
        body: const SafeArea(
          child: TabBarView(children: [_PhotoTab(), _CodeTab(), _SymptomTab()]),
        ),
      ),
    );
  }
}

// ----------------------------------------------------------------------- Fotoğraf

class _PhotoTab extends StatefulWidget {
  const _PhotoTab();

  @override
  State<_PhotoTab> createState() => _PhotoTabState();
}

class _PhotoTabState extends State<_PhotoTab> {
  final _picker = ImagePicker();
  bool _loading = false;

  Future<void> _pick(ImageSource source) async {
    final file = await _picker.pickImage(source: source, maxWidth: 1600, imageQuality: 80);
    if (file == null) return;
    setState(() => _loading = true);
    try {
      final bytes = await file.readAsBytes();
      final mime = file.mimeType ?? (file.name.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg');
      final result = await ApiClient.instance.analyzeDashboardPhoto(bytes, mime);
      Telemetry.instance.track('photo_analysis', category: result.serviceCategory);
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
          decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(20)),
          child: Center(
            child: _loading
                ? const Column(mainAxisSize: MainAxisSize.min, children: [
                    CircularProgressIndicator(color: AppColors.amber),
                    SizedBox(height: 14),
                    Text('Lambalar tanınıyor…', style: TextStyle(color: Colors.white)),
                  ])
                : const Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.dashboard_outlined, size: 56, color: AppColors.amber),
                    SizedBox(height: 12),
                    Text('Gösterge panelinin fotoğrafını çek', style: TextStyle(fontWeight: FontWeight.w600, color: Colors.white)),
                  ]),
          ),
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
        const Text('Arıza kodu', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
        const SizedBox(height: 8),
        TextField(
          controller: _ctrl,
          textCapitalization: TextCapitalization.characters,
          maxLength: 5,
          style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600, letterSpacing: 1.2),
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
    setState(() => _loading = true);
    try {
      final r = await ApiClient.instance.analyzeSymptoms(
        text,
        vehicle: _vehicle.text.trim().isEmpty ? null : _vehicle.text.trim(),
      );
      Telemetry.instance.track('symptom_analysis', category: r.serviceCategory);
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
        const Text('Aracında ne oluyor?', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600)),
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
