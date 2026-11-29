import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../obd/models.dart';
import '../services/garage.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'checks_screen.dart';
import 'live_data_screen.dart';
import 'report_screen.dart';

/// Ana sayfadaki uyarıya dokununca Aracım'ın hangi bölümü açılsın (0 karne, 1 bakım, 2 belgeler).
final garageTab = ValueNotifier<int>(0);

/// Aracım sekmesi: araç seçimi, sağlık karnesi, bakım ve belgeler.
class GarageScreen extends StatelessWidget {
  const GarageScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final g = Garage.instance;
    return ListenableBuilder(
      listenable: Listenable.merge([g, garageTab]),
      builder: (context, _) {
        if (!g.loaded) return const Center(child: CircularProgressIndicator());
        final v = g.active;
        final title = switch (g.mode) {
          AppMode.surucu => 'Aracım',
          AppMode.usta => 'Müşteri araçları',
          AppMode.filo => 'Filo',
        };
        return ListView(
          padding: const EdgeInsets.fromLTRB(20, 18, 20, 32),
          children: [
            Row(children: [
              Expanded(
                child: Text(title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w300)),
              ),
              _VehiclePicker(g),
            ]),
            const SizedBox(height: 14),
            if (g.mode == AppMode.filo && g.vehicles.length > 1) ...[
              _FleetOverview(g),
              const SizedBox(height: 14),
            ],
            if (v == null)
              _EmptyGarage(g)
            else ...[
              _VehicleCard(g, v),
              const SizedBox(height: 14),
              _Tabs(value: garageTab.value, onChanged: (i) => garageTab.value = i),
              const SizedBox(height: 14),
              _tabBody(g, v),
            ],
          ],
        );
      },
    );
  }
}

Widget _tabBody(Garage g, Vehicle v) {
  switch (garageTab.value) {
    case 1:
      return _MaintTab(g, v);
    case 2:
      return _DocsTab(g, v);
    default:
      return _KarneTab(g, v);
  }
}

// ------------------------------------------------------------------ üst kısım

class _VehiclePicker extends StatelessWidget {
  final Garage g;
  const _VehiclePicker(this.g);

  @override
  Widget build(BuildContext context) {
    final v = g.active;
    return Material(
      color: AppColors.surface,
      shape: const StadiumBorder(),
      elevation: 0,
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () => _showPicker(context, g),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 150),
              child: Text(v?.title ?? 'Araç ekle',
                  overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
            ),
            const SizedBox(width: 4),
            const Icon(Icons.expand_more_rounded, size: 18),
          ]),
        ),
      ),
    );
  }
}

Future<void> _showPicker(BuildContext context, Garage g) => showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheet) => SafeArea(
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 16, 16, 16), children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 0, 4, 8),
            child: Text('Araç seç', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
          ),
          for (final v in g.vehicles)
            ListTile(
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              leading: Icon(Icons.directions_car_outlined,
                  color: v.id == g.active?.id ? AppColors.navy : AppColors.muted),
              title: Text(v.title, style: const TextStyle(fontWeight: FontWeight.w500)),
              subtitle: Text([v.subtitle, if (v.ownerName != null && v.ownerName!.isNotEmpty) v.ownerName!].join(' · '),
                  style: const TextStyle(fontSize: 12)),
              trailing: v.id == g.active?.id ? const Icon(Icons.check_rounded, color: AppColors.navy) : null,
              onTap: () {
                g.select(v);
                Navigator.pop(sheet);
              },
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.add_rounded),
            label: Text(g.mode == AppMode.usta ? 'Müşteri aracı ekle' : 'Araç ekle'),
            onPressed: () async {
              Navigator.pop(sheet);
              await editVehicle(context, g, null);
            },
          ),
        ]),
      ),
    );

