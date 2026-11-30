import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_web_auth_2/flutter_web_auth_2.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import 'api_client.dart' show ApiException;
import 'garage.dart';

class AppUser {
  final int id;
  final String email;
  final String name;
  final bool google;
  const AppUser({required this.id, required this.email, required this.name, required this.google});

  String get display => name.trim().isNotEmpty ? name.trim() : (email.isNotEmpty ? email : 'Göstergem üyesi');

  factory AppUser.fromJson(Map<String, dynamic> j) => AppUser(
        id: (j['id'] as num?)?.toInt() ?? 0,
        email: j['email'] as String? ?? '',
        name: j['name'] as String? ?? '',
        google: j['google'] as bool? ?? false,
      );
  Map<String, dynamic> toJson() => {'id': id, 'email': email, 'name': name, 'google': google};
}

/// Üyelik ve yedekleme. Üyelik isteğe bağlıdır; giriş yapılınca araçlar, karne, bakım ve belgeler
/// sunucuya yedeklenir, başka telefonda giriş yapınca geri gelir.
class Auth extends ChangeNotifier {
  Auth._();
  static final instance = Auth._();

  static const _tokenKey = 'auth_token';
  static const _userKey = 'auth_user';
  static const _promptedKey = 'auth_prompted';
  static const _syncedKey = 'auth_synced_at';

  String? _token;
  AppUser? user;
  DateTime? syncedAt;
  bool syncing = false;
  Timer? _debounce;

  bool get loggedIn => user != null;
  bool get _demo => AppConfig.demoMode;
  Uri _u(String path) => Uri.parse(AppConfig.apiBaseUrl).resolve(path);

  Future<void>? _loading;

  /// Bir kez yükler; birden fazla yerden beklenebilir.
  Future<void> ensureLoaded() => _loading ??= load();

  Future<void> load() async {
    final p = await SharedPreferences.getInstance();
    _token = p.getString(_tokenKey);
    final raw = p.getString(_userKey);
    if (raw != null) user = AppUser.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    final s = p.getString(_syncedKey);
    syncedAt = s == null ? null : DateTime.tryParse(s);
    // Web: Google girişinden dönüşte jeton adresin # kısmında gelir.
    if (kIsWeb) {
      final frag = Uri.base.fragment;
      if (frag.contains('auth_token=') || frag.contains('auth_error=')) {
        final q = Uri.splitQueryString(frag);
        if (q['auth_token'] != null) await _finishLogin(q['auth_token']!);
        if (q['auth_error'] != null) lastError = q['auth_error'];
      }
    }
    Garage.instance.onSaved = _scheduleUpload;
    notifyListeners();
    if (loggedIn && !_demo) unawaited(_refreshMe());
  }

  /// Google dönüşünde oluşan hata (ekranda bir kez gösterilir).
  String? lastError;

  /// İlk açılışta giriş ekranı gösterildi mi?
  Future<bool> prompted() async => (await SharedPreferences.getInstance()).getBool(_promptedKey) ?? false;
  Future<void> setPrompted() async => (await SharedPreferences.getInstance()).setBool(_promptedKey, true);

  // ------------------------------------------------------------ istekler

  Future<Map<String, dynamic>> _req(String method, String path, {Object? body, bool auth = false}) async {
    try {
      final headers = {
        'Content-Type': 'application/json',
        if (auth && _token != null) 'Authorization': 'Bearer $_token',
      };
      final uri = _u(path);
      final payload = body == null ? null : jsonEncode(body);
      final Future<http.Response> call = switch (method) {
        'GET' => http.get(uri, headers: headers),
        'PUT' => http.put(uri, headers: headers, body: payload),
        'DELETE' => http.delete(uri, headers: headers),
        _ => http.post(uri, headers: headers, body: payload),
      };
      final res = await call.timeout(const Duration(seconds: 30));
      final data = res.body.isEmpty ? <String, dynamic>{} : jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
      if (res.statusCode == 401 && auth) {
        await _clear();
        throw ApiException(data['error'] as String? ?? 'Oturumun sona erdi, tekrar giriş yap.');
      }
      if (res.statusCode != 200) throw ApiException(data['error'] as String? ?? 'Sunucu hatası (${res.statusCode})');
      return data;
    } on ApiException {
      rethrow;
    } catch (_) {
      throw ApiException('Sunucuya ulaşılamadı. İnternet bağlantını kontrol et.');
    }
  }

  // ------------------------------------------------------------ giriş

  Future<void> register({required String email, required String password, String name = ''}) async {
    if (_demo) return _demoLogin(name: name, email: email);
    final j = await _req('POST', '/api/auth/register', body: {'email': email, 'password': password, 'name': name});
    await _setSession(j['token'] as String, AppUser.fromJson(j['user'] as Map<String, dynamic>));
    await _afterLogin();
  }

  Future<void> login({required String email, required String password}) async {
    if (_demo) return _demoLogin(email: email);
    final j = await _req('POST', '/api/auth/login', body: {'email': email, 'password': password});
    await _setSession(j['token'] as String, AppUser.fromJson(j['user'] as Map<String, dynamic>));
    await _afterLogin();
  }

