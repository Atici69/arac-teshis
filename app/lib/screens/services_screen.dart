import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/api_client.dart';
import '../services/telemetry.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Servis kategorileri (backend'de arama kelimesine çevrilir).
const serviceCategories = {
  'genel': 'Tüm servisler',
  'motor': 'Motor',
  'dpf': 'DPF / dizel',
  'dizel': 'Dizel',
  'turbo': 'Turbo',
  'elektrik': 'Oto elektrik',
  'sanziman': 'Şanzıman',
  'sogutma': 'Radyatör / soğutma',
  'egzoz': 'Egzoz',
  'yakit': 'Enjektör / yakıt',
};

class ServicesScreen extends StatefulWidget {
  final String category;
  final bool standalone; // ayrı sayfa olarak mı açıldı (geri butonu için)
  final String? reason; // örn. "P2002"
  /// Listenin üstünde gösterilecek içerik (Servisler sekmesindeki kartlar).
  final Widget? header;
  const ServicesScreen({super.key, this.category = 'genel', this.standalone = false, this.reason, this.header});

  @override
  State<ServicesScreen> createState() => _ServicesScreenState();
}

class _ServicesScreenState extends State<ServicesScreen> {
  late String _category = serviceCategories.containsKey(widget.category) ? widget.category : 'genel';
  // Telefon / açık-kapalı bilgisi: dokunulunca bir kez çekilir, burada saklanır.
  final Map<String, ServiceDetails> _details = {};
  final Set<String> _detailsLoading = {};
  bool _loading = false;
  String? _error;
  List<ServicePlace> _places = const [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final pos = await _position();
      final places = await ApiClient.instance.nearbyServices(pos.latitude, pos.longitude, category: _category);
      Telemetry.instance.track('service_search', category: _category);
      if (mounted) setState(() => _places = places);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<Position> _position() async {
    if (!await Geolocator.isLocationServiceEnabled()) {
      throw ApiException('Konum servisi kapalı. Yakındaki servisleri bulmak için konumu açın.');
    }
    var perm = await Geolocator.checkPermission();
    if (perm == LocationPermission.denied) perm = await Geolocator.requestPermission();
    if (perm == LocationPermission.denied || perm == LocationPermission.deniedForever) {
      throw ApiException('Konum izni verilmedi. Ayarlardan izin verebilirsiniz.');
    }
    return Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(accuracy: LocationAccuracy.medium),
    );
  }

  Future<void> _open(Uri uri) async {
    if (!await launchUrl(uri, mode: LaunchMode.externalApplication) && mounted) {
      showSnack(context, 'Açılamadı.');
    }
  }

  /// "0212 555 11 22" → "902125551122" (WhatsApp için uluslararası biçim)
  static String _waNumber(String phone) {
    var d = phone.replaceAll(RegExp(r'\D'), '');
    if (d.startsWith('00')) d = d.substring(2);
    if (d.startsWith('0')) d = '90${d.substring(1)}';
    if (d.length == 10) d = '90$d';
    return d;
  }