/// Araç ekleme / düzenleme. [v] null ise yeni araç.
Future<void> editVehicle(BuildContext context, Garage g, Vehicle? v) async {
  final isNew = v == null;
  final draft = v ?? g.newVehicle();
  final name = TextEditingController(text: draft.name);
  final plate = TextEditingController(text: draft.plate);
  final year = TextEditingController(text: draft.year?.toString() ?? '');
  final km = TextEditingController(text: draft.km?.toString() ?? '');
  final owner = TextEditingController(text: draft.ownerName ?? '');
  final phone = TextEditingController(text: draft.ownerPhone ?? '');
  var fuel = draft.fuel;
  final saved = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    backgroundColor: AppColors.surface,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
    builder: (sheet) => StatefulBuilder(
      builder: (sheet, setSheet) => Padding(
        padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + MediaQuery.of(sheet).viewInsets.bottom),
        child: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(isNew ? 'Araç ekle' : 'Aracı düzenle', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
            const SizedBox(height: 14),
            TextField(controller: name, decoration: const InputDecoration(labelText: 'Marka ve model (örn. Fiat Egea)')),
            const SizedBox(height: 10),
            Row(children: [
              Expanded(child: TextField(controller: plate, textCapitalization: TextCapitalization.characters, decoration: const InputDecoration(labelText: 'Plaka'))),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: year,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)],
                  decoration: const InputDecoration(labelText: 'Model yılı'),
                ),
              ),
            ]),
            const SizedBox(height: 10),
            TextField(
              controller: km,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: const InputDecoration(labelText: 'Göstergedeki kilometre'),
            ),
            const SizedBox(height: 12),
            const Text('Yakıt', style: TextStyle(fontSize: 13, color: AppColors.muted)),
            const SizedBox(height: 6),
            Wrap(spacing: 8, runSpacing: 8, children: [
              for (final f in Fuel.values)
                ChoiceChip(label: Text(f.label), selected: fuel == f, onSelected: (_) => setSheet(() => fuel = f)),
            ]),
            if (g.mode == AppMode.usta) ...[
              const SizedBox(height: 14),
              const Text('Müşteri', style: TextStyle(fontSize: 13, color: AppColors.muted)),
              const SizedBox(height: 6),
              TextField(controller: owner, decoration: const InputDecoration(labelText: 'Ad soyad')),
              const SizedBox(height: 10),
              TextField(controller: phone, keyboardType: TextInputType.phone, decoration: const InputDecoration(labelText: 'Telefon')),
            ],
            const SizedBox(height: 18),
            FilledButton(onPressed: () => Navigator.pop(sheet, true), child: const Text('Kaydet')),
            if (!isNew)
              TextButton(
                onPressed: () async {
                  final ok = await showDialog<bool>(
                    context: sheet,
                    builder: (d) => AlertDialog(
                      title: const Text('Araç silinsin mi?'),
                      content: const Text('Aracın karnesi, bakım ve belge kayıtları da silinir.'),
                      actions: [
                        TextButton(onPressed: () => Navigator.pop(d, false), child: const Text('Vazgeç')),
                        TextButton(onPressed: () => Navigator.pop(d, true), child: const Text('Sil')),
                      ],
                    ),
                  );
                  if (ok == true) {
                    await g.removeVehicle(draft);
                    if (sheet.mounted) Navigator.pop(sheet, false);
                  }
                },
                child: const Text('Aracı sil', style: TextStyle(color: AppColors.danger)),
              ),
          ]),
        ),
      ),
    ),
  );
  if (saved != true) return;
  draft
    ..name = name.text.trim()
    ..plate = plate.text.trim()
    ..year = int.tryParse(year.text)
    ..km = int.tryParse(km.text)
    ..fuel = fuel
    ..ownerName = owner.text.trim().isEmpty ? null : owner.text.trim()
    ..ownerPhone = phone.text.trim().isEmpty ? null : phone.text.trim();
  if (isNew) {
    await g.addVehicle(draft);
  } else {
    await g.updateVehicle(draft);
  }
}

