import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../obd/dtc_database.dart';
import '../services/api_client.dart';
import '../services/consent.dart';
import '../services/garage.dart';
import '../services/telemetry.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'services_screen.dart';

/// Servisler sekmesi: son arızanın fiyatı, doğrulanmış çözümler, teklif/fiyat/usta talepleri ve yakın servisler.
class ServicesHub extends StatelessWidget {
  const ServicesHub({super.key});

  @override
  Widget build(BuildContext context) {
    final g = Garage.instance;
    return ListenableBuilder(
      listenable: g,
      builder: (context, _) {
        final v = g.active;
        final lastCode = v == null
            ? null
            : g.historyOf(v.id).where((h) => h.codes.isNotEmpty).map((h) => h.codes.first).firstOrNull;
        final info = lastCode == null ? null : lookupDtc(lastCode);
        return ServicesScreen(
          key: ValueKey(info?.serviceCategory ?? 'genel'),
          category: info?.serviceCategory ?? 'genel',
          reason: lastCode,
          header: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('Servisler', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w300)),
            const SizedBox(height: 14),
            if (lastCode != null) _DiagnosisCard(code: lastCode, title: info!.title, vehicle: v),
            if (lastCode != null) const SizedBox(height: 12),
            GridView.count(
              crossAxisCount: 2,
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              crossAxisSpacing: 10,
              mainAxisSpacing: 10,
              childAspectRatio: 2.1,
              children: [
                _Action('Teklif iste', 'Servislerden fiyat al', () => showQuoteSheet(context, kind: 'quote', subject: lastCode == null ? '' : '$lastCode · ${info!.title}')),
                _Action('Fiyat kontrolü', 'Söylenen fiyat makul mü?', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const PriceCheckScreen()))),
                _Action('Ustaya sor', 'Sorunu yaz, usta dönsün', () => showQuoteSheet(context, kind: 'ask', subject: lastCode ?? '')),
                _Action('Randevularım', '${g.quotes.length} talep', () => Navigator.push(context, MaterialPageRoute(builder: (_) => const RequestsScreen()))),
              ],
            ),
            const SizedBox(height: 18),
            const Text('Yakındaki servisler', style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
          ]),
        );
      },
    );
  }
}

class _Action extends StatelessWidget {
  final String title;
  final String sub;
  final VoidCallback onTap;
  const _Action(this.title, this.sub, this.onTap);

  @override
  Widget build(BuildContext context) => Panel(
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.center, children: [
          Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
          const SizedBox(height: 2),
          Text(sub, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
        ]),
      );
}

String tl(int n) => '₺${trNum(n)}';

/// Son arıza: fiyat aralığı ve doğrulanmış çözümler.
class _DiagnosisCard extends StatefulWidget {
  final String code;
  final String title;
  final Vehicle? vehicle;
  const _DiagnosisCard({required this.code, required this.title, required this.vehicle});

  @override
  State<_DiagnosisCard> createState() => _DiagnosisCardState();
}

class _DiagnosisCardState extends State<_DiagnosisCard> {
  CostEstimate? _cost;
  FixStats? _fixes;
  bool _costLoading = false;
  String? _costError;

  String? get _vehicleText {
    final v = widget.vehicle;
    if (v == null || v.name.trim().isEmpty) return null;
    return [v.title, if (v.year != null) '${v.year}', v.fuel.label].join(' ');
  }

  @override
  void initState() {
    super.initState();
    ApiClient.instance.fixStats(widget.code).then((f) {
      if (mounted) setState(() => _fixes = f);
    }).catchError((_) {});
  }

  Future<void> _loadCost() async {
    setState(() {
      _costLoading = true;
      _costError = null;
    });
    try {
      final c = await ApiClient.instance.costEstimate(code: widget.code, vehicle: _vehicleText);
      if (mounted) setState(() => _cost = c);
    } catch (e) {
      if (mounted) setState(() => _costError = e.toString());
    } finally {
      if (mounted) setState(() => _costLoading = false);
    }
  }

