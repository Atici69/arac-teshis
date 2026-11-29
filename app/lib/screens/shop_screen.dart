import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../services/shop.dart';
import '../services/telemetry.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'cart_screen.dart';
import 'orders_screen.dart';

/// Mağaza: ürünler backend'den gelir, sepet uygulamada tutulur, ödeme iyzico sayfasında yapılır.
class ShopScreen extends StatefulWidget {
  const ShopScreen({super.key});

  @override
  State<ShopScreen> createState() => _ShopScreenState();
}

class _ShopScreenState extends State<ShopScreen> {
  late Future<ShopCatalog> _catalog;
  String? _category;

  @override
  void initState() {
    super.initState();
    Telemetry.instance.track('shop_open');
    _catalog = ShopService.catalog();
  }

  void _reload() => setState(() => _catalog = ShopService.catalog());

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Mağaza'),
        actions: [
          IconButton(
            tooltip: 'Siparişlerim',
            icon: const Icon(Icons.receipt_long_outlined),
            onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const OrdersScreen())),
          ),
          const _CartButton(),
          const SizedBox(width: 6),
        ],
      ),
      body: SafeArea(
        child: FutureBuilder<ShopCatalog>(
          future: _catalog,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) {
              return const Center(child: CircularProgressIndicator());
            }
            if (snap.hasError) {
              return _Message(
                text: '${snap.error}',
                action: OutlinedButton(onPressed: _reload, child: const Text('Tekrar dene')),
              );
            }
            final cat = snap.data!;
            final cats = {for (final p in cat.products) p.category}.toList();
            final shown = _category == null ? cat.products : cat.products.where((p) => p.category == _category).toList();

            return RefreshIndicator(
              onRefresh: () async => _reload(),
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                children: [
                  const _AdapterHero(),
                  const SizedBox(height: 16),
                  if (cats.length > 1) ...[
                    SizedBox(
                      height: 40,
                      child: ListView(scrollDirection: Axis.horizontal, children: [
                        _Chip(label: 'Tümü', selected: _category == null, onTap: () => setState(() => _category = null)),
                        for (final c in cats)
                          _Chip(
                            label: productCategoryLabels[c] ?? c,
                            selected: _category == c,
                            onTap: () => setState(() => _category = c),
                          ),
                      ]),
                    ),
                    const SizedBox(height: 12),
                  ],
                  if (cat.products.isEmpty) const _NoProducts(),
                  for (final p in shown) Padding(padding: const EdgeInsets.only(bottom: 12), child: _ProductCard(p)),
                  if (cat.freeShippingFromKurus > 0)
                    Text('${formatTl(cat.freeShippingFromKurus)} ve üzeri kargo bedava.',
                        style: const TextStyle(fontSize: 13, color: AppColors.muted)),
                  const SizedBox(height: 16),
                  const _CompatChecker(),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

class _CartButton extends StatelessWidget {
  const _CartButton();

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Cart.instance,
      builder: (context, _) {
        final n = Cart.instance.count;
        return IconButton(
          tooltip: n == 0 ? 'Sepet' : 'Sepet, $n ürün',
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const CartScreen())),
          icon: Badge(
            isLabelVisible: n > 0,
            label: Text('$n'),
            backgroundColor: AppColors.amber,
            textColor: AppColors.ink,
            child: const Icon(Icons.shopping_bag_outlined),
          ),
        );
      },
    );
  }
}

class _AdapterHero extends StatelessWidget {
  const _AdapterHero();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: AppColors.ink, borderRadius: BorderRadius.circular(18)),
      child: const Row(children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('GÖSTERGEM ADAPTÖRÜ',
                style: TextStyle(color: AppColors.amber, fontSize: 12, fontWeight: FontWeight.w800, letterSpacing: 0.6)),
            SizedBox(height: 4),
            Text('Arızanı kendin oku', style: TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w700)),
            SizedBox(height: 4),
            Text('iPhone ve Android uyumlu Bluetooth LE', style: TextStyle(color: Color(0xFFB8C2D1), fontSize: 13)),
          ]),
        ),
        Icon(Icons.settings_input_component, size: 52, color: AppColors.amber),
      ]),
    );
  }
}

class _Chip extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;
  const _Chip({required this.label, required this.selected, required this.onTap});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(label),
          selected: selected,
          onSelected: (_) => onTap(),
          selectedColor: AppColors.ink,
          backgroundColor: AppColors.surface,
          labelStyle: TextStyle(color: selected ? Colors.white : AppColors.ink, fontWeight: FontWeight.w600),
          showCheckmark: false,
          side: BorderSide(color: selected ? AppColors.ink : AppColors.border),
        ),
      );
}

class _ProductCard extends StatelessWidget {
  final Product p;
  const _ProductCard(this.p);