class _EmptyGarage extends StatelessWidget {
  final Garage g;
  const _EmptyGarage(this.g);

  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.all(20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Aracını ekle', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
          const SizedBox(height: 6),
          const Text(
            'Taramalar, bakım hatırlatmaları ve belge tarihleri aracına göre tutulur. Bilgiler sadece telefonunda saklanır.',
            style: TextStyle(fontSize: 13, height: 1.45, color: AppColors.muted),
          ),
          const SizedBox(height: 14),
          FilledButton(onPressed: () => editVehicle(context, g, null), child: const Text('Araç ekle')),
        ]),
      );
}

class _VehicleCard extends StatelessWidget {
  final Garage g;
  final Vehicle v;
  const _VehicleCard(this.g, this.v);

  @override
  Widget build(BuildContext context) {
    final score = g.healthScore(v);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(24),
        boxShadow: softShadow(AppColors.navy, 0.5),
      ),
      child: Row(children: [
        _ScoreRing(score: score),
        const SizedBox(width: 16),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(v.title, style: const TextStyle(color: Colors.white, fontSize: 17, fontWeight: FontWeight.w500)),
            const SizedBox(height: 2),
            Text(v.subtitle, style: const TextStyle(color: Color(0xFFC9D2DE), fontSize: 12, fontWeight: FontWeight.w300)),
            if (v.ownerName != null && v.ownerName!.isNotEmpty)
              Text('Müşteri: ${v.ownerName}', style: const TextStyle(color: Color(0xFFC9D2DE), fontSize: 12)),
            const SizedBox(height: 6),
            Text(v.km == null ? 'Kilometre girilmedi' : '${trNum(v.km!)} km',
                style: const TextStyle(color: Colors.white, fontSize: 13)),
          ]),
        ),
        IconButton(
          tooltip: 'Düzenle',
          icon: const Icon(Icons.edit_outlined, color: Colors.white, size: 20),
          onPressed: () => editVehicle(context, g, v),
        ),
      ]),
    );
  }
}

class _ScoreRing extends StatelessWidget {
  final int? score;
  const _ScoreRing({required this.score});

  @override
  Widget build(BuildContext context) {
    final s = score;
    final color = s == null
        ? const Color(0xFF24364F)
        : s >= 80
            ? const Color(0xFF7FE0A8)
            : s >= 50
                ? AppColors.amber
                : const Color(0xFFFF8A80);
    return SizedBox(
      width: 66,
      height: 66,
      child: Stack(alignment: Alignment.center, children: [
        SizedBox.expand(
          child: CircularProgressIndicator(
            value: (s ?? 0) / 100,
            strokeWidth: 5,
            strokeCap: StrokeCap.round,
            backgroundColor: const Color(0xFF24364F),
            color: color,
          ),
        ),
        Text(s?.toString() ?? '–', style: const TextStyle(color: Colors.white, fontSize: 19, fontWeight: FontWeight.w300)),
      ]),
    );
  }
}

class _Tabs extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;
  const _Tabs({required this.value, required this.onChanged});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(4),
        decoration: BoxDecoration(color: const Color(0xFFE9EDF3), borderRadius: BorderRadius.circular(999)),
        child: Row(children: [
          for (final (i, t) in const [(0, 'Karne'), (1, 'Bakım'), (2, 'Belgeler')])
            Expanded(
              child: GestureDetector(
                onTap: () => onChanged(i),
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 180),
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: value == i ? AppColors.surface : Colors.transparent,
                    borderRadius: BorderRadius.circular(999),
                    boxShadow: value == i ? softShadow(AppColors.navy, 0.15) : null,
                  ),
                  child: Text(t,
                      style: TextStyle(
                          fontSize: 13,
                          fontWeight: value == i ? FontWeight.w600 : FontWeight.w400,
                          color: value == i ? AppColors.navy : AppColors.muted)),
                ),
              ),
            ),
        ]),
      );
}

class _FleetOverview extends StatelessWidget {
  final Garage g;
  const _FleetOverview(this.g);