  Future<void> _reportFix() async {
    final options = _fixes?.options ?? const ['Buji', 'Ateşleme bobini', 'Sensör değişimi', 'Diğer'];
    final fix = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheet) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${widget.code} neyle çözüldü?', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
            const SizedBox(height: 4),
            const Text('Bildirimin, aynı arızayı yaşayanlara yol gösterir. Kimliğin paylaşılmaz.',
                style: TextStyle(fontSize: 12, color: AppColors.muted)),
            const SizedBox(height: 14),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final o in options) ActionChip(label: Text(o), onPressed: () => Navigator.pop(sheet, o)),
            ]),
          ]),
        ),
      ),
    );
    if (fix == null) return;
    try {
      await ApiClient.instance.addFix(widget.code, fix);
      await Garage.instance.addHistory(kind: 'fix', title: '${widget.code} giderildi · $fix', codes: [widget.code]);
      if (mounted) showSnack(context, 'Teşekkürler, kaydedildi.');
    } catch (e) {
      if (mounted) showSnack(context, e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final f = _fixes;
    return Panel(
      padding: const EdgeInsets.all(16),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Son arıza · ${widget.code}', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
        const SizedBox(height: 2),
        Text(widget.title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w500)),
        const SizedBox(height: 12),
        if (_cost != null) ...[
          const Text('Bu arıza ne tutar?', style: TextStyle(fontSize: 12, color: AppColors.muted)),
          Text('${tl(_cost!.min)} – ${tl(_cost!.max)}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w300)),
          if (_cost!.items.isNotEmpty)
            Text(_cost!.items.join(' · '), style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          if (_cost!.note.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(_cost!.note, style: const TextStyle(fontSize: 12, height: 1.4)),
          ],
          const SizedBox(height: 4),
          const Text('Yapay zekâ tahminidir; özel servis ortalaması. Kesin fiyatı servis verir.',
              style: TextStyle(fontSize: 11, color: AppColors.muted)),
        ] else
          OutlinedButton(
            onPressed: _costLoading ? null : _loadCost,
            child: _costLoading
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                : const Text('Bu arıza ne tutar?'),
          ),
        if (_costError != null) ...[
          const SizedBox(height: 6),
          Text(_costError!, style: const TextStyle(fontSize: 12, color: AppColors.danger)),
        ],
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(color: AppColors.bg, borderRadius: BorderRadius.circular(14)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Doğrulanmış çözümler', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
            const SizedBox(height: 6),
            if (f == null)
              const Text('Yükleniyor…', style: TextStyle(fontSize: 12, color: AppColors.muted))
            else if (f.fixes.isEmpty)
              Text('Bu kod için henüz yeterli bildirim yok (${f.total}).', style: const TextStyle(fontSize: 12, color: AppColors.muted))
            else
              for (final x in f.fixes)
                Padding(
                  padding: const EdgeInsets.only(bottom: 3),
                  child: Row(children: [
                    Expanded(child: Text(x.fix, style: const TextStyle(fontSize: 12))),
                    Text('%${x.pct}', style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                  ]),
                ),
            if (f != null && f.fixes.isNotEmpty)
              Text('${f.total} kullanıcı bildirimi', style: const TextStyle(fontSize: 11, color: AppColors.muted)),
            const SizedBox(height: 4),
            GestureDetector(
              onTap: _reportFix,
              child: const Text('Arızan çözüldü mü? Neyle çözüldüğünü bildir',
                  style: TextStyle(fontSize: 12, decoration: TextDecoration.underline, decorationColor: AppColors.amber)),
            ),
          ]),
        ),
      ]),
    );
  }
}

// ------------------------------------------------------------------ talep formu

/// Teklif isteği ('quote'), fiyat kontrolü ('price') veya ustaya sor ('ask') formu.
Future<void> showQuoteSheet(BuildContext context, {required String kind, String subject = '', int? priceTry, String detail = ''}) async {
  final g = Garage.instance;
  final v = g.active;
  final name = TextEditingController();
  final phone = TextEditingController();
  final city = TextEditingController();
  final subj = TextEditingController(text: subject);
  final det = TextEditingController(text: detail);
  final title = switch (kind) {
    'order' => 'Sipariş talebi',
    'ask' => 'Ustaya sor',
    'price' => 'Fiyatı uzmana sor',
    _ => 'Servislerden teklif iste',
  };
  final sent = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (sheet) => _QuoteForm(
      title: title,
      kind: kind,
      name: name,
      phone: phone,
      city: city,
      subject: subj,
      detail: det,
      onSend: () async {
        await ApiClient.instance.sendQuote({
          'kind': kind,
          'name': name.text.trim(),
          'phone': phone.text.trim(),
          'city': city.text.trim(),
          'vehicle': v == null ? null : [v.title, if (v.year != null) '${v.year}', v.fuel.label, if (v.km != null) '${v.km} km'].join(' · '),
          'subject': subj.text.trim(),
          'detail': det.text.trim(),
          'priceTry': priceTry,
        });
        Telemetry.instance.track('service_contact');
        await g.addQuote(g.newQuote(v?.title ?? '', '$title · ${subj.text.trim()}'));
      },
    ),
  );
  if (sent == true && context.mounted) {
    showSnack(context, 'Talebin alındı. En kısa sürede seni arayacağız.');
  }
}

