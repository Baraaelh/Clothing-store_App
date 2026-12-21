import 'package:flutter/material.dart';

import '../../app/theme.dart';

/// بطاقة بيضاء بزوايا دائرية وظل ناعم (بدل الإطار).
class AppCard extends StatelessWidget {
  const AppCard({super.key, required this.child, this.padding = const EdgeInsets.all(14), this.onTap, this.color});

  final Widget child;
  final EdgeInsetsGeometry padding;
  final VoidCallback? onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(
        color: color ?? AppColors.surface,
        borderRadius: BorderRadius.circular(AppRadius.card),
        boxShadow: appShadow,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(AppRadius.card),
          onTap: onTap,
          child: Padding(padding: padding, child: child),
        ),
      ),
    );
  }
}

enum PillTone { success, warning, danger, neutral, accent }

/// شارة صغيرة ملونة (متوفر، قليل، نفد، بانتظار...).
class StatusPill extends StatelessWidget {
  const StatusPill(this.label, {super.key, this.tone = PillTone.neutral, this.icon});

  final String label;
  final PillTone tone;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final (bg, fg) = switch (tone) {
      PillTone.success => (const Color(0xFFE3F5EC), AppColors.success),
      PillTone.warning => (const Color(0xFFFFF0D9), AppColors.warning),
      PillTone.danger => (const Color(0xFFFCE5E2), AppColors.danger),
      PillTone.accent => (AppColors.accentSoft, AppColors.onAccent),
      PillTone.neutral => (const Color(0xFFF1EDE5), AppColors.muted),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(AppRadius.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[Icon(icon, size: 13, color: fg), const SizedBox(width: 4)],
          Text(
            label,
            style: TextStyle(color: fg, fontSize: 12, fontWeight: FontWeight.w600),
          ),
        ],
      ),
    );
  }
}

/// شارة الكمية المتاحة بلون حسب المستوى.
class StockPill extends StatelessWidget {
  const StockPill(this.available, {super.key, this.lowThreshold = 3});

  final int available;
  final int lowThreshold;

  @override
  Widget build(BuildContext context) {
    if (available <= 0) return const StatusPill('نفد', tone: PillTone.danger);
    if (available <= lowThreshold) return StatusPill('بقي $available', tone: PillTone.warning);
    return StatusPill('متوفر $available', tone: PillTone.success);
  }
}

/// حقل بحث مستدير.
class SearchField extends StatelessWidget {
  const SearchField({super.key, required this.hint, required this.onChanged});

  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: BoxDecoration(borderRadius: BorderRadius.circular(AppRadius.field), boxShadow: appShadow),
      child: TextField(
        onChanged: onChanged,
        decoration: InputDecoration(
          hintText: hint,
          prefixIcon: const Icon(Icons.search_rounded),
          enabledBorder: OutlineInputBorder(
            borderRadius: BorderRadius.circular(AppRadius.field),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }
}

/// حالة فارغة لطيفة: أيقونة في دائرة وعنوان ووصف.
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.icon, required this.title, this.message});

  final IconData icon;
  final String title;
  final String? message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 84,
              height: 84,
              decoration: const BoxDecoration(color: AppColors.accentSoft, shape: BoxShape.circle),
              child: Icon(icon, size: 38, color: AppColors.brand),
            ),
            const SizedBox(height: 16),
            Text(title, style: Theme.of(context).textTheme.titleMedium, textAlign: TextAlign.center),
            if (message != null) ...[
              const SizedBox(height: 6),
              Text(
                message!,
                style: const TextStyle(color: AppColors.muted),
                textAlign: TextAlign.center,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// مربع إحصائية (رقم كبير وعنوان صغير).
class StatTile extends StatelessWidget {
  const StatTile({
    super.key,
    required this.label,
    required this.value,
    required this.icon,
    this.tone = PillTone.accent,
  });

  final String label;
  final String value;
  final IconData icon;
  final PillTone tone;

  @override
  Widget build(BuildContext context) {
    final color = switch (tone) {
      PillTone.success => AppColors.success,
      PillTone.warning => AppColors.warning,
      PillTone.danger => AppColors.danger,
      PillTone.accent => AppColors.brand,
      PillTone.neutral => AppColors.muted,
    };
    return AppCard(
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: color),
          const SizedBox(height: 8),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Text(value, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
          ),
          Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
        ],
      ),
    );
  }
}

/// حرف أول من الاسم داخل مربع مستدير ملوّن (بديل صورة المنتج).
class InitialAvatar extends StatelessWidget {
  const InitialAvatar(this.text, {super.key, this.size = 44, this.color});

  final String text;
  final double size;
  final Color? color;

  static const _palette = [
    Color(0xFFFFF3CC),
    Color(0xFFE6F0FF),
    Color(0xFFFDE7EF),
    Color(0xFFE5F6EE),
    Color(0xFFF1E8FF),
    Color(0xFFFFEBDD),
  ];

  @override
  Widget build(BuildContext context) {
    final bg = color ?? _palette[text.hashCode.abs() % _palette.length];
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(size * 0.32)),
      child: Text(
        text.isEmpty ? '?' : text.characters.first,
        style: TextStyle(fontSize: size * 0.42, fontWeight: FontWeight.w700, color: AppColors.ink),
      ),
    );
  }
}

/// صورة المنتج من السيرفر (مصغرة)، وإن لم توجد أو تعذر تحميلها: الحرف الأول.
class ProductThumb extends StatelessWidget {
  const ProductThumb(this.name, {super.key, this.imageUrl, this.size = 44});

  final String name;
  final String? imageUrl;
  final double size;

  /// أصل السيرفر لإكمال الروابط النسبية (يُضبط عند التشغيل).
  static String origin = '';

  static String? resolve(String? url) {
    if (url == null || url.isEmpty) return null;
    if (url.startsWith('http://') || url.startsWith('https://')) return url;
    return '$origin${url.startsWith('/') ? '' : '/'}$url';
  }

  @override
  Widget build(BuildContext context) {
    final url = resolve(imageUrl);
    final fallback = InitialAvatar(name, size: size);
    if (url == null) return fallback;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.32),
      child: Image.network(
        url,
        width: size,
        height: size,
        fit: BoxFit.cover,
        cacheWidth: (size * dpr).round(),
        errorBuilder: (_, _, _) => fallback,
        loadingBuilder: (_, child, progress) => progress == null ? child : fallback,
      ),
    );
  }
}