  @override
  Widget build(BuildContext context) => Panel(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(children: [
          for (final v in g.vehicles)
            InkWell(
              onTap: () => g.select(v),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Row(children: [
                  Icon(Icons.directions_car_outlined, size: 20, color: v.id == g.active?.id ? AppColors.navy : AppColors.muted),
                  const SizedBox(width: 10),
                  Expanded(child: Text(v.title, style: const TextStyle(fontWeight: FontWeight.w500))),
                  _CountPill(g.alerts(v).length),
                ]),
              ),
            ),
        ]),
      );
}

class _CountPill extends StatelessWidget {
  final int n;
  const _CountPill(this.n);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: n == 0 ? AppColors.okBg : AppColors.warnBg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(n == 0 ? 'Sorun yok' : '$n uyarı',
            style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: n == 0 ? AppColors.ok : AppColors.warn)),
      );
}

// ------------------------------------------------------------------ Karne

class _KarneTab extends StatelessWidget {
  final Garage g;
  final Vehicle v;
  const _KarneTab(this.g, this.v);

  @override
  Widget build(BuildContext context) {
    final list = g.historyOf(v.id);
    final kmWarn = g.kmWarning(v);
    final b = v.lastBatteryV;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      // İlan raporu
      Material(
        color: AppColors.navy,
        borderRadius: BorderRadius.circular(20),
        child: InkWell(
          borderRadius: BorderRadius.circular(20),
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => ReportScreen(vehicle: v))),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 14, 14),
            child: Row(children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(g.mode == AppMode.usta ? 'Müşteriye rapor gönder' : 'İlan raporu oluştur',
                      style: const TextStyle(color: Colors.white, fontSize: 14, fontWeight: FontWeight.w500)),
                  const SizedBox(height: 2),
                  Text(
                    g.mode == AppMode.usta
                        ? 'Taramayı servis adınla link olarak paylaş'
                        : 'Linki ilanına ekle, alıcı aracın karnesini görsün',
                    style: const TextStyle(color: Color(0xFFC9D2DE), fontSize: 12, fontWeight: FontWeight.w300),
                  ),
                ]),
              ),
              Container(
                height: 34,
                padding: const EdgeInsets.symmetric(horizontal: 14),
                alignment: Alignment.center,
                decoration: BoxDecoration(color: AppColors.amber, borderRadius: BorderRadius.circular(999)),
                child: const Text('Paylaş', style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
        ),
      ),
      const SizedBox(height: 12),
      GridView.count(
        crossAxisCount: 2,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        crossAxisSpacing: 10,
        mainAxisSpacing: 10,
        childAspectRatio: 1.7,
        children: [
          _Tile(
            label: 'Akü',
            value: b == null ? 'Test et' : '${b.toStringAsFixed(1).replaceAll('.', ',')} V',
            badge: b == null ? null : batteryLabel(b),
            ok: b == null ? null : b >= 12.4,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => BatteryScreen(vehicle: v))),
          ),
          _Tile(
            label: 'Kilometre',
            value: v.km == null ? 'Gir' : trNum(v.km!),
            badge: v.ecuKm == null ? 'Kontrol et' : (kmWarn == null ? 'Tutarlı' : 'Fark var'),
            ok: v.ecuKm == null ? null : kmWarn == null,
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ChecksScreen(kind: CheckKind.km))),
          ),
          _fuelTile(context),
          _Tile(
            label: 'Canlı veri',
            value: 'Göstergeler',
            badge: 'Adaptörle',
            onTap: () => Navigator.push(
              context,
              MaterialPageRoute(
                builder: (_) => Scaffold(appBar: AppBar(title: const Text('Canlı veri')), body: const SafeArea(child: LiveDataScreen())),
              ),
            ),
          ),
        ],
      ),
      if (kmWarn != null) ...[
        const SizedBox(height: 10),
        Panel(color: AppColors.warnBg, child: Text(kmWarn, style: const TextStyle(fontSize: 13, color: AppColors.warn))),
      ],
      const SizedBox(height: 18),
      const SectionLabel('Sağlık karnesi'),
      if (list.isEmpty)
        const Panel(
          child: Text('Henüz kayıt yok. Tarama, fotoğraf teşhisi ve bakımlar burada tarih sırasıyla birikir.',
              style: TextStyle(fontSize: 13, height: 1.45, color: AppColors.muted)),
        )
      else
        Panel(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
          child: Column(children: [
            for (var i = 0; i < list.length && i < 50; i++) ...[
              if (i > 0) const Divider(height: 1, color: AppColors.border),
              _HistoryRow(list[i]),
            ],
          ]),
        ),
    ]);
  }

  Widget _fuelTile(BuildContext context) => switch (v.fuel) {
        Fuel.dizel => _Tile(label: 'Dizel · DPF', value: 'Bilgi', badge: 'Takipte', onTap: () => _info(context, _dpfText)),
        Fuel.lpg => _Tile(label: 'LPG', value: 'Bilgi', badge: 'Takipte', onTap: () => _info(context, _lpgText)),
        Fuel.hibrit || Fuel.elektrik => _Tile(
            label: 'Batarya',
            value: 'Sağlık',
            badge: 'Adaptörle',
            onTap: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ChecksScreen(kind: CheckKind.ev))),
          ),
        Fuel.benzin => _Tile(label: 'Araç değeri', value: 'Yakında', badge: 'Piyasa verisi', onTap: () => _info(context, _valueText)),
      };

  void _info(BuildContext context, (String, String) t) => showModalBottomSheet<void>(
        context: context,
        backgroundColor: AppColors.surface,
        shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
        builder: (_) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 24),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(t.$1, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
              const SizedBox(height: 10),
              Text(t.$2, style: const TextStyle(fontSize: 14, height: 1.55)),
            ]),
          ),
        ),
      );
}

