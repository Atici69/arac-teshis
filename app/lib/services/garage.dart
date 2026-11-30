import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../obd/models.dart';

/// Yakıt / enerji türü. Aracım sekmesindeki özel bilgiler buna göre değişir.
enum Fuel { benzin, dizel, lpg, hibrit, elektrik }

extension FuelLabel on Fuel {
  String get label => switch (this) {
        Fuel.benzin => 'Benzin',
        Fuel.dizel => 'Dizel',
        Fuel.lpg => 'Benzin + LPG',
        Fuel.hibrit => 'Hibrit',
        Fuel.elektrik => 'Elektrik',
      };
}

/// Kullanım modu: Sürücü (kendi aracı), Usta (müşteri araçları), Filo (şirket araçları).
enum AppMode { surucu, usta, filo }

extension AppModeLabel on AppMode {
  String get label => switch (this) {
        AppMode.surucu => 'Sürücü',
        AppMode.usta => 'Usta',
        AppMode.filo => 'Filo',
      };
}

String _id() {
  final r = Random.secure();
  return List.generate(10, (_) => r.nextInt(36).toRadixString(36)).join();
}

DateTime? _date(Object? v) => v is String ? DateTime.tryParse(v) : null;

class Vehicle {
  final String id;
  String name; // "Fiat Egea" gibi
  String plate;
  int? year;
  Fuel fuel;
  int? km; // gösterge kilometresi (kullanıcı girer ya da adaptörden okunur)
  int? ecuKm; // motor beyninden okunan kilometre (destekleyen araçlarda)
  double? lastBatteryV;
  DateTime? lastBatteryAt;
  // Usta modunda müşteri bilgisi
  String? ownerName;
  String? ownerPhone;

  Vehicle({
    required this.id,
    required this.name,
    this.plate = '',
    this.year,
    this.fuel = Fuel.benzin,
    this.km,
    this.ecuKm,
    this.lastBatteryV,
    this.lastBatteryAt,
    this.ownerName,
    this.ownerPhone,
  });

  String get title => name.trim().isEmpty ? 'Aracım' : name.trim();
  String get subtitle => [
        if (year != null) '$year',
        fuel.label,
        if (plate.trim().isNotEmpty) plate.trim().toUpperCase(),
      ].join(' · ');

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'plate': plate,
        'year': year,
        'fuel': fuel.name,
        'km': km,
        'ecuKm': ecuKm,
        'lastBatteryV': lastBatteryV,
        'lastBatteryAt': lastBatteryAt?.toIso8601String(),
        'ownerName': ownerName,
        'ownerPhone': ownerPhone,
      };

  factory Vehicle.fromJson(Map<String, dynamic> j) => Vehicle(
        id: j['id'] as String? ?? _id(),
        name: j['name'] as String? ?? '',
        plate: j['plate'] as String? ?? '',
        year: (j['year'] as num?)?.toInt(),
        fuel: Fuel.values.firstWhere((f) => f.name == j['fuel'], orElse: () => Fuel.benzin),
        km: (j['km'] as num?)?.toInt(),
        ecuKm: (j['ecuKm'] as num?)?.toInt(),
        lastBatteryV: (j['lastBatteryV'] as num?)?.toDouble(),
        lastBatteryAt: _date(j['lastBatteryAt']),
        ownerName: j['ownerName'] as String?,
        ownerPhone: j['ownerPhone'] as String?,
      );
}

/// Karnedeki bir kayıt (tarama, fotoğraf teşhisi, kontrol, onarım...).
class HistoryEntry {
  final String id;
  final String vehicleId;
  final DateTime at;
  final String kind; // scan | photo | symptom | check | battery | drive | fix | note
  final String title;
  final String detail;
  final List<String> codes;
  final int? km;
  final Severity? severity;

