import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api_client.dart';
import '../services/shop.dart';
import '../theme.dart';
import '../widgets/common.dart';

Color _statusColor(String s) => switch (s) {
      'paid' || 'preparing' || 'shipped' || 'delivered' => AppColors.accent,
      'cancelled' || 'payment_failed' => AppColors.danger,
      _ => AppColors.warn,
    };

Color _statusBg(String s) => switch (s) {
      'paid' || 'preparing' || 'shipped' || 'delivered' => AppColors.accentBg,
      'cancelled' || 'payment_failed' => AppColors.dangerBg,
      _ => AppColors.warnBg,
    };

class _StatusPill extends StatelessWidget {
  final String status;
  const _StatusPill(this.status);

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
        decoration: BoxDecoration(color: _statusBg(status), borderRadius: BorderRadius.circular(999)),
        child: Text(orderStatusLabels[status] ?? status,
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: _statusColor(status))),
      );
}

/// Bu cihazdan verilen siparişler (hesap gerekmez; numara + anahtar cihazda saklanır).
class OrdersScreen extends StatefulWidget {
  const OrdersScreen({super.key});

  @override
  State<OrdersScreen> createState() => _OrdersScreenState();
}

class _OrdersScreenState extends State<OrdersScreen> {
  late Future<List<Map<String, dynamic>>> _orders = _load();

  Future<List<Map<String, dynamic>>> _load() async {
    final saved = await OrderHistory.load();
    final out = <Map<String, dynamic>>[];
    for (final o in saved) {
      try {
        final r = await ApiClient.instance.orderStatus(o.id, o.token);
        out.add(r['order'] as Map<String, dynamic>);
      } on ApiException {
        // silinmiş veya ulaşılamayan sipariş: atla
      }
    }
    return out;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Siparişlerim')),
      body: SafeArea(
        child: FutureBuilder<List<Map<String, dynamic>>>(
          future: _orders,
          builder: (context, snap) {
            if (snap.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
            final list = snap.data ?? const [];
            if (list.isEmpty) return const Center(child: Text('Bu cihazdan verilmiş sipariş yok.'));
            return RefreshIndicator(
              onRefresh: () async => setState(() => _orders = _load()),
              child: ListView.separated(
                padding: const EdgeInsets.all(20),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 10),
                itemBuilder: (context, i) {
                  final o = list[i];
                  return Panel(
                    onTap: () => Navigator.push(
                      context,
                      MaterialPageRoute(builder: (_) => OrderDetailScreen(id: (o['id'] as num).toInt(), token: o['token'] as String)),
                    ),
                    child: Row(children: [
                      Expanded(
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text('Sipariş #${o['id']}', style: const TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 2),
                          Text(formatTl((o['totalKurus'] as num).toInt()), style: const TextStyle(color: AppColors.muted)),
                        ]),
                      ),
                      _StatusPill(o['status'] as String),
                    ]),
                  );
                },
              ),
            );
          },
        ),
      ),
    );
  }
}

class OrderDetailScreen extends StatefulWidget {
  final int id;
  final String token;
  final Map<String, dynamic>? transfer; // havale bilgisi (sipariş anında)
  final String? paymentUrl; // kartla ödeme sayfası (yarım kalırsa tekrar açmak için)
  const OrderDetailScreen({super.key, required this.id, required this.token, this.transfer, this.paymentUrl});

  @override
  State<OrderDetailScreen> createState() => _OrderDetailScreenState();
}

