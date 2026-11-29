import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api_client.dart';

/// 89990 kuruş → "899,90 TL"
String formatTl(int kurus) {
  final neg = kurus < 0;
  final abs = kurus.abs();
  final lira = (abs ~/ 100).toString();
  final kr = (abs % 100).toString().padLeft(2, '0');
  final grouped = lira.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => '.');
  return '${neg ? '-' : ''}$grouped,$kr TL';
}

const productCategoryLabels = {
  'adaptor': 'OBD adaptörü',
  'bakim': 'Bakım',
  'elektrik': 'Elektrik',
  'aksesuar': 'Aksesuar',
};

const orderStatusLabels = {
  'awaiting_payment': 'Ödeme bekliyor',
  'paid': 'Ödendi, hazırlanıyor',
  'preparing': 'Hazırlanıyor',
  'shipped': 'Kargoda',
  'delivered': 'Teslim edildi',
  'cancelled': 'İptal edildi',
  'payment_failed': 'Ödeme alınamadı',
};

class Product {
  final int id;
  final String name;
  final String category;
  final String? description;
  final String? compatNote;
  final int priceKurus;
  final int stock;
  final String? imageUrl;

  const Product({
    required this.id,
    required this.name,
    required this.category,
    required this.priceKurus,
    required this.stock,
    this.description,
    this.compatNote,
    this.imageUrl,
  });

  bool get inStock => stock > 0;

  factory Product.fromJson(Map<String, dynamic> j) => Product(
        id: (j['id'] as num).toInt(),
        name: j['name'] as String? ?? '',
        category: j['category'] as String? ?? 'aksesuar',
        description: j['description'] as String?,
        compatNote: j['compatNote'] as String?,
        priceKurus: (j['priceKurus'] as num?)?.toInt() ?? 0,
        stock: (j['stock'] as num?)?.toInt() ?? 0,
        imageUrl: j['imageUrl'] as String?,
      );
}

class ShopCatalog {
  final List<Product> products;
  final int shippingKurus;
  final int freeShippingFromKurus;
  final bool cardEnabled;
  final bool transferEnabled;

  const ShopCatalog(this.products, this.shippingKurus, this.freeShippingFromKurus, this.cardEnabled, this.transferEnabled);

  factory ShopCatalog.fromJson(Map<String, dynamic> j) {
    final pay = (j['payment'] as Map?) ?? const {};
    return ShopCatalog(
      [for (final p in (j['products'] as List? ?? const [])) Product.fromJson(p as Map<String, dynamic>)],
      (j['shippingKurus'] as num?)?.toInt() ?? 0,
      (j['freeShippingFromKurus'] as num?)?.toInt() ?? 0,
      pay['card'] == true,
      pay['transfer'] == true,
    );
  }

  int shippingFor(int subtotal) =>
      freeShippingFromKurus > 0 && subtotal >= freeShippingFromKurus ? 0 : shippingKurus;
}

/// Uygulama boyunca tek sepet. Fiyatlar sadece gösterim içindir; tutarı sunucu hesaplar.
class Cart extends ChangeNotifier {
  Cart._();
  static final instance = Cart._();

  final Map<int, ({Product product, int qty})> _lines = {};

  List<({Product product, int qty})> get lines => _lines.values.toList();
  int get count => _lines.values.fold(0, (s, l) => s + l.qty);
  int get subtotalKurus => _lines.values.fold(0, (s, l) => s + l.product.priceKurus * l.qty);
  bool get isEmpty => _lines.isEmpty;

  int qtyOf(int productId) => _lines[productId]?.qty ?? 0;

  void add(Product p, [int n = 1]) => setQty(p, qtyOf(p.id) + n);

  void setQty(Product p, int qty) {
    final max = p.stock.clamp(0, 20);
    final q = qty.clamp(0, max);
    if (q == 0) {
      _lines.remove(p.id);
    } else {
      _lines[p.id] = (product: p, qty: q);
    }
    notifyListeners();
  }

  void clear() {
    _lines.clear();
    notifyListeners();
  }

  List<Map<String, int>> toRequest() => [for (final l in _lines.values) {'id': l.product.id, 'qty': l.qty}];
}

/// Cihazda saklanan sipariş kayıtları (numara + sorgu anahtarı). Hesap gerektirmez.
class OrderHistory {
  static const _key = 'shop_orders';

  static Future<List<({int id, String token})>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_key) ?? const [];
    final out = <({int id, String token})>[];
    for (final s in raw) {
      try {
        final j = jsonDecode(s) as Map<String, dynamic>;
        out.add((id: (j['id'] as num).toInt(), token: j['token'] as String));
      } catch (_) {}
    }
    return out;
  }

  static Future<void> add(int id, String token) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList(_key) ?? <String>[];
    raw.insert(0, jsonEncode({'id': id, 'token': token}));
    await prefs.setStringList(_key, raw.take(30).toList());
  }
}

class ShopService {
  static Future<ShopCatalog> catalog() async => ShopCatalog.fromJson(await ApiClient.instance.shopProducts());
}