  const HistoryEntry({
    required this.id,
    required this.vehicleId,
    required this.at,
    required this.kind,
    required this.title,
    this.detail = '',
    this.codes = const [],
    this.km,
    this.severity,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'vehicleId': vehicleId,
        'at': at.toIso8601String(),
        'kind': kind,
        'title': title,
        'detail': detail,
        'codes': codes,
        'km': km,
        'severity': severity?.name,
      };

  factory HistoryEntry.fromJson(Map<String, dynamic> j) => HistoryEntry(
        id: j['id'] as String? ?? _id(),
        vehicleId: j['vehicleId'] as String? ?? '',
        at: _date(j['at']) ?? DateTime.now(),
        kind: j['kind'] as String? ?? 'note',
        title: j['title'] as String? ?? '',
        detail: j['detail'] as String? ?? '',
        codes: [for (final c in (j['codes'] as List? ?? const [])) c.toString()],
        km: (j['km'] as num?)?.toInt(),
        severity: Severity.values.where((s) => s.name == j['severity']).firstOrNull,
      );
}

/// Kilometre veya süreye bağlı bakım kalemi.
class MaintItem {
  final String key;
  final String name;
  int intervalKm;
  int intervalMonths;
  int? lastKm;
  DateTime? lastDate;

  MaintItem({
    required this.key,
    required this.name,
    required this.intervalKm,
    required this.intervalMonths,
    this.lastKm,
    this.lastDate,
  });

  /// Kalan km (bilinmiyorsa null). Negatifse gecikmiş.
  int? remainingKm(int? currentKm) {
    if (currentKm == null || lastKm == null || intervalKm <= 0) return null;
    return lastKm! + intervalKm - currentKm;
  }

  DateTime? dueDate() {
    if (lastDate == null || intervalMonths <= 0) return null;
    return DateTime(lastDate!.year, lastDate!.month + intervalMonths, lastDate!.day);
  }

  /// 0..1 arası doluluk (1 = zamanı geldi).
  double? progress(int? currentKm) {
    final r = remainingKm(currentKm);
    if (r != null) return (1 - r / intervalKm).clamp(0.0, 1.0);
    final due = dueDate();
    if (due == null || lastDate == null) return null;
    final total = due.difference(lastDate!).inDays;
    if (total <= 0) return null;
    return (DateTime.now().difference(lastDate!).inDays / total).clamp(0.0, 1.0);
  }

  Map<String, dynamic> toJson() => {
        'key': key,
        'name': name,
        'intervalKm': intervalKm,
        'intervalMonths': intervalMonths,
        'lastKm': lastKm,
        'lastDate': lastDate?.toIso8601String(),
      };

  factory MaintItem.fromJson(Map<String, dynamic> j) => MaintItem(
        key: j['key'] as String? ?? _id(),
        name: j['name'] as String? ?? '',
        intervalKm: (j['intervalKm'] as num?)?.toInt() ?? 0,
        intervalMonths: (j['intervalMonths'] as num?)?.toInt() ?? 0,
        lastKm: (j['lastKm'] as num?)?.toInt(),
        lastDate: _date(j['lastDate']),
      );
}

/// Tarihli belge: muayene, sigorta, kasko, MTV, egzoz emisyon.
class DocItem {
  final String key;
  final String name;
  DateTime? due;
  DocItem({required this.key, required this.name, this.due});

  int? daysLeft() => due == null ? null : due!.difference(DateTime.now()).inDays;

  Map<String, dynamic> toJson() => {'key': key, 'name': name, 'due': due?.toIso8601String()};
  factory DocItem.fromJson(Map<String, dynamic> j) =>
      DocItem(key: j['key'] as String? ?? _id(), name: j['name'] as String? ?? '', due: _date(j['due']));
}

/// Ana sayfadaki uyarı.
class GarageAlert {
  final String text;
  final Severity severity;
  final int tab; // Aracım içindeki bölüm: 0 karne, 1 bakım, 2 belgeler
  const GarageAlert(this.text, this.severity, this.tab);
}

/// Teklif isteği (Servisler › Randevularım).
class QuoteRequest {
  final String id;
  final DateTime at;
  final String vehicle;
  final String subject;
  final String status; // gonderildi | yanitlandi
  const QuoteRequest({required this.id, required this.at, required this.vehicle, required this.subject, this.status = 'gonderildi'});