class _QuoteForm extends StatefulWidget {
  final String title;
  final String kind;
  final TextEditingController name, phone, city, subject, detail;
  final Future<void> Function() onSend;
  const _QuoteForm({
    required this.title,
    required this.kind,
    required this.name,
    required this.phone,
    required this.city,
    required this.subject,
    required this.detail,
    required this.onSend,
  });

  @override
  State<_QuoteForm> createState() => _QuoteFormState();
}

class _QuoteFormState extends State<_QuoteForm> {
  bool _consent = false;
  bool _busy = false;
  String? _error;

  Future<void> _send() async {
    if (widget.phone.text.replaceAll(RegExp(r'\D'), '').length < 10) {
      setState(() => _error = 'Geçerli bir telefon numarası yaz.');
      return;
    }
    if (widget.subject.text.trim().length < 3) {
      setState(() => _error = 'Konuyu yaz (örn. arıza kodu veya yapılacak iş).');
      return;
    }
    if (!_consent) {
      setState(() => _error = 'Devam etmek için onay kutusunu işaretle.');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.onSend();
      if (mounted) Navigator.pop(context, true);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + MediaQuery.of(context).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
            const SizedBox(height: 4),
            Text(
              switch (widget.kind) {
                'ask' => 'Sorunu yaz; onaylı ustalarımızdan biri seni arasın veya yazsın.',
                'order' => 'Online ödeme yakında. Talebini bırak, ödeme ve kargo için seni arayalım.',
                _ => 'Talebini anlaşmalı servislere iletiriz; teklifleri seninle paylaşırız.',
              },
              style: const TextStyle(fontSize: 12, color: AppColors.muted),
            ),
            const SizedBox(height: 14),
            TextField(controller: widget.subject, decoration: const InputDecoration(labelText: 'Konu (arıza kodu / yapılacak iş)')),
            const SizedBox(height: 10),
            TextField(controller: widget.detail, minLines: 2, maxLines: 4, decoration: const InputDecoration(labelText: 'Açıklama (isteğe bağlı)')),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: TextField(controller: widget.name, decoration: const InputDecoration(labelText: 'Adın'))),
              const SizedBox(width: 10),
              Expanded(child: TextField(controller: widget.city, decoration: const InputDecoration(labelText: 'İl / ilçe'))),
            ]),
            const SizedBox(height: 10),
            TextField(
              controller: widget.phone,
              keyboardType: TextInputType.phone,
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[\d+ ]'))],
              decoration: const InputDecoration(labelText: 'Telefon *'),
            ),
            const SizedBox(height: 8),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              value: _consent,
              activeColor: AppColors.navy,
              onChanged: (v) => setState(() => _consent = v ?? false),
              title: Text(
                  widget.kind == 'order'
                      ? 'Bilgilerimin siparişim için işlenmesini kabul ediyorum.'
                      : 'Bilgilerimin talebim için servislerle paylaşılmasını kabul ediyorum.',
                  style: const TextStyle(fontSize: 12)),
              subtitle: GestureDetector(
                onTap: () => launchUrl(Consent.legalUrl('kvkk'), mode: LaunchMode.externalApplication),
                child: const Text('KVKK Aydınlatma Metni', style: TextStyle(fontSize: 12, decoration: TextDecoration.underline)),
              ),
            ),
            if (_error != null) Text(_error!, style: const TextStyle(fontSize: 12, color: AppColors.danger)),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: _busy ? null : _send,
              child: _busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)) : const Text('Gönder'),
            ),
          ]),
        ),
      );
}

// ------------------------------------------------------------------ fiyat kontrolü

/// "Servis şu fiyatı söyledi, makul mü?"
class PriceCheckScreen extends StatefulWidget {
  const PriceCheckScreen({super.key});

  @override
  State<PriceCheckScreen> createState() => _PriceCheckScreenState();
}

class _PriceCheckScreenState extends State<PriceCheckScreen> {
  final _repair = TextEditingController();
  final _price = TextEditingController();
  CostEstimate? _est;
  bool _busy = false;
  String? _error;

  @override
  void dispose() {
    _repair.dispose();
    _price.dispose();
    super.dispose();
  }

