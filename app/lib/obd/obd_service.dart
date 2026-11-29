import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_blue_plus/flutter_blue_plus.dart';

import 'package:usb_serial/usb_serial.dart' show UsbDevice;

import 'dtc_parser.dart';
import 'obd_links.dart';
import 'models.dart';

enum ObdState { disconnected, scanning, connecting, initializing, ready, error }

/// Bulunan bir Bluetooth adaptör.
class FoundAdapter {
  final BluetoothDevice device;
  final String name;
  final int rssi;
  const FoundAdapter(this.device, this.name, this.rssi);

  /// Adı OBD adaptörüne benziyor mu (listede üste çıkarmak için)
  bool get looksLikeObd {
    final n = name.toLowerCase();
    return knownAdapterNames.any(n.contains);
  }

  /// Telefona çok yakın (aynı araç içinde) mı? Sinyal gücüne göre kaba tahmin.
  bool get isNear => rssi >= -65;

  /// Adaptörlerin Bluetooth adlarında sık geçen ifadeler (küçük harf).
  static const knownAdapterNames = [
    'obd', 'elm', 'vlink', 'v-link', 'vgate', 'icar', 'veepeak', 'viecar', 'konnwei',
    'carista', 'kiwi', 'autophix', 'thinkcar', 'scan tool',
  ];
}

/// Bluetooth hatalarını kullanıcının anlayacağı Türkçe bir açıklamaya çevirir.
/// Ham hata metni (örn. "FlutterBluePlusException | connect | android-code: 133")
/// kullanıcıya gösterilmez.
String friendlyBleError(Object e, {bool scanning = false}) {
  final t = e.toString().toLowerCase();
  if (t.contains('bluetooth') && (t.contains('off') || t.contains('kapalı') || t.contains('not on') || t.contains('adapter is off'))) {
    return 'Telefonun Bluetooth\'u kapalı. Bluetooth\'u açıp tekrar dene.';
  }
  if (t.contains('permission') || t.contains('izin')) {
    return 'Bluetooth ve konum izni gerekiyor. Telefon ayarlarından Göstergem\'e izin verip tekrar dene.';
  }
  if (scanning) {
    return 'Cihaz araması başlatılamadı. Bluetooth\'un açık olduğundan emin olup tekrar dene.';
  }
  if (t.contains('timeout') || t.contains('timed out')) {
    return 'Adaptör cevap vermedi. Adaptörün takılı, kontağın açık olduğundan emin olup tekrar dene.';
  }
  // Android 133 (GATT_ERROR) ve benzerleri: çoğunlukla seçilen cihaz OBD adaptörü değildir
  // ya da adaptör başka bir uygulamaya/telefona bağlıdır.
  return 'Bu cihaza bağlanılamadı. Seçtiğin cihaz OBD adaptörü olmayabilir (yazıcı, kulaklık vb.) '
      'ya da adaptör başka bir telefona bağlı olabilir. Adaptörün takılı ve kontağın açık olduğundan '
      'emin olup tekrar dene.';
}

/// Wi-Fi bağlantı hatalarını anlaşılır Türkçeye çevirir.
String friendlyWifiError(Object e) {
  final t = e.toString().toLowerCase();
  if (t.contains('timed out') || t.contains('timeout')) {
    return 'Wi-Fi adaptörüne ulaşılamadı. Telefonun adaptörün Wi-Fi ağına bağlı olduğundan emin ol '
        '(ağ adı genelde "WiFi_OBDII", "V-LINK" gibidir). Android\'de mobil veriyi geçici olarak kapatman gerekebilir.';
  }
  if (t.contains('refused') || t.contains('unreachable') || t.contains('no route')) {
    return 'Bu adreste adaptör bulunamadı. Adres ve port bilgisini kontrol et '
        '(çoğu adaptör için 192.168.0.10 ve 35000).';
  }
  return 'Wi-Fi adaptörüne bağlanılamadı. Adaptörün takılı, kontağın açık ve telefonun adaptörün '
      'Wi-Fi ağına bağlı olduğundan emin ol.';
}

