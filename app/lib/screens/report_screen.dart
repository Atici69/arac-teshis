import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../obd/models.dart';
import '../services/api_client.dart';
import '../services/garage.dart';
import '../theme.dart';
import '../widgets/common.dart';

/// Aracın karnesinden paylaşılabilir rapor linki oluşturur
/// (ikinci el ilanı için ya da usta modunda müşteriye göndermek için).
class ReportScreen extends StatefulWidget {
  final Vehicle vehicle;
  const ReportScreen({super.key, required this.vehicle});

  @override
  State<ReportScreen> createState() => _ReportScreenState();
}

class _ReportScreenState extends State<ReportScreen> {
  final g = Garage.instance;
  late final List<HistoryEntry> _all = g.historyOf(widget.vehicle.id);
  late final Set<String> _picked = _all.take(20).map((h) => h.id).toSet();
  bool _plate = true;
  bool _busy = false;
  String? _url;

  String _level(HistoryEntry h) => switch (h.severity) {
        Severity.urgent => 'urgent',
        Severity.watch => 'watch',
        Severity.info => 'info',
        null => 'ok',
      };

  Future<void> _create() async {
    setState(() => _busy = true);
    final v = widget.vehicle;
    try {
      final url = await ApiClient.instance.createReport({
        'vehicle': {
          'name': v.title,
          'year': v.year,
          'fuel': v.fuel.label,
          'km': v.km,
          'ecuKm': v.ecuKm,
          'plate': _plate ? v.plate : '',
        },
        'by': g.mode == AppMode.usta ? g.workshopName : null,
        'entries': [
          for (final h in _all.where((h) => _picked.contains(h.id)))
            {'at': h.at.toIso8601String(), 'title': h.title, 'detail': h.detail, 'km': h.km, 'level': _level(h)}
        ],
      });
      if (mounted) setState(() => _url = url);
    } catch (e) {
      if (mounted) showSnack(context, e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _whatsapp() async {
    final v = widget.vehicle;
    final text = g.mode == AppMode.usta
        ? 'Merhaba${v.ownerName == null ? '' : ' ${v.ownerName}'}, aracınızın teşhis raporu: $_url'
        : '${v.title} araç sağlık raporu (Göstergem): $_url';
    final ok = await launchUrl(Uri.parse('https://wa.me/${_digits(v.ownerPhone)}?text=${Uri.encodeComponent(text)}'),
        mode: LaunchMode.externalApplication);
    if (!ok && mounted) showSnack(context, 'WhatsApp açılamadı.');
  }

  String _digits(String? phone) {
    if (g.mode != AppMode.usta || phone == null) return '';
    var d = phone.replaceAll(RegExp(r'\D'), '');
    if (d.startsWith('0')) d = '9$d';
    if (d.length == 10) d = '90$d';
    return d;
  }

  @override
  Widget build(BuildContext context) {
    final usta = g.mode == AppMode.usta;
    return Scaffold(
      appBar: AppBar(title: Text(usta ? 'Müşteriye rapor' : 'İlan raporu')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
          children: [
            Text(
              usta
                  ? 'Seçtiğin kayıtlar${g.workshopName.isEmpty ? '' : ' "${g.workshopName}" adıyla'} bir web sayfasına dönüşür; linki müşterine gönderirsin.'
                  : 'Seçtiğin kayıtlar bir web sayfasına dönüşür. Linki sahibinden/arabam ilanına ekle; alıcı aracın karnesini görsün. Link 6 ay geçerlidir.',
              style: const TextStyle(fontSize: 13, height: 1.5, color: AppColors.muted),
            ),
            if (usta && g.workshopName.isEmpty) ...[
              const SizedBox(height: 8),
              const Text('İpucu: Servis adını Profil › Usta modu bölümünden ekleyebilirsin.',
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
            ],
            const SizedBox(height: 16),
            if (_url == null) ...[
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                value: _plate,
                activeColor: AppColors.navy,
                onChanged: (v) => setState(() => _plate = v),
                title: const Text('Plakayı göster', style: TextStyle(fontSize: 14)),
                subtitle: const Text('Sayfada ortası gizlenmiş olarak görünür (34 *** 23).', style: TextStyle(fontSize: 12)),
              ),
              const SectionLabel('Rapora girecek kayıtlar'),
              if (_all.isEmpty)
                const Panel(
                  child: Text('Henüz kayıt yok. Önce bir tarama ya da kontrol yap.',
                      style: TextStyle(fontSize: 13, color: AppColors.muted)),
                )
              else
                Panel(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Column(children: [
                    for (final h in _all.take(40))
                      CheckboxListTile(
                        dense: true,
                        value: _picked.contains(h.id),
                        activeColor: AppColors.navy,
                        controlAffinity: ListTileControlAffinity.leading,
                        onChanged: (v) => setState(() => v == true ? _picked.add(h.id) : _picked.remove(h.id)),
                        title: Text(h.title, style: const TextStyle(fontSize: 13)),
                        subtitle: Text(trDate(h.at), style: const TextStyle(fontSize: 11)),
                      ),
                  ]),
                ),
              const SizedBox(height: 10),
              const Text(
                'Dürüst ol: Arızalı kayıtları çıkarmak yasal sorumluluğunu kaldırmaz. Alıcıya ayrıca ekspertiz önermek güven verir.',
                style: TextStyle(fontSize: 12, height: 1.45, color: AppColors.muted),
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: _busy || _picked.isEmpty ? null : _create,
                child: _busy
                    ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                    : const Text('Rapor linki oluştur'),
              ),
            ] else ...[
              Panel(
                color: AppColors.okBg,
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Text('Rapor hazır', style: TextStyle(fontWeight: FontWeight.w600, color: AppColors.ok)),
                  const SizedBox(height: 6),
                  SelectableText(_url!, style: const TextStyle(fontSize: 13)),
                  if (AppConfig.demoMode) ...[
                    const SizedBox(height: 6),
                    const Text('Deneme modu: link şimdilik örnek raporu açar. Sunucu kurulunca senin kayıtlarınla oluşur.',
                        style: TextStyle(fontSize: 12, color: AppColors.warn)),
                  ],
                ]),
              ),
              const SizedBox(height: 14),
              Row(children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.copy_rounded, size: 18),
                    label: const Text('Kopyala'),
                    onPressed: () async {
                      await Clipboard.setData(ClipboardData(text: _url!));
                      if (context.mounted) showSnack(context, 'Link kopyalandı.');
                    },
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(icon: const Icon(Icons.send_rounded, size: 18), label: const Text('WhatsApp'), onPressed: _whatsapp),
                ),
              ]),
            ],
          ],
        ),
      ),
    );
  }
}
