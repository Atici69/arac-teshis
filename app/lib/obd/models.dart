/// Arızanın aciliyeti. Arayüzde renk ve etiket buna göre seçilir.
enum Severity { urgent, watch, info }

extension SeverityLabel on Severity {
  String get label => switch (this) {
        Severity.urgent => 'ACİL',
        Severity.watch => 'TAKİP ET',
        Severity.info => 'BİLGİ',
      };
}

/// Bir arıza kodunun Türkçe açıklaması.
class DtcInfo {
  final String code;
  final String title;
  final String explanation;
  final String driveAdvice;
  final Severity severity;
  final String system;
  final List<String> possibleCauses;

  /// Arızaya bakabilecek servis türü (servis aramada filtre olarak kullanılır)
  final String serviceCategory;

  const DtcInfo({
    required this.code,
    required this.title,
    required this.explanation,
    required this.driveAdvice,
    required this.severity,
    required this.system,
    this.possibleCauses = const [],
    this.serviceCategory = 'genel',
  });
}

/// Tarama sonucu.
class ScanResultData {
  final List<String> storedCodes;
  final List<String> pendingCodes;
  final DateTime at;
  const ScanResultData({
    required this.storedCodes,
    required this.pendingCodes,
    required this.at,
  });

  List<String> get allCodes => {...storedCodes, ...pendingCodes}.toList();
}

/// Canlı veri anlık görüntüsü. Okunamayan değerler null kalır.
class LiveSnapshot {
  final double? rpm;
  final double? speedKmh;
  final double? coolantC;
  final double? engineLoadPct;
  final double? throttlePct;
  final double? batteryV;
  const LiveSnapshot({
    this.rpm,
    this.speedKmh,
    this.coolantC,
    this.engineLoadPct,
    this.throttlePct,
    this.batteryV,
  });
}


/// Mod 01 PID 01: arıza lambası, kod sayısı ve emisyon hazırlık testleri.
class MonitorStatus {
  final bool milOn;
  final int dtcCount;
  final bool diesel;
  /// Desteklenen hazırlık testleri → tamamlandı mı?
  final Map<String, bool> monitors;
  const MonitorStatus({required this.milOn, required this.dtcCount, required this.diesel, required this.monitors});

  int get incomplete => monitors.values.where((ok) => !ok).length;
}

/// Kodlar silindikten sonra geçen mesafe ve ısınma sayısı (PID 31 ve 30).
class SinceClear {
  final int? km;
  final int? warmups;
  const SinceClear({this.km, this.warmups});

  /// Kodlar yakın zamanda silinmiş gibi mi? (ikinci el kontrolünde önemli)
  bool get recentlyCleared => (km != null && km! < 200) || (warmups != null && warmups! < 15);
}