  Map<String, dynamic> toJson() =>
      {'id': id, 'at': at.toIso8601String(), 'vehicle': vehicle, 'subject': subject, 'status': status};
  factory QuoteRequest.fromJson(Map<String, dynamic> j) => QuoteRequest(
        id: j['id'] as String? ?? _id(),
        at: _date(j['at']) ?? DateTime.now(),
        vehicle: j['vehicle'] as String? ?? '',
        subject: j['subject'] as String? ?? '',
        status: j['status'] as String? ?? 'gonderildi',
      );
}

List<MaintItem> defaultMaint(Fuel fuel) => [
      if (fuel != Fuel.elektrik) MaintItem(key: 'yag', name: 'Motor yağı ve filtre', intervalKm: 10000, intervalMonths: 12),
      MaintItem(key: 'hava', name: 'Hava filtresi', intervalKm: 20000, intervalMonths: 24),
      MaintItem(key: 'polen', name: 'Polen filtresi', intervalKm: 15000, intervalMonths: 12),
      MaintItem(key: 'fren', name: 'Fren balatası kontrolü', intervalKm: 20000, intervalMonths: 12),
      MaintItem(key: 'frenhid', name: 'Fren hidroliği', intervalKm: 0, intervalMonths: 24),
      if (fuel != Fuel.elektrik) MaintItem(key: 'triger', name: 'Triger seti', intervalKm: 90000, intervalMonths: 60),
      if (fuel == Fuel.benzin || fuel == Fuel.lpg || fuel == Fuel.hibrit)
        MaintItem(key: 'buji', name: 'Bujiler', intervalKm: 40000, intervalMonths: 48),
      if (fuel == Fuel.dizel) MaintItem(key: 'yakitf', name: 'Yakıt filtresi (dizel)', intervalKm: 30000, intervalMonths: 24),
      if (fuel == Fuel.lpg) MaintItem(key: 'lpgf', name: 'LPG filtreleri ve ayar', intervalKm: 10000, intervalMonths: 12),
      MaintItem(key: 'antifriz', name: 'Antifriz', intervalKm: 0, intervalMonths: 24),
    ];

List<DocItem> defaultDocs() => [
      DocItem(key: 'muayene', name: 'Araç muayenesi (TÜVTÜRK)'),
      DocItem(key: 'trafik', name: 'Trafik sigortası'),
      DocItem(key: 'kasko', name: 'Kasko'),
      DocItem(key: 'mtv', name: 'MTV (motorlu taşıtlar vergisi)'),
      DocItem(key: 'egzoz', name: 'Egzoz emisyon ölçümü'),
    ];

/// Araçlar, karne, bakım ve belgeler. Hepsi telefonda saklanır (hesap gerekmez).
class Garage extends ChangeNotifier {
  Garage._();
  static final instance = Garage._();

  static const _key = 'garage_v1';

  final List<Vehicle> vehicles = [];
  final List<HistoryEntry> history = [];
  final Map<String, List<MaintItem>> maint = {}; // vehicleId → kalemler
  final Map<String, List<DocItem>> docs = {}; // vehicleId → belgeler
  final List<QuoteRequest> quotes = [];
  String? activeId;
  AppMode mode = AppMode.surucu;
  String workshopName = '';
  bool loaded = false;

  /// Her kayıttan sonra çağrılır (üyelikte sunucuya yedeklemek için).
  void Function()? onSaved;

  Vehicle? get active => vehicles.where((v) => v.id == activeId).firstOrNull ?? vehicles.firstOrNull;

  List<HistoryEntry> historyOf(String? vehicleId) =>
      history.where((h) => h.vehicleId == vehicleId).toList()..sort((a, b) => b.at.compareTo(a.at));

  List<MaintItem> maintOf(Vehicle v) => maint.putIfAbsent(v.id, () => defaultMaint(v.fuel));
  List<DocItem> docsOf(Vehicle v) => docs.putIfAbsent(v.id, defaultDocs);

  Future<void> load() async {
    if (loaded) return;
    try {
      final p = await SharedPreferences.getInstance();
      final raw = p.getString(_key);
      if (raw != null) {
        final j = jsonDecode(raw) as Map<String, dynamic>;
        vehicles.addAll([for (final v in (j['vehicles'] as List? ?? const [])) Vehicle.fromJson(v as Map<String, dynamic>)]);
        history.addAll([for (final h in (j['history'] as List? ?? const [])) HistoryEntry.fromJson(h as Map<String, dynamic>)]);
        (j['maint'] as Map? ?? const {}).forEach((k, v) {
          maint[k as String] = [for (final m in (v as List)) MaintItem.fromJson(m as Map<String, dynamic>)];
        });
        (j['docs'] as Map? ?? const {}).forEach((k, v) {
          docs[k as String] = [for (final d in (v as List)) DocItem.fromJson(d as Map<String, dynamic>)];
        });
        quotes.addAll([for (final q in (j['quotes'] as List? ?? const [])) QuoteRequest.fromJson(q as Map<String, dynamic>)]);
        activeId = j['activeId'] as String?;
        mode = AppMode.values.firstWhere((m) => m.name == j['mode'], orElse: () => AppMode.surucu);
        workshopName = j['workshopName'] as String? ?? '';
      }
    } catch (_) {
      // Bozuk kayıt: boş başla.
    }
    loaded = true;
    notifyListeners();
  }