  @override
  Widget build(BuildContext context) {
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Container(
              width: 76,
              height: 76,
              color: AppColors.bg,
              child: p.imageUrl != null && p.imageUrl!.startsWith('https://')
                  ? Image.network(p.imageUrl!, fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => const Icon(Icons.inventory_2_outlined, color: AppColors.muted))
                  : const Icon(Icons.inventory_2_outlined, color: AppColors.muted),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(p.name, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
              const SizedBox(height: 2),
              Text(productCategoryLabels[p.category] ?? p.category,
                  style: const TextStyle(fontSize: 12, color: AppColors.muted)),
              if (p.compatNote != null && p.compatNote!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(p.compatNote!, style: const TextStyle(fontSize: 13, color: AppColors.accent, fontWeight: FontWeight.w600)),
              ],
            ]),
          ),
        ]),
        if (p.description != null && p.description!.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(p.description!, style: const TextStyle(fontSize: 13, height: 1.45, color: Color(0xFF3E4A5C))),
        ],
        const SizedBox(height: 12),
        Row(children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(formatTl(p.priceKurus), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              const Text('KDV dahil', style: TextStyle(fontSize: 11, color: AppColors.muted)),
            ]),
          ),
          if (!p.inStock)
            const SeverityText('Tükendi')
          else
            ListenableBuilder(
              listenable: Cart.instance,
              builder: (context, _) {
                final q = Cart.instance.qtyOf(p.id);
                if (q == 0) {
                  return FilledButton(
                    style: FilledButton.styleFrom(minimumSize: const Size(132, 46)),
                    onPressed: () {
                      Cart.instance.add(p);
                      Telemetry.instance.track('cart_add');
                    },
                    child: const Text('Sepete ekle'),
                  );
                }
                return QtyStepper(
                  qty: q,
                  onMinus: () => Cart.instance.setQty(p, q - 1),
                  onPlus: q < p.stock ? () => Cart.instance.setQty(p, q + 1) : null,
                );
              },
            ),
        ]),
      ]),
    );
  }
}

/// Adet seçici (sepet ve ürün kartında ortak).
class QtyStepper extends StatelessWidget {
  final int qty;
  final VoidCallback? onMinus;
  final VoidCallback? onPlus;
  const QtyStepper({super.key, required this.qty, this.onMinus, this.onPlus});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(border: Border.all(color: AppColors.border), borderRadius: BorderRadius.circular(14)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        IconButton(tooltip: 'Azalt', onPressed: onMinus, icon: const Icon(Icons.remove)),
        Text('$qty', style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700)),
        IconButton(tooltip: 'Arttır', onPressed: onPlus, icon: const Icon(Icons.add)),
      ]),
    );
  }
}

class SeverityText extends StatelessWidget {
  final String text;
  const SeverityText(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(color: AppColors.dangerBg, borderRadius: BorderRadius.circular(999)),
        child: Text(text, style: const TextStyle(color: AppColors.danger, fontWeight: FontWeight.w700, fontSize: 13)),
      );
}

class _NoProducts extends StatelessWidget {
  const _NoProducts();

  Future<void> _open(BuildContext context, Uri uri) async {
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && context.mounted) showSnack(context, 'Açılamadı.');
  }

  @override
  Widget build(BuildContext context) {
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Ürünler yakında burada.', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        const Text('Şimdilik sipariş için bize yazabilirsiniz.', style: TextStyle(color: AppColors.muted)),
        if (AppConfig.whatsappOrderNumber.isNotEmpty) ...[
          const SizedBox(height: 12),
          OutlinedButton(
            onPressed: () => _open(
                context,
                Uri.parse('https://wa.me/${AppConfig.whatsappOrderNumber}'
                    '?text=${Uri.encodeComponent('Merhaba, OBD adaptör sipariş etmek istiyorum.')}')),
            child: const Text('WhatsApp ile sipariş ver'),
          ),
        ],
      ]),
    );
  }
}

class _Message extends StatelessWidget {
  final String text;
  final Widget? action;
  const _Message({required this.text, this.action});

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text(text, textAlign: TextAlign.center),
            if (action != null) ...[const SizedBox(height: 12), action!],
          ]),
        ),
      );
}

enum _Fuel { benzin, dizel }

/// "Aracım uyumlu mu?" — Avrupa'da OBD (EOBD) zorunluluğu: benzinli 2001+, dizel 2004+.
class _CompatChecker extends StatefulWidget {
  const _CompatChecker();

  @override
  State<_CompatChecker> createState() => _CompatCheckerState();
}

class _CompatCheckerState extends State<_CompatChecker> {
  final _year = TextEditingController();
  _Fuel _fuel = _Fuel.benzin;
  String? _result;
  bool? _ok;

  void _check() {
    final y = int.tryParse(_year.text.trim());
    if (y == null || y < 1980 || y > DateTime.now().year + 1) {
      setState(() {
        _ok = null;
        _result = 'Geçerli bir model yılı girin.';
      });
      return;
    }
    final min = _fuel == _Fuel.benzin ? 2001 : 2004;
    setState(() {
      _ok = y >= min;
      _result = _ok!
          ? 'Aracınız büyük ihtimalle uyumlu (OBD-II / EOBD).'
          : '$min öncesi ${_fuel.name} araçlarda OBD soketi olmayabilir. Direksiyon altını kontrol edin.';
    });
  }

  @override
  void dispose() {
    _year.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Aracın adaptörle uyumlu mu?', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        SegmentedButton<_Fuel>(
          segments: const [
            ButtonSegment(value: _Fuel.benzin, label: Text('Benzinli / LPG')),
            ButtonSegment(value: _Fuel.dizel, label: Text('Dizel')),
          ],
          selected: {_fuel},
          onSelectionChanged: (s) => setState(() => _fuel = s.first),
        ),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(
            child: TextField(
              controller: _year,
              keyboardType: TextInputType.number,
              maxLength: 4,
              decoration: const InputDecoration(hintText: 'Model yılı', counterText: ''),
              onSubmitted: (_) => _check(),
            ),
          ),
          const SizedBox(width: 8),
          OutlinedButton(
            style: OutlinedButton.styleFrom(minimumSize: const Size(96, 54)),
            onPressed: _check,
            child: const Text('Sorgula'),
          ),
        ]),
        if (_result != null) ...[
          const SizedBox(height: 10),
          Text(_result!,
              style: TextStyle(color: _ok == true ? AppColors.accent : _ok == false ? AppColors.warn : AppColors.muted)),
        ],
      ]),
    );
  }
}
