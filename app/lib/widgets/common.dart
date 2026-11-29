import 'package:flutter/material.dart';

import '../obd/models.dart';
import '../theme.dart';

Color severityColor(Severity s) => switch (s) {
      Severity.urgent => AppColors.danger,
      Severity.watch => AppColors.warn,
      Severity.info => AppColors.info,
    };

Color severityBg(Severity s) => switch (s) {
      Severity.urgent => AppColors.dangerBg,
      Severity.watch => AppColors.warnBg,
      Severity.info => AppColors.infoBg,
    };

class SeverityBadge extends StatelessWidget {
  final Severity severity;
  final String? text;
  const SeverityBadge(this.severity, {super.key, this.text});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: severityBg(severity), borderRadius: BorderRadius.circular(999)),
      child: Text(
        text ?? severity.label,
        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: severityColor(severity)),
      ),
    );
  }
}

class SectionLabel extends StatelessWidget {
  final String text;
  const SectionLabel(this.text, {super.key});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 4, bottom: 8),
        child: Text(
          text.toUpperCase(),
          style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w500, color: AppColors.muted, letterSpacing: 0.5),
        ),
      );
}

/// Kenarlıklı yüzey kutusu.
class Panel extends StatelessWidget {
  final Widget child;
  final EdgeInsets padding;
  final Color? color;
  final Color? borderColor;
  final VoidCallback? onTap;
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(16),
    this.color,
    this.borderColor,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: color ?? AppColors.surface,
        borderRadius: BorderRadius.circular(22),
        border: borderColor == null ? null : Border.all(color: borderColor!),
        // Renkli (uyarı vb.) kutularda gölge yok; beyaz kartlarda yumuşak gölge.
        boxShadow: color == null ? softShadow() : null,
      ),
      child: child,
    );
    if (onTap == null) return box;
    return Material(
      color: Colors.transparent,
      child: InkWell(borderRadius: BorderRadius.circular(22), onTap: onTap, child: box),
    );
  }
}

class StatTile extends StatelessWidget {
  final String label;
  final String value;
  final Color? valueColor;
  final double? progress; // 0..1
  const StatTile({super.key, required this.label, required this.value, this.valueColor, this.progress});

  @override
  Widget build(BuildContext context) {
    return Panel(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: const TextStyle(fontSize: 12, color: AppColors.muted)),
          const SizedBox(height: 4),
          Text(value,
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w600, color: valueColor ?? AppColors.text)),
          if (progress != null) ...[
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(3),
              child: LinearProgressIndicator(
                value: progress!.clamp(0, 1),
                minHeight: 6,
                backgroundColor: AppColors.border,
                color: valueColor ?? AppColors.info,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// "Bu bir ön teşhistir" uyarısı.
class DisclaimerText extends StatelessWidget {
  final String text;
  // Dart'ta isteğe bağlı konumsal ve adlandırılmış parametreler birlikte olamaz; key bu yüzden yok.
  const DisclaimerText([this.text = 'Bu bir ön teşhistir. Kesin sonuç için servis kontrolü gerekir.']);

  @override
  Widget build(BuildContext context) =>
      Text(text, style: const TextStyle(fontSize: 12, height: 1.4, color: AppColors.muted));
}

void showSnack(BuildContext context, String message) {
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(message)));
}
