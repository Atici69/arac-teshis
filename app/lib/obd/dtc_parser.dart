/// ELM327 cevaplarını çözümleyen saf fonksiyonlar (Bluetooth'tan bağımsız,
/// bu yüzden birim testleriyle doğrulanabilir).

final _hexOnly = RegExp(r'^[0-9A-F]+$');
final _framePrefix = RegExp(r'^[0-9A-F]:');
final _lengthHeader = RegExp(r'^[0-9A-F]{3}$');

/// Satırlara ayırır, boşlukları atar, ELM durum mesajlarını eler.
/// Çok çerçeveli CAN cevaplarını ("0:...", "1:...") tek mesajda birleştirir.
List<String> _messages(String raw) {
  final out = <String>[];
  String? multi;
  int? multiLen; // çok çerçeveli mesajın bildirilen bayt uzunluğu

  void flush() {
    if (multi != null && multi!.isNotEmpty) {
      var m = multi!;
      // Son çerçevedeki dolgu baytlarını at
      if (multiLen != null && m.length > multiLen! * 2) m = m.substring(0, multiLen! * 2);
      out.add(m);
    }
    multi = null;
    multiLen = null;
  }

  for (var line in raw.toUpperCase().split(RegExp(r'[\r\n]+'))) {
    line = line.replaceAll(RegExp(r'\s+'), '').replaceAll('>', '');
    if (line.isEmpty) continue;
    if (line.startsWith('SEARCHING')) line = line.substring(9).replaceAll('.', '');
    if (line.isEmpty) continue;
    if (_lengthHeader.hasMatch(line)) {
      // Çok çerçeveli cevabın başındaki bayt sayısı satırı (örn. "00A" = 10 bayt)
      flush();
      multi = '';
      multiLen = int.parse(line, radix: 16);
      continue;
    }
    if (_framePrefix.hasMatch(line)) {
      multi = (multi ?? '') + line.substring(2);
      continue;
    }
    flush();
    if (_hexOnly.hasMatch(line)) out.add(line);
  }
  flush();
  return out;
}

/// 2 baytlık ham kodu (örn. "0133") okunur koda (örn. "P0133") çevirir.
String decodeDtc(String fourHex) {
  final b1 = int.parse(fourHex.substring(0, 2), radix: 16);
  const letters = ['P', 'C', 'B', 'U'];
  final letter = letters[b1 >> 6];
  final d1 = (b1 >> 4) & 0x3;
  final d2 = (b1 & 0xF).toRadixString(16);
  return '$letter$d1$d2${fourHex.substring(2, 4)}'.toUpperCase();
}

/// Mod 03 (kayıtlı), 07 (bekleyen) veya 0A (kalıcı) cevabından arıza kodlarını çıkarır.
/// [responseMode] cevabın ilk baytıdır: 03 için "43", 07 için "47", 0A için "4A".
List<String> parseDtcResponse(String raw, {String responseMode = '43'}) {
  final codes = <String>[];
  for (final msg in _messages(raw)) {
    final idx = msg.indexOf(responseMode);
    if (idx < 0) continue;
    var payload = msg.substring(idx + 2);
    // CAN protokolünde ilk bayt kod sayısıdır; bayt sayısı tek ise onu at.
    if ((payload.length ~/ 2).isOdd) payload = payload.substring(2);
    for (var i = 0; i + 4 <= payload.length; i += 4) {
      final chunk = payload.substring(i, i + 4);
      if (chunk == '0000') continue;
      final code = decodeDtc(chunk);
      if (!codes.contains(code)) codes.add(code);
    }
  }
  return codes;
}

/// Mod 01 cevabından ilgili PID'in veri baytlarını döndürür (örn. "010C" için A ve B).
List<int>? pidBytes(String raw, String pid, {int count = 1}) {
  final key = '41${pid.toUpperCase()}';
  for (final msg in _messages(raw)) {
    final idx = msg.indexOf(key);
    if (idx < 0) continue;
    final start = idx + key.length;
    if (msg.length < start + count * 2) continue;
    return [
      for (var i = 0; i < count; i++)
        int.parse(msg.substring(start + i * 2, start + i * 2 + 2), radix: 16),
    ];
  }
  return null;
}

double? parseRpm(String raw) {
  final b = pidBytes(raw, '0C', count: 2);
  return b == null ? null : (b[0] * 256 + b[1]) / 4;
}

double? parseSpeed(String raw) => pidBytes(raw, '0D')?.first.toDouble();

double? parseCoolant(String raw) {
  final b = pidBytes(raw, '05');
  return b == null ? null : b[0] - 40.0;
}

double? parsePercent(String raw, String pid) {
  final b = pidBytes(raw, pid);
  return b == null ? null : b[0] * 100 / 255;
}

/// "ATRV" cevabı, örn. "12.6V"
double? parseVoltage(String raw) {
  final m = RegExp(r'(\d{1,2}[.,]\d)\s*V', caseSensitive: false).firstMatch(raw);
  return m == null ? null : double.tryParse(m.group(1)!.replaceAll(',', '.'));
}

/// Araç bağlantısı yok veya kontak kapalı anlamına gelen cevaplar.
bool isNoVehicleResponse(String raw) {
  final r = raw.toUpperCase();
  return r.contains('UNABLE TO CONNECT') ||
      r.contains('CAN ERROR') ||
      (r.contains('BUS INIT') && r.contains('ERROR')) ||
      (r.contains('NO DATA') && !r.contains('41'));
}
