import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../obd/models.dart';
import 'demo_api.dart';

Severity severityFrom(String? s) => switch (s) {
      'urgent' => Severity.urgent,
      'info' => Severity.info,
      _ => Severity.watch,
    };

/// Fotoğraftan ya da belirtiden çıkan tek bir bulgu (örn. "Akü şarj lambası").
class Finding {
  final String name;
  final String color; // kırmızı / sarı / yeşil / mavi / bilinmiyor
  final Severity severity;
  final String meaning;
  final String advice;
  const Finding(this.name, this.color, this.severity, this.meaning, this.advice);

  factory Finding.fromJson(Map<String, dynamic> j) => Finding(
        j['name'] as String? ?? 'Bilinmeyen',
        j['color'] as String? ?? 'bilinmiyor',
        severityFrom(j['severity'] as String?),
        j['meaning'] as String? ?? '',
        j['advice'] as String? ?? '',
      );
}

class DiagnosisResult {
  final List<Finding> findings;
  final String summary;
  final String serviceCategory;
  const DiagnosisResult(this.findings, this.summary, this.serviceCategory);

  factory DiagnosisResult.fromJson(Map<String, dynamic> j) => DiagnosisResult(
        [for (final f in (j['findings'] as List? ?? const [])) Finding.fromJson(f as Map<String, dynamic>)],
        j['summary'] as String? ?? '',
        j['serviceCategory'] as String? ?? 'genel',
      );
}

class ServicePlace {
  final String id;
  final String name;
  final String address;
  final double lat;
  final double lng;
  final double distanceKm;
  final String? phone;
  final bool? openNow;
  final double? rating;
  final String? mapsUrl;

  /// Yönetim panelinden onaylanmış (anlaşmalı) servis
  final bool partner;

  /// Panelde "öne çıkar" işaretli; listede en üstte
  final bool featured;

  const ServicePlace({
    required this.id,
    required this.name,
    required this.address,
    required this.lat,
    required this.lng,
    required this.distanceKm,
    this.phone,
    this.openNow,
    this.rating,
    this.mapsUrl,
    this.partner = false,
    this.featured = false,
  });

  factory ServicePlace.fromJson(Map<String, dynamic> j) => ServicePlace(
        id: j['id'] as String? ?? '',
        name: j['name'] as String? ?? 'Servis',
        address: j['address'] as String? ?? '',
        lat: (j['lat'] as num).toDouble(),
        lng: (j['lng'] as num).toDouble(),
        distanceKm: (j['distanceKm'] as num?)?.toDouble() ?? 0,
        phone: j['phone'] as String?,
        openNow: j['openNow'] as bool?,
        rating: (j['rating'] as num?)?.toDouble(),
        mapsUrl: j['mapsUrl'] as String?,
        partner: j['partner'] as bool? ?? false,
        featured: j['featured'] as bool? ?? false,
      );
}

/// Bir servisin pahalı bilgileri: yalnızca kullanıcı servise dokununca istenir.
class ServiceDetails {
  final String? phone;
  final bool? openNow;
  final double? rating;
  const ServiceDetails({this.phone, this.openNow, this.rating});

  factory ServiceDetails.fromJson(Map<String, dynamic> j) => ServiceDetails(
        phone: j['phone'] as String?,
        openNow: j['openNow'] as bool?,
        rating: (j['rating'] as num?)?.toDouble(),
      );
}

class ApiException implements Exception {
  final String message;
  ApiException(this.message);
  @override
  String toString() => message;
}

/// Backend ile konuşan istemci. API anahtarları backend'de tutulur.
class ApiClient {
  ApiClient._();
  static final instance = ApiClient._();

  final _base = Uri.parse(AppConfig.apiBaseUrl);

  Future<Map<String, dynamic>> _post(String path, Map<String, dynamic> body) async {
    // Sunucu adresi verilmeden derlendiyse örnek cevaplarla çalış (akışı denemek için).
    if (AppConfig.demoMode) {
      await Future<void>.delayed(const Duration(milliseconds: 1200));
      return demoResponse(path, body);
    }
    try {
      final res = await http
          .post(_base.resolve(path),
              headers: {'Content-Type': 'application/json'}, body: jsonEncode(body))
          .timeout(const Duration(seconds: 60));
      final data = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      if (res.statusCode != 200) {
        throw ApiException(data['error'] as String? ?? 'Sunucu hatası (${res.statusCode})');
      }
      return data;
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException('Sunucuya ulaşılamadı. İnternet bağlantınızı kontrol edin.');
    }
  }

  /// Gösterge paneli fotoğrafındaki lambaları tanır.
  Future<DiagnosisResult> analyzeDashboardPhoto(Uint8List bytes, String mimeType) async {
    final data = await _post('/api/analyze-photo', {
      'image': base64Encode(bytes),
      'mimeType': mimeType,
    });
    return DiagnosisResult.fromJson(data);
  }

