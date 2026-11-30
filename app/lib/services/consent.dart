import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';

/// Kullanım koşulları kabulü ve açık rızalar (telefonda saklanır).
///
/// Koşullar değişirse [termsVersion] artırılır; kabul ekranı herkese yeniden çıkar.
class Consent {
  Consent._();
  static final instance = Consent._();

  /// Kullanım koşullarının ve risk bilgilendirmesinin sürümü (tarih).
  static const termsVersion = '2026-11-29';

  static const _termsKey = 'terms_accepted_version';
  static const _termsAtKey = 'terms_accepted_at';
  static const _aiKey = 'ai_transfer_consent';
  static const _aiAtKey = 'ai_transfer_consent_at';
  // Web'de çerez bildirimi (cerez.js) bu anahtarı yazar.
  static const _analyticsKey = 'analytics_consent';

  /// Yasal sayfa adresi (backend sunar).
  static Uri legalUrl([String slug = '']) =>
      Uri.parse('${AppConfig.publicBaseUrl}/yasal/${slug.isEmpty ? '' : '$slug/'}');

  Future<SharedPreferences?> _prefs() async {
    try {
      return await SharedPreferences.getInstance();
    } catch (_) {
      return null;
    }
  }

  Future<bool> termsAccepted() async => (await _prefs())?.getString(_termsKey) == termsVersion;

  Future<DateTime?> termsAcceptedAt() async {
    final s = (await _prefs())?.getString(_termsAtKey);
    return s == null ? null : DateTime.tryParse(s);
  }

  Future<void> acceptTerms() async {
    final p = await _prefs();
    await p?.setString(_termsKey, termsVersion);
    await p?.setString(_termsAtKey, DateTime.now().toIso8601String());
  }

  /// Yapay zekâ teşhisi için yurt dışına aktarım rızası. null: henüz sorulmadı.
  Future<bool?> aiConsent() async => (await _prefs())?.getBool(_aiKey);

  Future<void> setAiConsent(bool value) async {
    final p = await _prefs();
    await p?.setBool(_aiKey, value);
    await p?.setString(_aiAtKey, DateTime.now().toIso8601String());
  }

  /// İstatistik sayımına izin var mı? Mobilde gizlilik politikasıyla bildirilir (meşru menfaat);
  /// web'de yalnızca çerez bildiriminde "Kabul et" denirse.
  Future<bool> analyticsAllowed() async {
    if (!kIsWeb) return true;
    return (await _prefs())?.getBool(_analyticsKey) == true;
  }
}