const _dpfText = (
  'Dizel partikül filtresi (DPF)',
  'DPF, egzozdaki isi tutar ve belli aralıklarla yakarak temizler (rejenerasyon). Kısa şehir içi sürüşlerde bu temizlik '
      'tamamlanamaz ve filtre tıkanabilir.\n\n'
      '• Ayda en az bir kez 20 dakika boyunca 2.500 devir civarında yolda sür.\n'
      '• DPF lambası yanarsa hemen uzun bir yol sürüşü yap; geçmezse servise git.\n'
      '• Düşük kül (low SAPS) dizel yağı kullan.\n'
      '• P2002, P2463 gibi kodlar DPF tıkanmasını gösterir.',
);

const _lpgText = (
  'LPG sistemi',
  'LPG dönüşümlü araçlarda benzinli sistemin yanında LPG beyni ve enjektörleri de çalışır.\n\n'
      '• LPG gaz ve buhar filtrelerini yaklaşık 10.000 km\'de bir değiştir.\n'
      '• LPG ayarı yapılmazsa karışım bozulur; P0171/P0174 (fakir karışım) kodları sık görülür.\n'
      '• Soğuk havada benzinle çalıştırıp ısınınca LPG\'ye geçmek normaldir.\n'
      '• Tankın periyodik kontrol tarihini Belgeler bölümüne ekleyebilirsin.',
);

const _valueText = (
  'Araç değeri',
  'Aracının yaklaşık piyasa değerini göstermek için ilan verilerine bağlanmamız gerekiyor. Bu özellik hazırlanıyor.',
);

String batteryLabel(double v) => v >= 13.2
    ? 'Şarj ediyor'
    : v >= 12.6
        ? 'Dolu'
        : v >= 12.4
            ? 'İyi'
            : v >= 12.2
                ? 'Zayıf'
                : 'Şarj gerekli';

class _Tile extends StatelessWidget {
  final String label;
  final String value;
  final String? badge;
  final bool? ok;
  final VoidCallback onTap;
  const _Tile({required this.label, required this.value, this.badge, this.ok, required this.onTap});