  @override
  Widget build(BuildContext context) {
    final list = _places;
    final body = RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        children: [
          if (widget.header != null) widget.header!,
          if (!widget.standalone && widget.header == null)
            const Text('Yakın servisler', style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600)),
          if (widget.reason != null) ...[
            const SizedBox(height: 4),
            Text('${widget.reason} için uygun servisler önce',
                style: const TextStyle(fontSize: 13, color: AppColors.muted)),
          ],
          const SizedBox(height: 14),
          SizedBox(
            height: 40,
            child: ListView(scrollDirection: Axis.horizontal, children: [
              for (final e in serviceCategories.entries) ...[
                ChoiceChip(
                  label: Text(e.value),
                  selected: _category == e.key,
                  onSelected: (_) {
                    setState(() => _category = e.key);
                    _load();
                  },
                ),
                const SizedBox(width: 8),
              ],
            ]),
          ),
          const SizedBox(height: 16),
          if (_loading)
            const Padding(padding: EdgeInsets.all(32), child: Center(child: CircularProgressIndicator()))
          else if (_error != null)
            Panel(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(_error!),
                const SizedBox(height: 10),
                OutlinedButton(onPressed: _load, child: const Text('Tekrar dene')),
              ]),
            )
          else if (list.isEmpty)
            const Panel(child: Text('Bu çevrede uygun servis bulunamadı.'))
          else
            for (var i = 0; i < list.length; i++) _placeTile(list[i], recommended: i == 0),
        ],
      ),
    );

    if (!widget.standalone) return body;
    return Scaffold(appBar: AppBar(title: const Text('Yakın servisler')), body: SafeArea(child: body));
  }

  /// Servisin ayrıntısını önbellekten ya da backend'den getirir; hata olursa null.
  Future<ServiceDetails?> _loadDetails(ServicePlace p) async {
    final cached = _details[p.id];
    if (cached != null) return cached;
    // Anlaşmalı servislerin telefonu listeyle birlikte gelir; ayrıca sormaya gerek yok.
    if (p.phone != null && p.phone!.isNotEmpty) return ServiceDetails(phone: p.phone);
    if (p.id.isEmpty || _detailsLoading.contains(p.id)) return null;
    setState(() => _detailsLoading.add(p.id));
    try {
      final fetched = await ApiClient.instance.serviceDetails(p.id);
      if (mounted) setState(() => _details[p.id] = fetched);
      return fetched;
    } catch (e) {
      if (mounted) showSnack(context, e.toString());
      return null;
    } finally {
      if (mounted) setState(() => _detailsLoading.remove(p.id));
    }
  }

  /// Telefon numarasını (gerekirse) getirip [action]'ı çalıştırır.
  Future<void> _withPhone(ServicePlace p, void Function(String phone) action) async {
    final details = await _loadDetails(p);
    if (details == null || !mounted) return;
    final phone = details.phone;
    if (phone == null || phone.isEmpty) {
      showSnack(context, 'Bu servisin telefonu kayıtlı değil. Yol tarifini kullanabilirsiniz.');
      return;
    }
    Telemetry.instance.track('service_contact', category: _category);
    action(phone);
  }

  Widget _placeTile(ServicePlace p, {required bool recommended}) {
    final d = _details[p.id];
    final loading = _detailsLoading.contains(p.id);
    final status = [
      '${p.distanceKm.toStringAsFixed(1).replaceAll('.', ',')} km',
      if (d?.openNow == true) 'Açık',
      if (d?.openNow == false) 'Kapalı',
      if (d?.rating != null) '★ ${d!.rating!.toStringAsFixed(1)}',
    ].join(' · ');
    final route = p.mapsUrl != null
        ? Uri.parse(p.mapsUrl!)
        : Uri.parse('https://www.google.com/maps/dir/?api=1&destination=${p.lat},${p.lng}');

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Panel(
        borderColor: recommended ? AppColors.ok : null,
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                const SizedBox(height: 3),
                Text(status, style: const TextStyle(fontSize: 13, color: AppColors.muted)),
                if (p.address.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(p.address, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                ],
              ]),
            ),
            if (p.featured || recommended)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(color: AppColors.okBg, borderRadius: BorderRadius.circular(999)),
                child: Text(p.featured ? 'ÖNERİLEN' : 'EN YAKIN',
                    style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppColors.ok)),
              ),
          ]),
          const SizedBox(height: 12),
          Row(children: [
            Expanded(
              child: FilledButton(
                style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                onPressed: loading
                    ? null
                    : () => _withPhone(p, (phone) => _open(Uri(scheme: 'tel', path: phone.replaceAll(' ', '')))),
                child: loading
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Text('Ara'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                onPressed: loading
                    ? null
                    : () => _withPhone(p, (phone) => _open(Uri.parse('https://wa.me/${_waNumber(phone)}'))),
                child: const Text('WhatsApp'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton(
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(44)),
                onPressed: () => _open(route),
                child: const Text('Yol tarifi'),
              ),
            ),
          ]),
        ]),
      ),
    );
  }
}
