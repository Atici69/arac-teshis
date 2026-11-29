import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';
import 'consent.dart';

/// Anonim kullanım kaydı (yönetim panelindeki özet için).
/// Kişisel veri gönderilmez: yalnızca rastgele bir cihaz kimliği, platform,
/// olay türü ve varsa arıza kodu / servis kategorisi.
class Telemetry {
  Telemetry._();
  static final instance = Telemetry._();

  String? _device;
  final List<Map<String, String>> _queue = [];
  Timer? _timer;

  String get platform {
    if (kIsWeb) return 'web';
    return switch (defaultTargetPlatform) {
      TargetPlatform.iOS => 'ios',
      TargetPlatform.android => 'android',
      _ => 'web',
    };
  }

  /// Cihaz kimliği: ilk açılışta rastgele üretilir ve saklanır.
  Future<String> deviceId() async {
    if (_device != null) return _device!;
    try {
      final prefs = await SharedPreferences.getInstance();
      var id = prefs.getString('device_id');
      if (id == null) {
        final r = Random.secure();
        id = List.generate(16, (_) => r.nextInt(256).toRadixString(16).padLeft(2, '0')).join();
        await prefs.setString('device_id', id);
      }
      _device = id;
    } catch (_) {
      _device = 'gecici-${DateTime.now().millisecondsSinceEpoch}';
    }
    return _device!;
  }

  /// Olayı sıraya alır; birkaç saniye içinde toplu gönderilir. Hata uygulamayı etkilemez.
  void track(String type, {String? code, String? category}) {
    _queue.add({
      'type': type,
      if (code != null) 'code': code,
      if (category != null) 'category': category,
    });
    _timer ??= Timer(const Duration(seconds: 3), _flush);
  }

  Future<void> _flush() async {
    _timer = null;
    if (_queue.isEmpty) return;
    // Web'de çerez izni yoksa hiçbir şey gönderme ve cihaz kimliği oluşturma.
    if (!await Consent.instance.analyticsAllowed()) {
      _queue.clear();
      return;
    }
    final batch = List<Map<String, String>>.from(_queue.take(20));
    _queue.removeRange(0, batch.length);
    try {
      await ApiClient.instance.sendEvents(await deviceId(), platform, batch);
    } catch (_) {
      // kayıt kaybolabilir; önemli değil
    }
    if (_queue.isNotEmpty) _timer ??= Timer(const Duration(seconds: 3), _flush);
  }
}