  @override
  Widget build(BuildContext context) => Panel(
        onTap: onTap,
        padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text(label, style: const TextStyle(fontSize: 11, color: AppColors.muted)),
          Text(value, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w300)),
          if (badge != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: ok == true ? AppColors.okBg : ok == false ? AppColors.warnBg : AppColors.bg,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Text(badge!,
                  style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: ok == true ? AppColors.ok : ok == false ? AppColors.warn : AppColors.muted)),
            ),
        ]),
      );
}

class _HistoryRow extends StatelessWidget {
  final HistoryEntry h;
  const _HistoryRow(this.h);

  @override
  Widget build(BuildContext context) {
    final color = switch (h.severity) {
      Severity.urgent => AppColors.danger,
      Severity.watch => AppColors.amber,
      Severity.info => AppColors.info,
      null => h.kind == 'fix' ? AppColors.info : AppColors.ok,
    };
    return InkWell(
      onTap: h.detail.isEmpty
          ? null
          : () => showDialog<void>(
                context: context,
                builder: (d) => AlertDialog(
                  title: Text(h.title, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w500)),
                  content: Text(h.detail, style: const TextStyle(fontSize: 14, height: 1.5)),
                  actions: [TextButton(onPressed: () => Navigator.pop(d), child: const Text('Kapat'))],
                ),
              ),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Container(
            width: 10,
            height: 10,
            margin: const EdgeInsets.only(top: 4),
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(h.title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
              const SizedBox(height: 2),
              Text([trDate(h.at), if (h.km != null) '${trNum(h.km!)} km'].join(' · '),
                  style: const TextStyle(fontSize: 11, color: AppColors.muted)),
            ]),
          ),
        ]),
      ),
    );
  }
}

// ------------------------------------------------------------------ Bakım

class _MaintTab extends StatelessWidget {
  final Garage g;
  final Vehicle v;
  const _MaintTab(this.g, this.v);

  @override
  Widget build(BuildContext context) {
    final items = g.maintOf(v);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (v.km == null)
        Panel(
          color: AppColors.warnBg,
          onTap: () => editVehicle(context, g, v),
          child: const Text('Hatırlatmalar için aracın kilometresini gir. Adaptörle taradığında kendiliğinden güncellenir.',
              style: TextStyle(fontSize: 13, height: 1.45, color: AppColors.warn)),
        ),
      if (v.km == null) const SizedBox(height: 10),
      Panel(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Column(children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppColors.border),
            _MaintRow(g, v, items[i]),
          ],
        ]),
      ),
      const SizedBox(height: 10),
      const Text('Kaleme dokun: yapıldı olarak işaretle ya da aralığını değiştir. Aralıklar genel önerilerdir; aracının bakım kitapçığı esastır.',
          style: TextStyle(fontSize: 12, height: 1.45, color: AppColors.muted)),
    ]);
  }
}

class _MaintRow extends StatelessWidget {
  final Garage g;
  final Vehicle v;
  final MaintItem m;
  const _MaintRow(this.g, this.v, this.m);