  /// Google ile giriş: tarayıcıda Google hesabı seçilir, uygulamaya geri dönülür.
  /// Web'de sayfa Google'a yönlenir; dönüşte [load] girişi tamamlar (bu durumda false döner).
  Future<bool> signInWithGoogle() async {
    if (_demo) {
      await _demoLogin(name: 'Deneme Kullanıcı', email: 'deneme@gostergem.test', google: true);
      return true;
    }
    if (kIsWeb) {
      await launchUrl(_u('/auth/google/start?r=web'), webOnlyWindowName: '_self');
      return false;
    }
    final String result;
    try {
      result = await FlutterWebAuth2.authenticate(url: _u('/auth/google/start?r=app').toString(), callbackUrlScheme: 'gostergem');
    } catch (e) {
      final t = e.toString();
      if (t.contains('CANCELED') || t.contains('cancel')) throw ApiException('Giriş iptal edildi.');
      throw ApiException('Google girişi açılamadı.');
    }
    final q = Uri.parse(result).queryParameters;
    if (q['auth_error'] != null) throw ApiException(q['auth_error']!);
    final token = q['auth_token'];
    if (token == null) throw ApiException('Google girişi tamamlanamadı.');
    await _finishLogin(token);
    return true;
  }

  Future<void> _finishLogin(String token) async {
    _token = token;
    final j = await _req('GET', '/api/me', auth: true);
    await _setSession(token, AppUser.fromJson(j['user'] as Map<String, dynamic>));
    await _afterLogin();
  }

  Future<void> _demoLogin({String name = '', String email = '', bool google = false}) async {
    await Future<void>.delayed(const Duration(milliseconds: 600));
    await _setSession('demo', AppUser(id: 0, email: email, name: name.isEmpty ? 'Deneme Kullanıcı' : name, google: google));
  }

  Future<void> _setSession(String token, AppUser u) async {
    _token = token;
    user = u;
    final p = await SharedPreferences.getInstance();
    await p.setString(_tokenKey, token);
    await p.setString(_userKey, jsonEncode(u.toJson()));
    await setPrompted();
    notifyListeners();
  }

  Future<void> _refreshMe() async {
    try {
      final j = await _req('GET', '/api/me', auth: true);
      user = AppUser.fromJson(j['user'] as Map<String, dynamic>);
      notifyListeners();
    } catch (_) {}
  }

  Future<void> _clear() async {
    _token = null;
    user = null;
    syncedAt = null;
    final p = await SharedPreferences.getInstance();
    await p.remove(_tokenKey);
    await p.remove(_userKey);
    await p.remove(_syncedKey);
    notifyListeners();
  }

  Future<void> logout() async {
    if (!_demo && _token != null) {
      try {
        await _req('POST', '/api/auth/logout', auth: true, body: const {});
      } catch (_) {}
    }
    await _clear();
  }

  /// Hesabı ve sunucudaki yedeği kalıcı olarak siler. Telefondaki kayıtlar kalır.
  Future<void> deleteAccount() async {
    if (!_demo) await _req('DELETE', '/api/me', auth: true);
    await _clear();
  }

  // ------------------------------------------------------------ yedekleme

  /// Girişten sonra: sunucuda yedek varsa ve telefon boşsa geri yükle; yoksa telefondakini yedekle.
  Future<void> _afterLogin() async {
    if (_demo) return;
    try {
      final j = await _req('GET', '/api/me/garage', auth: true);
      final data = j['data'];
      final g = Garage.instance;
      if (data is Map<String, dynamic> && g.isEmpty) {
        await g.importData(data);
        await _markSynced();
      } else {
        await uploadNow();
      }
    } catch (_) {}
  }

  void _scheduleUpload() {
    if (!loggedIn || _demo) return;
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 4), () => unawaited(uploadNow()));
  }

  Future<void> uploadNow() async {
    if (!loggedIn || _demo) return;
    syncing = true;
    notifyListeners();
    try {
      await _req('PUT', '/api/me/garage', auth: true, body: {'data': Garage.instance.exportData()});
      await _markSynced();
    } catch (_) {
    } finally {
      syncing = false;
      notifyListeners();
    }
  }

  /// Sunucudaki yedeği telefona indirir (telefondakinin yerine geçer).
  Future<bool> restore() async {
    if (_demo) return false;
    final j = await _req('GET', '/api/me/garage', auth: true);
    final data = j['data'];
    if (data is! Map<String, dynamic>) return false;
    Garage.instance.onSaved = null; // geri yüklerken tekrar yüklemesin
    await Garage.instance.importData(data);
    Garage.instance.onSaved = _scheduleUpload;
    await _markSynced();
    return true;
  }

  Future<void> _markSynced() async {
    syncedAt = DateTime.now();
    (await SharedPreferences.getInstance()).setString(_syncedKey, syncedAt!.toIso8601String());
    notifyListeners();
  }
}