  Future<void> _check() async {
    final text = _repair.text.trim();
    if (text.length < 3) {
      setState(() => _error = 'Yapılacak işi yaz (örn. "triger seti değişimi" veya "P0301").');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    final v = Garage.instance.active;
    final upper = text.toUpperCase();
    final isCode = RegExp(r'^[PCBU][0-3][0-9A-F]{3}$').hasMatch(upper);
    try {
      final e = await ApiClient.instance.costEstimate(
        code: isCode ? upper : null,
        repair: isCode ? null : text,
        vehicle: v == null || v.name.trim().isEmpty ? null : [v.title, if (v.year != null) '${v.year}', v.fuel.label].join(' '),
      );
      if (mounted) setState(() => _est = e);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final price = int.tryParse(_price.text.replaceAll(RegExp(r'\D'), ''));
    final e = _est;
    String? verdict;
    Color color = AppColors.muted;
    if (e != null && price != null) {
      if (price > e.max * 1.25) {
        verdict = 'Söylenen fiyat tahminin belirgin üstünde. Başka bir servisten de teklif al.';
        color = AppColors.danger;
      } else if (price < e.min * 0.7) {
        verdict = 'Fiyat tahminin oldukça altında. Kullanılacak parçanın kalitesini sor.';
        color = AppColors.warn;
      } else {
        verdict = 'Fiyat makul aralıkta görünüyor.';
        color = AppColors.ok;
      }
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Fiyat kontrolü')),
      body: SafeArea(
        child: ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
          const Text('Servisin söylediği fiyatı yaz; Türkiye ortalamasıyla karşılaştıralım.',
              style: TextStyle(fontSize: 13, color: AppColors.muted)),
          const SizedBox(height: 14),
          TextField(controller: _repair, decoration: const InputDecoration(labelText: 'Yapılacak iş veya arıza kodu')),
          const SizedBox(height: 10),
          TextField(
            controller: _price,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            onChanged: (_) => setState(() {}),
            decoration: const InputDecoration(labelText: 'Servisin söylediği fiyat (₺)'),
          ),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: _busy ? null : _check,
            child: _busy ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5)) : const Text('Karşılaştır'),
          ),
          if (_error != null) ...[
            const SizedBox(height: 10),
            Text(_error!, style: const TextStyle(color: AppColors.danger)),
          ],
          if (e != null) ...[
            const SizedBox(height: 18),
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Tahmini aralık', style: TextStyle(fontSize: 12, color: AppColors.muted)),
                Text('${tl(e.min)} – ${tl(e.max)}', style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w300)),
                if (e.items.isNotEmpty) Text(e.items.join(' · '), style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                if (verdict != null) ...[
                  const SizedBox(height: 10),
                  Text(verdict, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w500, color: color)),
                ],
                const SizedBox(height: 6),
                const Text('Yapay zekâ tahminidir; parça markası, araç ve şehir fiyatı değiştirir.',
                    style: TextStyle(fontSize: 11, color: AppColors.muted)),
              ]),
            ),
            const SizedBox(height: 12),
            OutlinedButton(
              onPressed: () => showQuoteSheet(context, kind: 'price', subject: _repair.text.trim(), priceTry: price),
              child: const Text('Başka servislerden teklif iste'),
            ),
          ],
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ randevularım

class RequestsScreen extends StatelessWidget {
  const RequestsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final list = Garage.instance.quotes;
    return Scaffold(
      appBar: AppBar(title: const Text('Taleplerim')),
      body: SafeArea(
        child: list.isEmpty
            ? const Center(
                child: Padding(
                  padding: EdgeInsets.all(32),
                  child: Text('Henüz teklif isteğin ya da sorun yok.', textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
                ),
              )
            : ListView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 32), children: [
                const Text('Gönderdiğin talepler. Servis ya da ekibimiz seni telefonla arar.',
                    style: TextStyle(fontSize: 13, color: AppColors.muted)),
                const SizedBox(height: 12),
                for (final q in list)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Panel(
                      child: Row(children: [
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text(q.subject, style: const TextStyle(fontWeight: FontWeight.w500)),
                            const SizedBox(height: 2),
                            Text([trDate(q.at), if (q.vehicle.isNotEmpty) q.vehicle].join(' · '),
                                style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                          ]),
                        ),
                        const Text('Gönderildi', style: TextStyle(fontSize: 12, color: AppColors.ok)),
                      ]),
                    ),
                  ),
              ]),
      ),
    );
  }
}
