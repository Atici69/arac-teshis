import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/consent.dart';
import '../theme.dart';

/// Fotoğraf / belirti teşhisinden önce yurt dışı aktarım rızasını kontrol eder.
/// Rıza yoksa sorar; verilirse true döner.
Future<bool> ensureAiConsent(BuildContext context) async {
  if (await Consent.instance.aiConsent() == true) return true;
  if (!context.mounted) return false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      backgroundColor: AppColors.surface,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      title: const Text('Yapay zekâ teşhisi', style: TextStyle(fontWeight: FontWeight.w500)),
      content: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text(
          'Fotoğrafın veya yazdığın belirtiler, teşhis üretilmesi için yurt dışındaki yapay zekâ hizmet '
          'sağlayıcısına (Anthropic, ABD) gönderilir. Saklanmaz ve model eğitiminde kullanılmaz. '
          'Adın, telefonun ve konumun gönderilmez.',
          style: TextStyle(fontSize: 14, height: 1.5),
        ),
        const SizedBox(height: 10),
        GestureDetector(
          onTap: () => launchUrl(Consent.legalUrl('acik-riza'), mode: LaunchMode.externalApplication),
          child: const Text('Açık Rıza Metni', style: TextStyle(fontSize: 13, decoration: TextDecoration.underline)),
        ),
      ]),
      actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
      actions: [
        Row(children: [
          Expanded(
            child: OutlinedButton(onPressed: () => Navigator.pop(context, false), child: const Text('Vazgeç')),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Kabul ediyorum')),
          ),
        ]),
      ],
    ),
  );
  if (ok == true) await Consent.instance.setAiConsent(true);
  return ok == true;
}