  Future<void> _save() async {
    notifyListeners();
    try {
      final p = await SharedPreferences.getInstance();
      // Karne en fazla 300 kayıt tutar.
      if (history.length > 300) {
        history.sort((a, b) => b.at.compareTo(a.at));
        history.removeRange(300, history.length);
      }
      await p.setString(_key, jsonEncode(exportData()));
      onSaved?.call();
    } catch (_) {}
  }

  /// Yedekleme için tüm veriler.
  Map<String, dynamic> exportData() => {
          'vehicles': [for (final v in vehicles) v.toJson()],
          'history': [for (final h in history) h.toJson()],
          'maint': {for (final e in maint.entries) e.key: [for (final m in e.value) m.toJson()]},
          'docs': {for (final e in docs.entries) e.key: [for (final d in e.value) d.toJson()]},
          'quotes': [for (final q in quotes) q.toJson()],
          'activeId': activeId,
          'mode': mode.name,
          'workshopName': workshopName,
        };

  bool get isEmpty => vehicles.isEmpty && history.isEmpty;

  /// Sunucudaki yedeği telefona yükler (mevcut verinin yerine geçer).
  Future<void> importData(Map<String, dynamic> j) async {
    vehicles
      ..clear()
      ..addAll([for (final v in (j['vehicles'] as List? ?? const [])) Vehicle.fromJson(v as Map<String, dynamic>)]);
    history
      ..clear()
      ..addAll([for (final h in (j['history'] as List? ?? const [])) HistoryEntry.fromJson(h as Map<String, dynamic>)]);
    maint.clear();
    (j['maint'] as Map? ?? const {}).forEach((k, v) {
      maint[k as String] = [for (final m in (v as List)) MaintItem.fromJson(m as Map<String, dynamic>)];
    });
    docs.clear();
    (j['docs'] as Map? ?? const {}).forEach((k, v) {
      docs[k as String] = [for (final d in (v as List)) DocItem.fromJson(d as Map<String, dynamic>)];
    });
    quotes
      ..clear()
      ..addAll([for (final q in (j['quotes'] as List? ?? const [])) QuoteRequest.fromJson(q as Map<String, dynamic>)]);
    activeId = j['activeId'] as String?;
    mode = AppMode.values.firstWhere((m) => m.name == j['mode'], orElse: () => AppMode.surucu);
    workshopName = j['workshopName'] as String? ?? '';
    await _save();
  }

  // ------------------------------------------------------------ araçlar

  Future<Vehicle> addVehicle(Vehicle v) async {
    vehicles.add(v);
    activeId = v.id;
    maint[v.id] = defaultMaint(v.fuel);
    docs[v.id] = defaultDocs();
    await _save();
    return v;
  }

  Vehicle newVehicle() => Vehicle(id: _id(), name: '');

  Future<void> updateVehicle(Vehicle v) => _save();

  Future<void> removeVehicle(Vehicle v) async {
    vehicles.removeWhere((x) => x.id == v.id);
    history.removeWhere((h) => h.vehicleId == v.id);
    maint.remove(v.id);
    docs.remove(v.id);
    if (activeId == v.id) activeId = vehicles.firstOrNull?.id;
    await _save();
  }

  Future<void> select(Vehicle v) async {
    activeId = v.id;
    await _save();
  }

  /// Etkin araç yoksa (ilk kullanım) varsayılan bir "Aracım" oluşturur.
  Future<Vehicle> ensureActive() async => active ?? await addVehicle(Vehicle(id: _id(), name: ''));

  // ------------------------------------------------------------ kayıtlar

  Future<void> addHistory({
    required String kind,
    required String title,
    String detail = '',
    List<String> codes = const [],
    Severity? severity,
    Vehicle? vehicle,
  }) async {
    final v = vehicle ?? await ensureActive();
    history.add(HistoryEntry(
      id: _id(),
      vehicleId: v.id,
      at: DateTime.now(),
      kind: kind,
      title: title,
      detail: detail,
      codes: codes,
      km: v.km,
      severity: severity,
    ));
    await _save();
  }

