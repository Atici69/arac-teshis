import 'package:flutter/material.dart';

import '../obd/dtc_database.dart';
import '../obd/models.dart';
import '../services/api_client.dart';
import '../services/telemetry.dart';
import '../theme.dart';
import '../widgets/common.dart';
import '../widgets/feedback_bar.dart';
import 'services_screen.dart';

/// Tek bir arıza kodunun ayrıntısı. Kod yerel veritabanında yoksa yapay zekâdan açıklama istenir.
class FaultDetailScreen extends StatefulWidget {
  final String code;
  const FaultDetailScreen({super.key, required this.code});

  @override
  State<FaultDetailScreen> createState() => _FaultDetailScreenState();
}

class _FaultDetailScreenState extends State<FaultDetailScreen> {
  late DtcInfo info = lookupDtc(widget.code);
  bool _loading = false;
  String? _aiError;

  @override
  void initState() {
    super.initState();
    Telemetry.instance.track('code_lookup', code: widget.code);
    if (!isKnownDtc(widget.code)) _askAi();
  }

  Future<void> _askAi() async {
    setState(() => _loading = true);
    try {
      final ai = await ApiClient.instance.explainCode(widget.code);
      if (mounted) setState(() => info = ai);
    } catch (e) {
      if (mounted) setState(() => _aiError = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(info.code),
        actions: [Padding(padding: const EdgeInsets.only(right: 16), child: SeverityBadge(info.severity))],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          children: [
            Text(info.title, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w700, height: 1.2)),
            const SizedBox(height: 14),
            if (_loading)
              const Panel(
                child: Row(children: [
                  SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                  SizedBox(width: 12),
                  Text('Açıklama hazırlanıyor…'),
                ]),
              )
            else
              Panel(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  const Row(children: [
                    Icon(Icons.auto_awesome, size: 16, color: AppColors.accent),
                    SizedBox(width: 8),
                    Text('Sade anlatım',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.accent)),
                  ]),
                  const SizedBox(height: 8),
                  Text(info.explanation, style: const TextStyle(fontSize: 14, height: 1.5)),
                  if (_aiError != null) ...[
                    const SizedBox(height: 8),
                    Text(_aiError!, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
                  ],
                ]),
              ),
            const SizedBox(height: 12),
            Panel(
              color: severityBg(info.severity),
              borderColor: severityBg(info.severity),
              child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(Icons.warning_amber_rounded, color: severityColor(info.severity)),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text('Sürmeye devam edebilir miyim?',
                        style: TextStyle(fontWeight: FontWeight.w700, color: severityColor(info.severity))),
                    const SizedBox(height: 4),
                    Text(info.driveAdvice, style: const TextStyle(fontSize: 13, height: 1.45)),
                  ]),
                ),
              ]),
            ),
            if (info.possibleCauses.isNotEmpty) ...[
              const SizedBox(height: 18),
              const SectionLabel('Olası nedenler'),
              for (final c in info.possibleCauses)
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: AppColors.border))),
                  child: Row(children: [
                    const Icon(Icons.chevron_right, size: 18, color: AppColors.muted),
                    const SizedBox(width: 6),
                    Expanded(child: Text(c)),
                  ]),
                ),
            ],
            const SizedBox(height: 12),
            Text('Sistem: ${info.system}', style: const TextStyle(fontSize: 13, color: AppColors.muted)),
            const SizedBox(height: 12),
            const DisclaimerText(),
            const SizedBox(height: 16),
            FeedbackBar(kind: 'code', code: info.code),
            const SizedBox(height: 20),
            FilledButton.icon(
              icon: const Icon(Icons.place_outlined),
              label: const Text('Bu arızaya bakan servisler'),
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => ServicesScreen(category: info.serviceCategory, standalone: true, reason: info.code)),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