  @override
  Widget build(BuildContext context) {
    final r = m.remainingKm(v.km);
    final due = m.dueDate();
    final p = m.progress(v.km);
    final String status;
    if (m.lastKm == null && m.lastDate == null) {
      status = 'Son bakımı gir';
    } else if (r != null) {
      status = r < 0 ? '${trNum(-r)} km gecikti' : '${trNum(r)} km kaldı';
    } else if (due != null) {
      status = 'Son: ${trDate(due)}';
    } else {
      status = 'Kayıtlı';
    }
    final barColor = p == null ? AppColors.border : p >= 1 ? AppColors.danger : p >= 0.9 ? AppColors.amber : AppColors.ok;
    return InkWell(
      onTap: () => _edit(context),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Expanded(child: Text(m.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500))),
            Text(status, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          ]),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(value: p ?? 0, minHeight: 6, backgroundColor: const Color(0xFFEEF1F5), color: barColor),
          ),
        ]),
      ),
    );
  }

  Future<void> _edit(BuildContext context) async {
    final kmC = TextEditingController(text: m.intervalKm == 0 ? '' : '${m.intervalKm}');
    final moC = TextEditingController(text: m.intervalMonths == 0 ? '' : '${m.intervalMonths}');
    final lastC = TextEditingController(text: m.lastKm?.toString() ?? '');
    final action = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.vertical(top: Radius.circular(24))),
      builder: (sheet) => Padding(
        padding: EdgeInsets.fromLTRB(20, 18, 20, 20 + MediaQuery.of(sheet).viewInsets.bottom),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(m.name, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w500)),
          const SizedBox(height: 14),
          FilledButton(
            onPressed: () => Navigator.pop(sheet, 'done'),
            child: Text(v.km == null ? 'Bugün yapıldı' : 'Bugün yapıldı (${trNum(v.km!)} km)'),
          ),
          const SizedBox(height: 16),
          const Text('veya bilgileri düzenle', style: TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 8),
          TextField(
            controller: lastC,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            decoration: const InputDecoration(labelText: 'Son yapıldığı km'),
          ),
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: TextField(
                controller: kmC,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'Her … km'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: TextField(
                controller: moC,
                keyboardType: TextInputType.number,
                inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                decoration: const InputDecoration(labelText: 'veya … ay'),
              ),
            ),
          ]),
          const SizedBox(height: 12),
          OutlinedButton(onPressed: () => Navigator.pop(sheet, 'save'), child: const Text('Kaydet')),
        ]),
      ),
    );
    if (action == 'done') {
      await g.markMaintDone(v, m);
    } else if (action == 'save') {
      m.intervalKm = int.tryParse(kmC.text) ?? 0;
      m.intervalMonths = int.tryParse(moC.text) ?? 0;
      final last = int.tryParse(lastC.text);
      if (last != null) {
        m.lastKm = last;
        m.lastDate ??= DateTime.now();
      }
      await g.saveMaintAndDocs();
    }
  }
}

// ------------------------------------------------------------------ Belgeler

class _DocsTab extends StatelessWidget {
  final Garage g;
  final Vehicle v;
  const _DocsTab(this.g, this.v);

  @override
  Widget build(BuildContext context) {
    final items = g.docsOf(v);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Panel(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Column(children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppColors.border),
            _DocRow(g, items[i]),
          ],
        ]),
      ),
      const SizedBox(height: 10),
      const Text('Tarihe dokunup bitiş/son ödeme tarihini gir; 30 gün kala ana sayfada hatırlatılır. MTV ocak ve temmuz aylarında ödenir.',
          style: TextStyle(fontSize: 12, height: 1.45, color: AppColors.muted)),
    ]);
  }
}

class _DocRow extends StatelessWidget {
  final Garage g;
  final DocItem d;
  const _DocRow(this.g, this.d);

  @override
  Widget build(BuildContext context) {
    final left = d.daysLeft();
    final warn = left != null && left <= 30;
    return InkWell(
      onTap: () async {
        final now = DateTime.now();
        final picked = await showDatePicker(
          context: context,
          initialDate: d.due ?? now,
          firstDate: DateTime(now.year - 2),
          lastDate: DateTime(now.year + 5),
          helpText: d.name,
        );
        if (picked == null) return;
        d.due = picked;
        await g.saveMaintAndDocs();
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 12),
        child: Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(d.name, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500)),
              const SizedBox(height: 2),
              Text(d.due == null ? 'Tarih ekle' : trDate(d.due!), style: const TextStyle(fontSize: 11, color: AppColors.muted)),
            ]),
          ),
          if (left != null)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
              decoration: BoxDecoration(color: warn ? AppColors.warnBg : AppColors.okBg, borderRadius: BorderRadius.circular(999)),
              child: Text(left < 0 ? 'Geçti' : '$left gün',
                  style: TextStyle(fontSize: 11, fontWeight: FontWeight.w500, color: warn ? AppColors.warn : AppColors.ok)),
            ),
        ]),
      ),
    );
  }
}