  /// Adaptörden okunan kilometreyi işler. Gösterge km'si boşsa onu da doldurur.
  Future<void> setEcuKm(Vehicle v, int km) async {
    v.ecuKm = km;
    if (v.km == null || v.km! < km) v.km = km;
    await _save();
  }

  Future<void> setBattery(Vehicle v, double volts) async {
    v.lastBatteryV = volts;
    v.lastBatteryAt = DateTime.now();
    await _save();
  }

  Future<void> markMaintDone(Vehicle v, MaintItem m) async {
    m.lastKm = v.km;
    m.lastDate = DateTime.now();
    await addHistory(kind: 'fix', title: '${m.name} yapıldı', vehicle: v);
  }

  Future<void> saveMaintAndDocs() => _save();

  Future<void> setMode(AppMode m) async {
    mode = m;
    await _save();
  }

  Future<void> setWorkshopName(String n) async {
    workshopName = n.trim();
    await _save();
  }

  Future<void> addQuote(QuoteRequest q) async {
    quotes.insert(0, q);
    await _save();
  }

  QuoteRequest newQuote(String vehicle, String subject) =>
      QuoteRequest(id: _id(), at: DateTime.now(), vehicle: vehicle, subject: subject);

  // ------------------------------------------------------------ özetler

  /// Son taramaya göre 0–100 sağlık puanı; tarama yoksa null.
  int? healthScore(Vehicle v) {
    final scan = historyOf(v.id).where((h) => h.kind == 'scan').firstOrNull;
    if (scan == null) return null;
    final urgent = scan.severity == Severity.urgent ? 1 : 0;
    final n = scan.codes.length;
    return (100 - urgent * 25 - (n - urgent).clamp(0, 10) * 10).clamp(0, 100);
  }

  /// Ana sayfadaki uyarılar (en önemlisi önce).
  List<GarageAlert> alerts(Vehicle v) {
    final out = <GarageAlert>[];
    final last = historyOf(v.id).where((h) => h.kind == 'scan').firstOrNull;
    if (last != null && last.codes.isNotEmpty) {
      out.add(GarageAlert('Son taramada ${last.codes.length} arıza kodu var', last.severity ?? Severity.watch, 0));
    }
    for (final m in maintOf(v)) {
      final r = m.remainingKm(v.km);
      final due = m.dueDate();
      if (r != null && r <= 1000) {
        out.add(GarageAlert(r < 0 ? '${m.name} ${-r} km gecikti' : '${m.name}: $r km kaldı',
            r < 0 ? Severity.urgent : Severity.watch, 1));
      } else if (due != null && due.difference(DateTime.now()).inDays <= 30) {
        final d = due.difference(DateTime.now()).inDays;
        out.add(GarageAlert(d < 0 ? '${m.name} zamanı geçti' : '${m.name}: $d gün kaldı',
            d < 0 ? Severity.urgent : Severity.watch, 1));
      }
    }
    for (final d in docsOf(v)) {
      final left = d.daysLeft();
      if (left != null && left <= 30) {
        out.add(GarageAlert(left < 0 ? '${d.name} süresi geçti' : '${d.name}: $left gün kaldı',
            left < 0 ? Severity.urgent : Severity.info, 2));
      }
    }
    final b = v.lastBatteryV;
    if (b != null && b < 12.2) out.add(const GarageAlert('Akü zayıf görünüyor, test et', Severity.watch, 0));
    out.sort((a, b) => a.severity.index.compareTo(b.severity.index));
    return out;
  }

  /// Kilometre tutarlılığı: gösterge ile motor beyni arasında büyük fark var mı?
  String? kmWarning(Vehicle v) {
    if (v.km == null || v.ecuKm == null) return null;
    final diff = (v.km! - v.ecuKm!).abs();
    if (diff > 1000) return 'Gösterge (${v.km} km) ile motor beyni (${v.ecuKm} km) arasında $diff km fark var.';
    return null;
  }
}

/// Tarih biçimi: 29.11.2026
String trDate(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}.${d.month.toString().padLeft(2, '0')}.${d.year}';

/// Binlik ayraçlı sayı: 12.500
String trNum(num n) {
  final s = n.round().abs().toString();
  final b = StringBuffer(n < 0 ? '-' : '');
  for (var i = 0; i < s.length; i++) {
    if (i > 0 && (s.length - i) % 3 == 0) b.write('.');
    b.write(s[i]);
  }
  return b.toString();
}