/// ELM327 uyumlu BLE adaptörle haberleşen servis (Android + iOS).
/// Web'de tarayıcılar araç adaptörlerine güvenilir şekilde bağlanamadığından
/// [isSupportedPlatform] false döner ve arayüz adaptörsüz teşhise yönlendirir.
class ObdService extends ChangeNotifier {
  ObdService._();
  static final instance = ObdService._();

  ObdState state = ObdState.disconnected;
  String? errorMessage;
  String? connectedName;
  final List<FoundAdapter> found = [];
  ScanResultData? lastScan;

  BluetoothDevice? _device;
  BluetoothCharacteristic? _tx; // yazma
  BluetoothCharacteristic? _rx; // bildirim
  StreamSubscription<List<int>>? _rxSub;
  StreamSubscription<BluetoothConnectionState>? _connSub;
  StreamSubscription<List<ScanResult>>? _scanSub;

  // Wi-Fi / USB bağlantısı (Bluetooth'ta null)
  ObdLink? _link;
  StreamSubscription<List<int>>? _linkSub;

  final StringBuffer _buffer = StringBuffer();
  Completer<String>? _pending;
  Future<void> _queue = Future.value();

  static bool get isSupportedPlatform => !kIsWeb;

  bool get isReady => state == ObdState.ready;

  /// Ekranda gösterilen hata mesajını temizler (ör. bağlantı türü değiştirilince).
  void clearError() {
    if (errorMessage == null) return;
    if (state == ObdState.error) state = ObdState.disconnected;
    errorMessage = null;
    notifyListeners();
  }

  void _set(ObdState s, {String? error}) {
    state = s;
    errorMessage = error;
    notifyListeners();
  }

  // ---------------------------------------------------------------- tarama

  Future<void> startDiscovery() async {
    if (!isSupportedPlatform) {
      _set(ObdState.error, error: 'Adaptör bağlantısı mobil uygulamada çalışır.');
      return;
    }
    if (!await FlutterBluePlus.isSupported) {
      _set(ObdState.error, error: 'Bu cihaz Bluetooth LE desteklemiyor.');
      return;
    }
    if (defaultTargetPlatform == TargetPlatform.android) {
      try {
        await FlutterBluePlus.turnOn();
      } catch (_) {/* kullanıcı reddetti, aşağıda kontrol ediliyor */}
    }
    final adapter = await FlutterBluePlus.adapterState
        .where((s) => s != BluetoothAdapterState.unknown)
        .first
        .timeout(const Duration(seconds: 5), onTimeout: () => BluetoothAdapterState.unknown);
    if (adapter != BluetoothAdapterState.on) {
      _set(ObdState.error, error: 'Bluetooth kapalı. Lütfen açın.');
      return;
    }

    found.clear();
    _set(ObdState.scanning);
    await _scanSub?.cancel();
    _scanSub = FlutterBluePlus.scanResults.listen((results) {
      for (final r in results) {
        final name = r.advertisementData.advName.isNotEmpty
            ? r.advertisementData.advName
            : r.device.platformName;
        if (name.isEmpty) continue;
        final i = found.indexWhere((f) => f.device.remoteId == r.device.remoteId);
        final item = FoundAdapter(r.device, name, r.rssi);
        if (i >= 0) {
          found[i] = item;
        } else {
          found.add(item);
        }
      }
      found.sort((a, b) {
        if (a.looksLikeObd != b.looksLikeObd) return a.looksLikeObd ? -1 : 1;
        return b.rssi.compareTo(a.rssi);
      });
      notifyListeners();
    });
    try {
      await FlutterBluePlus.startScan(timeout: const Duration(seconds: 10));
      await FlutterBluePlus.isScanning.where((s) => !s).first;
    } catch (e) {
      _set(ObdState.error, error: friendlyBleError(e, scanning: true));
      return;
    }
    if (state == ObdState.scanning) _set(ObdState.disconnected);
  }

  Future<void> stopDiscovery() async {
    await FlutterBluePlus.stopScan();
    if (state == ObdState.scanning) _set(ObdState.disconnected);
  }