class _OrderDetailScreenState extends State<OrderDetailScreen> with WidgetsBindingObserver {
  Map<String, dynamic>? _order;
  Map<String, dynamic>? _transfer;
  String? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refresh();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  // Ödeme sayfasından uygulamaya dönülünce durumu yenile
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refresh();
  }

  Future<void> _refresh() async {
    try {
      final r = await ApiClient.instance.orderStatus(widget.id, widget.token);
      if (mounted) {
        setState(() {
          _order = r['order'] as Map<String, dynamic>;
          _transfer = (r['transfer'] as Map?)?.cast<String, dynamic>() ?? widget.transfer;
        });
      }
    } on ApiException catch (e) {
      if (mounted) setState(() => _error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final o = _order;
    return Scaffold(
      appBar: AppBar(title: Text('Sipariş #${widget.id}')),
      body: SafeArea(
        child: o == null
            ? Center(child: _error != null ? Text(_error!) : const CircularProgressIndicator())
            : RefreshIndicator(
                onRefresh: _refresh,
                child: ListView(padding: const EdgeInsets.all(20), children: [
                  Row(children: [
                    const Expanded(child: Text('Durum', style: TextStyle(color: AppColors.muted))),
                    _StatusPill(o['status'] as String),
                  ]),
                  const SizedBox(height: 14),
                  if (o['status'] == 'awaiting_payment' && o['paymentMethod'] == 'card' && widget.paymentUrl != null) ...[
                    Panel(
                      color: AppColors.warnBg,
                      borderColor: AppColors.warnBg,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const Text('Ödeme henüz tamamlanmadı.', style: TextStyle(fontWeight: FontWeight.w700)),
                        const SizedBox(height: 8),
                        FilledButton(
                          style: FilledButton.styleFrom(minimumSize: const Size(0, 44)),
                          onPressed: () => launchUrl(Uri.parse(widget.paymentUrl!), mode: LaunchMode.externalApplication),
                          child: const Text('Ödeme sayfasını aç'),
                        ),
                      ]),
                    ),
                    const SizedBox(height: 14),
                  ],
                  if (o['paymentMethod'] == 'transfer' && o['status'] == 'awaiting_payment' && _transfer != null) ...[
                    _TransferBox(_transfer!, (o['totalKurus'] as num).toInt()),
                    const SizedBox(height: 14),
                  ],
                  if (o['trackingNo'] != null && (o['trackingNo'] as String).isNotEmpty) ...[
                    Panel(
                      child: Row(children: [
                        const Icon(Icons.local_shipping_outlined),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Text('${o['cargoCompany'] ?? 'Kargo'} · ${o['trackingNo']}',
                              style: const TextStyle(fontWeight: FontWeight.w600)),
                        ),
                        IconButton(
                          tooltip: 'Kopyala',
                          icon: const Icon(Icons.copy),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: o['trackingNo'] as String));
                            showSnack(context, 'Takip numarası kopyalandı.');
                          },
                        ),
                      ]),
                    ),
                    const SizedBox(height: 14),
                  ],
                  Panel(
                    child: Column(children: [
                      for (final l in (o['items'] as List))
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 4),
                          child: Row(children: [
                            Expanded(child: Text('${l['qty']} × ${l['name']}')),
                            Text(formatTl((l['unitKurus'] as num).toInt() * (l['qty'] as num).toInt())),
                          ]),
                        ),
                      const Divider(height: 20),
                      _line('Kargo', formatTl((o['shippingKurus'] as num).toInt())),
                      _line('Toplam', formatTl((o['totalKurus'] as num).toInt()), bold: true),
                    ]),
                  ),
                ]),
              ),
      ),
    );
  }

  Widget _line(String a, String b, {bool bold = false}) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 3),
        child: Row(children: [
          Expanded(child: Text(a, style: TextStyle(fontWeight: bold ? FontWeight.w700 : null))),
          Text(b, style: TextStyle(fontWeight: bold ? FontWeight.w800 : FontWeight.w500)),
        ]),
      );
}

class _TransferBox extends StatelessWidget {
  final Map<String, dynamic> t;
  final int totalKurus;
  const _TransferBox(this.t, this.totalKurus);

  @override
  Widget build(BuildContext context) {
    Widget row(String label, String value, {bool copy = false}) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(children: [
            SizedBox(width: 90, child: Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 13))),
            Expanded(child: SelectableText(value, style: const TextStyle(fontWeight: FontWeight.w600))),
            if (copy)
              IconButton(
                tooltip: '$label kopyala',
                icon: const Icon(Icons.copy, size: 18),
                onPressed: () {
                  Clipboard.setData(ClipboardData(text: value));
                  showSnack(context, '$label kopyalandı.');
                },
              ),
          ]),
        );

    return Panel(
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Havale / EFT bilgileri', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        if ((t['name'] ?? '').toString().isNotEmpty) row('Banka', '${t['name']}'),
        if ((t['holder'] ?? '').toString().isNotEmpty) row('Alıcı', '${t['holder']}'),
        row('IBAN', '${t['iban']}', copy: true),
        row('Tutar', formatTl(totalKurus)),
        row('Açıklama', '${t['reference']}', copy: true),
        const SizedBox(height: 6),
        const Text('Açıklamaya sipariş kodunu yazmayı unutmayın. Ödeme hesabımıza geçince siparişiniz hazırlanır.',
            style: TextStyle(fontSize: 12, color: AppColors.muted)),
      ]),
    );
  }
}
