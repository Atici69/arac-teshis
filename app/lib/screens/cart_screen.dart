import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../services/api_client.dart';
import '../services/shop.dart';
import '../services/telemetry.dart';
import '../theme.dart';
import '../widgets/common.dart';
import 'orders_screen.dart';
import 'shop_screen.dart';

/// Sepet + teslimat bilgileri + ödeme yöntemi + sözleşme onayı.
/// Kart bilgisi uygulamada alınmaz; ödeme iyzico'nun güvenli sayfasında yapılır.
class CartScreen extends StatefulWidget {
  const CartScreen({super.key});

  @override
  State<CartScreen> createState() => _CartScreenState();
}

class _CartScreenState extends State<CartScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _phone = TextEditingController();
  final _email = TextEditingController();
  final _city = TextEditingController();
  final _district = TextEditingController();
  final _address = TextEditingController();

  ShopCatalog? _catalog;
  String _method = 'card';
  bool _consent = false;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    ShopService.catalog().then((c) {
      if (!mounted) return;
      setState(() {
        _catalog = c;
        if (!c.cardEnabled && c.transferEnabled) _method = 'transfer';
      });
    }).catchError((_) {});
  }

  @override
  void dispose() {
    for (final c in [_name, _phone, _email, _city, _district, _address]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    if (!_form.currentState!.validate()) return;
    if (!_consent) {
      setState(() => _error = 'Devam etmek için ön bilgilendirme formu ve mesafeli satış sözleşmesini onaylayın.');
      return;
    }
    setState(() => _busy = true);
    try {
      final res = await ApiClient.instance.placeOrder({
        'items': Cart.instance.toRequest(),
        'paymentMethod': _method,
        'consent': true,
        'device': await Telemetry.instance.deviceId(),
        'customer': {
          'name': _name.text,
          'phone': _phone.text,
          'email': _email.text,
          'city': _city.text,
          'district': _district.text,
          'address': _address.text,
        },
      });
      final order = res['order'] as Map<String, dynamic>;
      final id = (order['id'] as num).toInt();
      final token = order['token'] as String;
      await OrderHistory.add(id, token);
      Cart.instance.clear();
      Telemetry.instance.track('order_placed');

      final payUrl = res['paymentUrl'] as String?;
      if (payUrl != null) {
        await launchUrl(Uri.parse(payUrl), mode: LaunchMode.externalApplication);
      }
      if (!mounted) return;
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(
          builder: (_) => OrderDetailScreen(
            id: id,
            token: token,
            transfer: (res['transfer'] as Map?)?.cast<String, dynamic>(),
            paymentUrl: payUrl,
          ),
        ),
      );
    } on ApiException catch (e) {
      setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String? _required(String? v, String msg) => (v == null || v.trim().isEmpty) ? msg : null;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Sepet')),
      body: SafeArea(
        child: ListenableBuilder(
          listenable: Cart.instance,
          builder: (context, _) {
            final cart = Cart.instance;
            if (cart.isEmpty) {
              return Center(
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  const Text('Sepetiniz boş.'),
                  const SizedBox(height: 12),
                  OutlinedButton(onPressed: () => Navigator.pop(context), child: const Text('Mağazaya dön')),
                ]),
              );
            }
            final sub = cart.subtotalKurus;
            final ship = _catalog?.shippingFor(sub) ?? 0;
            final cardOk = _catalog?.cardEnabled ?? true;
            final transferOk = _catalog?.transferEnabled ?? false;

            return Form(
              key: _form,
              child: ListView(
                padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
                children: [
                  Panel(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                    child: Column(children: [
                      for (final l in cart.lines)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 8),
                          child: Row(children: [
                            Expanded(
                              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                                Text(l.product.name, style: const TextStyle(fontWeight: FontWeight.w600)),
                                Text(formatTl(l.product.priceKurus),
                                    style: const TextStyle(fontSize: 13, color: AppColors.muted)),
                              ]),
                            ),
                            QtyStepper(
                              qty: l.qty,
                              onMinus: () => cart.setQty(l.product, l.qty - 1),
                              onPlus: l.qty < l.product.stock ? () => cart.setQty(l.product, l.qty + 1) : null,
                            ),
                          ]),
                        ),
                    ]),
                  ),
                  const SizedBox(height: 12),
                  Panel(
                    child: Column(children: [
                      _row('Ürünler', formatTl(sub)),
                      _row('Kargo', _catalog == null ? '…' : (ship == 0 ? 'Bedava' : formatTl(ship))),
                      const Divider(height: 20),
                      _row('Toplam (KDV dahil)', formatTl(sub + ship), bold: true),
                    ]),
                  ),
                  const SizedBox(height: 20),
                  const SectionLabel('Teslimat bilgileri'),
                  _field(_name, 'Ad soyad', autofill: AutofillHints.name,
                      validator: (v) => (v ?? '').trim().split(RegExp(r'\s+')).length < 2 ? 'Ad ve soyadınızı yazın' : null),
                  _field(_phone, 'Cep telefonu', type: TextInputType.phone, autofill: AutofillHints.telephoneNumber,
                      validator: (v) => (v ?? '').replaceAll(RegExp(r'\D'), '').length < 10 ? 'Geçerli bir numara yazın' : null),
                  _field(_email, 'E-posta (fatura için)', type: TextInputType.emailAddress, autofill: AutofillHints.email,
                      validator: (v) => RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch((v ?? '').trim()) ? null : 'Geçerli bir e-posta yazın'),
                  Row(children: [
                    Expanded(child: _field(_city, 'İl', validator: (v) => _required(v, 'İl yazın'))),
                    const SizedBox(width: 10),
                    Expanded(child: _field(_district, 'İlçe')),
                  ]),
                  _field(_address, 'Açık adres', lines: 3, autofill: AutofillHints.fullStreetAddress,
                      validator: (v) => (v ?? '').trim().length < 10 ? 'Adresi eksiksiz yazın' : null),
                  const SizedBox(height: 12),
                  const SectionLabel('Ödeme'),
                  RadioGroup<String>(
                    groupValue: _method,
                    onChanged: (v) => setState(() => _method = v ?? _method),
                    child: Column(children: [
                      if (cardOk)
                        const RadioListTile<String>(
                          value: 'card',
                          title: Text('Kredi veya banka kartı'),
                          subtitle: Text('iyzico güvenli ödeme sayfasında, taksit seçenekleriyle'),
                        ),
                      if (transferOk)
                        const RadioListTile<String>(
                          value: 'transfer',
                          title: Text('Havale / EFT'),
                          subtitle: Text('Sipariş sonrası IBAN gösterilir'),
                        ),
                    ]),
                  ),
                  if (!cardOk && !transferOk)
                    const Text('Ödeme henüz açık değil.', style: TextStyle(color: AppColors.danger)),
                  const SizedBox(height: 8),
                  CheckboxListTile(
                    value: _consent,
                    onChanged: (v) => setState(() => _consent = v ?? false),
                    controlAffinity: ListTileControlAffinity.leading,
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Ön bilgilendirme formunu ve mesafeli satış sözleşmesini okudum, onaylıyorum.',
                        style: TextStyle(fontSize: 13)),
                  ),
                  if (AppConfig.salesTermsUrl.isNotEmpty)
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton(
                        onPressed: () => launchUrl(Uri.parse(AppConfig.salesTermsUrl)),
                        child: const Text('Sözleşmeleri oku'),
                      ),
                    ),
                  if (_error != null) ...[
                    const SizedBox(height: 8),
                    Panel(
                      color: AppColors.dangerBg,
                      borderColor: AppColors.dangerBg,
                      child: Text(_error!, style: const TextStyle(color: AppColors.danger)),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: _busy || (!cardOk && !transferOk) ? null : _submit,
                    child: _busy
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                        : Text(_method == 'card' ? 'Güvenli öde · ${formatTl(sub + ship)}' : 'Siparişi tamamla'),
                  ),
                  const SizedBox(height: 10),
                  const Text('Kart bilgilerin Göstergem\'e gelmez; ödeme sayfası iyzico tarafından açılır.',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 12, color: AppColors.muted)),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _row(String a, String b, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(a, style: TextStyle(color: bold ? AppColors.text : AppColors.muted, fontWeight: bold ? FontWeight.w700 : null))),
          Text(b, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w600, fontSize: bold ? 17 : 14)),
        ]),
      );

  Widget _field(TextEditingController c, String label,
          {TextInputType? type, int lines = 1, String? autofill, String? Function(String?)? validator}) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: TextFormField(
          controller: c,
          keyboardType: lines > 1 ? TextInputType.multiline : type,
          maxLines: lines,
          autofillHints: autofill == null ? null : [autofill],
          validator: validator,
          decoration: InputDecoration(labelText: label),
        ),
      );
}