  // ---------------------------------------------------------------- bağlantı

  Future<bool> connect(FoundAdapter adapter) async {
    if (_link != null) await disconnect();
    await FlutterBluePlus.stopScan();
    _set(ObdState.connecting);
    try {
      final d = adapter.device;
      await d.connect(timeout: const Duration(seconds: 15), autoConnect: false);
      _device = d;
      connectedName = adapter.name;
      _connSub = d.connectionState.listen((s) {
        if (s == BluetoothConnectionState.disconnected && state != ObdState.disconnected) {
          _cleanup();
          _set(ObdState.disconnected, error: 'Adaptör bağlantısı koptu.');
        }
      });

      if (!await _findSerialCharacteristics(d)) {
        await disconnect();
        _set(ObdState.error,
            error: '"${adapter.name}" bir OBD adaptörü değil. Listeden adaptörünü seç '
                '(adında genelde OBD, ELM, Vgate, vLink gibi bir ifade geçer).');
        return false;
      }

      _set(ObdState.initializing);
      final ok = await _initElm();
      if (!ok) return false;
      _set(ObdState.ready);
      return true;
    } catch (e) {
      await disconnect();
      _set(ObdState.error, error: friendlyBleError(e));
      return false;
    }
  }

  // ---------------------------------------------------------------- Wi-Fi ve USB

  /// Wi-Fi OBD adaptörüne bağlanır (telefon önce adaptörün Wi-Fi ağına bağlanmış olmalı).
  Future<bool> connectWifi({String host = defaultWifiHost, int port = defaultWifiPort}) =>
      _connectLink(() => openWifiLink(host, port), wifi: true);

  /// USB kablolu OBD adaptörüne bağlanır (yalnızca Android, OTG ile).
  Future<bool> connectUsb(UsbDevice device) => _connectLink(() => openUsbLink(device));

  Future<bool> _connectLink(Future<ObdLink> Function() open, {bool wifi = false}) async {
    if (state == ObdState.scanning) await stopDiscovery();
    await disconnect();
    _set(ObdState.connecting);
    try {
      final link = await open();
      _link = link;
      connectedName = link.name;
      _linkSub = link.input.listen(
        _onData,
        onDone: () {
          if (_link == link && state != ObdState.disconnected) {
            _cleanup();
            _set(ObdState.disconnected, error: 'Adaptör bağlantısı koptu.');
          }
        },
        onError: (_) {},
        cancelOnError: false,
      );
      _set(ObdState.initializing);
      // USB'de doğru hızı bul: ELM327 "ATZ"ye kendi adıyla cevap verir.
      final negotiate = link.negotiate;
      if (negotiate != null) {
        final found = await negotiate(() async {
          final r = await send('ATZ', timeout: const Duration(seconds: 3));
          return r.toUpperCase().contains('ELM');
        });
        if (!found) {
          await disconnect();
          _set(ObdState.error,
              error: 'Kablo bağlandı ama OBD adaptörü cevap vermedi. Kablonun bir ELM327 OBD kablosu olduğundan '
                  've aracın OBD soketine takılı olduğundan emin ol.');
          return false;
        }
      }
      final ok = await _initElm();
      if (!ok) return false;
      _set(ObdState.ready);
      return true;
    } catch (e) {
      await disconnect();
      _set(ObdState.error, error: wifi ? friendlyWifiError(e) : (e is UsbLinkException ? e.message : friendlyBleError(e)));
      return false;
    }
  }