  /// Kullanıcının anlattığı belirtileri yorumlar.
  Future<DiagnosisResult> analyzeSymptoms(String text, {String? vehicle}) async {
    final data = await _post('/api/analyze-symptom', {'text': text, 'vehicle': vehicle});
    return DiagnosisResult.fromJson(data);
  }

  /// Veritabanında olmayan bir arıza kodu için açıklama ister.
  Future<DtcInfo> explainCode(String code, {String? vehicle}) async {
    final j = await _post('/api/explain-code', {'code': code, 'vehicle': vehicle});
    return DtcInfo(
      code: code,
      title: j['title'] as String? ?? code,
      explanation: j['explanation'] as String? ?? '',
      driveAdvice: j['driveAdvice'] as String? ?? '',
      severity: severityFrom(j['severity'] as String?),
      system: j['system'] as String? ?? '',
      possibleCauses: [for (final c in (j['possibleCauses'] as List? ?? const [])) c.toString()],
      serviceCategory: j['serviceCategory'] as String? ?? 'genel',
    );
  }

  Future<List<ServicePlace>> nearbyServices(double lat, double lng, {String category = 'genel'}) async {
    final data = await _post('/api/services', {
      'lat': lat,
      'lng': lng,
      'category': category,
      'radius': AppConfig.serviceRadiusMeters,
    });
    return [
      for (final p in (data['places'] as List? ?? const [])) ServicePlace.fromJson(p as Map<String, dynamic>)
    ];
  }

  /// Anonim kullanım olaylarını gönderir (Telemetry kullanır).
  Future<void> sendEvents(String device, String platform, List<Map<String, String>> events) async {
    await _post('/api/events', {'device': device, 'platform': platform, 'events': events});
  }

  Future<void> sendFeedback({
    required String device,
    required String kind,
    String? code,
    bool? helpful,
    String? comment,
  }) async {
    await _post('/api/feedback', {
      'device': device,
      'kind': kind,
      'code': code,
      'helpful': helpful,
      'comment': comment,
    });
  }

  Future<ServiceDetails> serviceDetails(String id) async {
    return ServiceDetails.fromJson(await _post('/api/service-details', {'id': id}));
  }

  // ---------------------------------------------------------------- yeni özellikler

  /// Araç raporu linki oluşturur; tam adresi döndürür.
  Future<String> createReport(Map<String, dynamic> body) async {
    final j = await _post('/api/reports', body);
    final path = j['path'] as String? ?? '/rapor/${j['id']}';
    // Deneme modunda gerçek rapor oluşmaz; GitHub'daki örnek rapor gösterilir.
    return AppConfig.demoMode ? '${AppConfig.publicSiteUrl}/rapor/ornek/' : _base.resolve(path).toString();
  }

  /// Parça + işçilik fiyat aralığı (TL). Kod veya onarım adıyla.
  Future<CostEstimate> costEstimate({String? code, String? repair, String? vehicle}) async {
    final j = await _post('/api/cost-estimate', {'code': code, 'repair': repair, 'vehicle': vehicle});
    return CostEstimate(
      min: (j['min'] as num?)?.toInt() ?? 0,
      max: (j['max'] as num?)?.toInt() ?? 0,
      items: [for (final x in (j['items'] as List? ?? const [])) x.toString()],
      note: j['note'] as String? ?? '',
    );
  }

  /// Bu kod gerçekte neyle çözüldü? (kullanıcıların bildirdikleri)
  Future<FixStats> fixStats(String code) async {
    final j = await _post('/api/fix-stats', {'code': code});
    return FixStats(
      total: (j['total'] as num?)?.toInt() ?? 0,
      fixes: [
        for (final f in (j['fixes'] as List? ?? const []))
          (fix: (f as Map)['fix'].toString(), pct: (f['pct'] as num?)?.toInt() ?? 0)
      ],
      options: [for (final o in (j['options'] as List? ?? const [])) o.toString()],
    );
  }

  Future<void> addFix(String code, String fix, {String? device}) async {
    await _post('/api/fixes', {'code': code, 'fix': fix, 'device': device});
  }

  /// Teklif isteği / fiyat kontrolü / ustaya sor.
  Future<void> sendQuote(Map<String, dynamic> body) async {
    await _post('/api/quotes', body);
  }
}

class CostEstimate {
  final int min;
  final int max;
  final List<String> items;
  final String note;
  const CostEstimate({required this.min, required this.max, this.items = const [], this.note = ''});
}

class FixStats {
  final int total;
  final List<({String fix, int pct})> fixes;
  final List<String> options;
  const FixStats({required this.total, required this.fixes, required this.options});
}
