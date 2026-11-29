import 'package:flutter/material.dart';

import '../services/api_client.dart';
import '../services/consent.dart';
import '../services/telemetry.dart';
import '../theme.dart';
import 'common.dart';

/// "Bu açıklama işine yaradı mı?" kutusu. Cevaplar yönetim panelinde görünür.
/// [kind]: code | photo | symptom
class FeedbackBar extends StatefulWidget {
  final String kind;
  final String? code;
  const FeedbackBar({super.key, required this.kind, this.code});

  @override
  State<FeedbackBar> createState() => _FeedbackBarState();
}

class _FeedbackBarState extends State<FeedbackBar> {
  bool _sent = false;
  bool _sending = false;

  Future<void> _send(bool helpful) async {
    String? comment;
    if (!helpful) {
      comment = await _askComment();
      if (comment == null) return; // vazgeçti
    }
    setState(() => _sending = true);
    try {
      await ApiClient.instance.sendFeedback(
        // Web'de istatistik çerezine izin yoksa cihaz kimliği oluşturulmaz.
        device: await Consent.instance.analyticsAllowed() ? await Telemetry.instance.deviceId() : 'web-anonim',
        kind: widget.kind,
        code: widget.code,
        helpful: helpful,
        comment: comment,
      );
      if (mounted) setState(() => _sent = true);
    } catch (e) {
      if (mounted) showSnack(context, e.toString());
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<String?> _askComment() {
    final ctrl = TextEditingController();
    return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Ne eksikti?'),
        content: TextField(
          controller: ctrl,
          maxLines: 4,
          maxLength: 500,
          decoration: const InputDecoration(
            hintText: 'Örn. Arıza başka bir parçadan çıktı, açıklama anlaşılır değildi…',
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c), child: const Text('Vazgeç')),
          TextButton(onPressed: () => Navigator.pop(c, ctrl.text.trim()), child: const Text('Gönder')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_sent) {
      return const Panel(
        color: AppColors.okBg,
        borderColor: AppColors.okBg,
        child: Text('Teşekkürler! Geri bildiriminiz teşhisleri iyileştirmemize yardımcı oluyor.',
            style: TextStyle(color: AppColors.ok)),
      );
    }
    return Panel(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(children: [
        const Expanded(
          child: Text('Bu açıklama işine yaradı mı?', style: TextStyle(fontWeight: FontWeight.w500)),
        ),
        IconButton(
          tooltip: 'Evet',
          onPressed: _sending ? null : () => _send(true),
          icon: const Icon(Icons.thumb_up_alt_outlined, color: AppColors.ok),
        ),
        IconButton(
          tooltip: 'Hayır',
          onPressed: _sending ? null : () => _send(false),
          icon: const Icon(Icons.thumb_down_alt_outlined, color: AppColors.muted),
        ),
      ]),
    );
  }
}