  /// ELM327 BLE adaptörleri seri port gibi davranan bir servis sunar.
  /// Markaya göre UUID değiştiği için (FFF0, FFE0, 18F0, Vgate'in özel UUID'si...)
  /// standart servisleri atlayıp hem yazılabilir hem bildirimli karakteristiği arıyoruz.
  Future<bool> _findSerialCharacteristics(BluetoothDevice d) async {
    final services = await d.discoverServices();
    const skip = ['00001800', '00001801', '0000180a', '0000180f'];
    const preferred = ['0000fff0', '0000ffe0', '000018f0', 'e7810a71'];

    services.sort((a, b) {
      int rank(BluetoothService s) {
        final u = s.uuid.str128.toLowerCase();
        final i = preferred.indexWhere(u.startsWith);
        return i < 0 ? 99 : i;
      }
      return rank(a).compareTo(rank(b));
    });

    for (final s in services) {
      final u = s.uuid.str128.toLowerCase();
      if (skip.any(u.startsWith)) continue;
      BluetoothCharacteristic? tx;
      BluetoothCharacteristic? rx;
      for (final c in s.characteristics) {
        final p = c.properties;
        if (rx == null && (p.notify || p.indicate)) rx = c;
        if (tx == null && (p.write || p.writeWithoutResponse)) tx = c;
      }
      if (tx != null && rx != null) {
        _tx = tx;
        _rx = rx;
        await rx.setNotifyValue(true);
        _rxSub = rx.onValueReceived.listen(_onData);
        return true;
      }
    }
    return false;
  }

  void _onData(List<int> bytes) {
    _buffer.write(latin1.decode(bytes, allowInvalid: true));
    final text = _buffer.toString();
    if (text.contains('>') && _pending != null && !_pending!.isCompleted) {
      _buffer.clear();
      _pending!.complete(text);
    }
  }

  Future<bool> _initElm() async {
    await send('ATZ', timeout: const Duration(seconds: 4)); // sıfırla
    for (final cmd in ['ATE0', 'ATL0', 'ATS0', 'ATH0', 'ATAT1', 'ATSP0']) {
      await send(cmd);
    }
    // Protokolü otomatik bulması için ilk sorgu uzun sürebilir.
    final r = await send('0100', timeout: const Duration(seconds: 12));
    if (isNoVehicleResponse(r) || !r.replaceAll(' ', '').contains('4100')) {
      _set(ObdState.error,
          error: 'Adaptör bağlandı ama araçla konuşamadı. Kontağın açık olduğundan emin olun.');
      return false;
    }
    return true;
  }

  /// Tek komut gönderir, ELM'nin '>' istemini bekleyip cevabı döndürür.
  /// Komutlar sıraya alınır; aynı anda iki komut gitmez.
  Future<String> send(String command, {Duration timeout = const Duration(seconds: 5)}) {
    final run = _queue.then((_) => _sendNow(command, timeout));
    _queue = run.then((_) {}, onError: (_) {});
    return run;
  }

  Future<String> _sendNow(String command, Duration timeout) async {
    final tx = _tx;
    final link = _link;
    if (tx == null && link == null) throw StateError('Adaptör bağlı değil');
    _buffer.clear();
    _pending = Completer<String>();
    final data = utf8.encode('$command\r');
    if (link != null) {
      await link.write(data);
    } else {
      final noResp = tx!.properties.writeWithoutResponse && !tx.properties.write;
      // BLE paketleri küçüktür; uzun komutları 20 baytlık parçalara böl.
      for (var i = 0; i < data.length; i += 20) {
        final end = i + 20 > data.length ? data.length : i + 20;
        await tx.write(data.sublist(i, end), withoutResponse: noResp);
      }
    }
    try {
      final raw = await _pending!.future.timeout(timeout);
      return raw.replaceAll('>', '').replaceAll(command, '').trim();
    } on TimeoutException {
      final partial = _buffer.toString();
      _buffer.clear();
      return partial.trim();
    }
  }

  Future<void> disconnect() async {
    final d = _device;
    final link = _link;
    _cleanup();
    if (link != null) {
      try {
        await link.close();
      } catch (_) {}
    }
    if (d != null) {
      try {
        await d.disconnect();
      } catch (_) {}
    }
    _set(ObdState.disconnected);
  }

  void _cleanup() {
    _linkSub?.cancel();
    _linkSub = null;
    _link = null;
    _rxSub?.cancel();
    _connSub?.cancel();
    _rxSub = null;
    _connSub = null;
    _tx = null;
    _rx = null;
    _device = null;
    connectedName = null;
  }

  // ---------------------------------------------------------------- teşhis

