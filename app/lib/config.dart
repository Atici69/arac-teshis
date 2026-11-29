/// Uygulama ayarları. Derlerken değiştirilebilir:
///   flutter run --dart-define=API_BASE_URL=https://api.senin-alanin.com
class AppConfig {
  /// Backend adresi (yapay zekâ analizi ve yakın servis arama buradan geçer).
  /// API anahtarları asla uygulamaya konmaz, sadece backend'de durur.
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:8787',
  );

  /// Adaptör satış sayfası (kendi mağazan, Trendyol mağazan vb.)
  static const shopUrl = String.fromEnvironment(
    'SHOP_URL',
    defaultValue: 'https://ornek-magaza.com/adaptor',
  );

  /// Sipariş için WhatsApp numarası (ülke koduyla, + olmadan). Boşsa buton gizlenir.
  static const whatsappOrderNumber = String.fromEnvironment(
    'WHATSAPP_ORDER',
    defaultValue: '',
  );

  /// Ön bilgilendirme formu + mesafeli satış sözleşmesi sayfası (sitede yayınlanınca verilir).
  static const salesTermsUrl = String.fromEnvironment('SALES_TERMS_URL', defaultValue: '');

  /// Yakın servis arama yarıçapı (metre)
  static const serviceRadiusMeters = 10000;
}
