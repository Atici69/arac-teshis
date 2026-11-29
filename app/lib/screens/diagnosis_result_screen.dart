import 'package:flutter/material.dart';

import '../obd/models.dart';
import '../services/api_client.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/feedback_bar.dart';
import 'services_screen.dart';
import 'shop_screen.dart';

/// Fotoğraf veya belirti analizinin sonucu.
class DiagnosisResultScreen extends StatelessWidget {
  final DiagnosisResult result;
  final bool fromPhoto;
  const DiagnosisResultScreen({super.key, required this.result, this.fromPhoto = false});

  @override
  Widget build(BuildContext context) {
    final findings = result.findings;
    final anyUrgent = findings.any((f) => f.severity == Severity.urgent);
    final title = fromPhoto
        ? (findings.isEmpty ? 'Lamba tanınamadı' : '${findings.length} lamba tanındı')
        : 'Ön teşhis';

    return Scaffold(
      appBar: AppBar(title: Text(title)),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            if (result.summary.isNotEmpty) ...[
              Text(result.summary, style: const TextStyle(fontSize: 15, height: 1.5)),
              const SizedBox(height: 14),
            ],
            if (fromPhoto && findings.isEmpty)
              const Panel(
                child: Text(
                  'Fotoğrafta yanan bir uyarı lambası göremedik. Kontak açıkken, panelin tamamı net görünecek şekilde tekrar çekin.',
                  style: TextStyle(height: 1.45),
                ),
              ),
            for (final f in findings)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Panel(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                          color: severityBg(f.severity), borderRadius: BorderRadius.circular(14)),
                      child: Icon(Icons.warning_amber_rounded, color: severityColor(f.severity)),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        Wrap(spacing: 8, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
                          Text(f.name, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
                          SeverityBadge(f.severity,
                              text: fromPhoto ? '${f.color.toUpperCase()} · ${f.severity.label}' : null),
                        ]),
                        const SizedBox(height: 6),
                        Text(f.meaning, style: const TextStyle(fontSize: 13, height: 1.45)),
                        if (f.advice.isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Text(f.advice,
                              style: TextStyle(
                                  fontSize: 13, height: 1.45, color: severityColor(f.severity))),
                        ],
                      ]),
                    ),
                  ]),
                ),
              ),
            const SizedBox(height: 6),
            Panel(
              color: AppColors.infoBg,
              borderColor: const Color(0xFFC9D7EE),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text('Kesin arızayı öğrenmek ister misin?',
                    style: TextStyle(fontWeight: FontWeight.w700, color: AppColors.info)),
                const SizedBox(height: 6),
                const Text(
                  'Lamba yalnızca "bir sorun var" der. Adaptör takarsan arıza kodunu okuyup nedenini gösteririz.',
                  style: TextStyle(fontSize: 13, height: 1.45),
                ),
                const SizedBox(height: 10),
                FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: AppColors.info,
                    foregroundColor: Colors.white,
                    minimumSize: const Size(0, 44),
                  ),
                  onPressed: () =>
                      Navigator.push(context, MaterialPageRoute(builder: (_) => const ShopScreen())),
                  child: const Text('Adaptörü incele'),
                ),
              ]),
            ),
            const SizedBox(height: 12),
            DisclaimerText(anyUrgent
                ? 'Bu bir ön bilgidir. Kırmızı lamba yanıyorsa sürüşü sürdürmeyin.'
                : 'Bu bir ön bilgidir. Kesin sonuç için servis kontrolü gerekir.'),
            const SizedBox(height: 16),
            FeedbackBar(kind: fromPhoto ? 'photo' : 'symptom'),
            const SizedBox(height: 20),
            FilledButton.icon(
              icon: const Icon(Icons.place_outlined),
              label: const Text('En yakın servisi bul'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => ServicesScreen(category: result.serviceCategory, standalone: true)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