  /// Kayıtlı (mod 03) ve bekleyen (mod 07) arıza kodlarını okur.
  Future<ScanResultData> readFaults() async {
    final stored = parseDtcResponse(await send('03', timeout: const Duration(seconds: 8)));
    final pending = parseDtcResponse(
      await send('07', timeout: const Duration(seconds: 8)),
      responseMode: '47',
    );
    lastScan = ScanResultData(
      storedCodes: stored,
      pendingCodes: pending.where((c) => !stored.contains(c)).toList(),
      at: DateTime.now(),
    );
    notifyListeners();
    return lastScan!;
  }

  /// Arıza kodlarını siler ve motor lambasını söndürür (mod 04).
  /// Arıza giderilmediyse lamba tekrar yanar.
  Future<bool> clearFaults() async {
    final r = await send('04', timeout: const Duration(seconds: 8));
    return r.replaceAll(' ', '').contains('44');
  }

  /// Arıza lambası ve emisyon hazırlık testleri (TÜVTÜRK ön kontrolü için).
  Future<MonitorStatus?> readMonitors() async {
    final b = pidBytes(await send('0101'), '01', count: 4);
    if (b == null) return null;
    final a = b[0], bb = b[1], c = b[2], d = b[3];
    final diesel = (bb & 0x08) != 0;
    final m = <String, bool>{};
    // Ortak testler: B baytı (bit 0-2 destek, bit 4-6 tamamlanmadı)
    const common = ['Tekleme', 'Yakıt sistemi', 'Parçalar'];
    for (var i = 0; i < 3; i++) {
      if ((bb >> i) & 1 == 1) m[common[i]] = ((bb >> (i + 4)) & 1) == 0;
    }
    final names = diesel
        ? ['NMHC katalizör', 'NOx/SCR', '', 'Turbo basıncı', '', 'Egzoz gazı sensörü', 'Partikül filtresi (DPF)', 'EGR/VVT']
        : ['Katalizör', 'Isıtmalı katalizör', 'Buharlaşma (EVAP)', 'İkincil hava', 'Klima gazı', 'Oksijen sensörü', 'Oksijen sensörü ısıtıcı', 'EGR/VVT'];
    for (var i = 0; i < 8; i++) {
      if (names[i].isEmpty) continue;
      if ((c >> i) & 1 == 1) m[names[i]] = ((d >> i) & 1) == 0;
    }
    return MonitorStatus(milOn: (a & 0x80) != 0, dtcCount: a & 0x7F, diesel: diesel, monitors: m);
  }

  /// Kodlar silindikten sonra gidilen km ve ısınma sayısı.
  Future<SinceClear> readSinceClear() async {
    final dist = pidBytes(await send('0131'), '31', count: 2);
    final warm = pidBytes(await send('0130'), '30');
    return SinceClear(km: dist == null ? null : dist[0] * 256 + dist[1], warmups: warm?.first);
  }

  /// Motor beynindeki kilometre (PID A6, yeni araçlarda). Desteklenmiyorsa null.
  Future<int?> readOdometer() async {
    final b = pidBytes(await send('01A6'), 'A6', count: 4);
    if (b == null) return null;
    return ((b[0] << 24) | (b[1] << 16) | (b[2] << 8) | b[3]) ~/ 10;
  }

  /// Hibrit/elektrikli batarya kalan ömrü % (PID 5B). Desteklenmiyorsa null.
  Future<double?> readHybridBattery() async {
    final b = pidBytes(await send('015B'), '5B');
    return b == null ? null : b.first * 100 / 255;
  }

  /// Akü / şarj voltajı.
  Future<double?> readVoltage() async => parseVoltage(await send('ATRV'));

  Future<LiveSnapshot> readLive() async {
    return LiveSnapshot(
      rpm: parseRpm(await send('010C')),
      speedKmh: parseSpeed(await send('010D')),
      coolantC: parseCoolant(await send('0105')),
      engineLoadPct: parsePercent(await send('0104'), '04'),
      throttlePct: parsePercent(await send('0111'), '11'),
      batteryV: parseVoltage(await send('ATRV')),
    );
  }
}
