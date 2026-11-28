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
