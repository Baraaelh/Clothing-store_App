import 'package:flutter/material.dart';

import '../../../../app/theme.dart';
import '../../../../core/utils/money.dart';
import '../../../../core/widgets/color_dot.dart';
import '../../../../core/widgets/ui.dart';
import '../../domain/entities/catalog_item.dart';

/// بطاقة صنف في شبكة البيع: الضغط يضيفه للسلة.
class CatalogTile extends StatelessWidget {
  const CatalogTile({super.key, required this.item, required this.inCart, required this.onTap});

  final CatalogItem item;
  final int inCart;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Opacity(
      opacity: item.isOutOfStock ? 0.55 : 1,
      child: AppCard(
        onTap: item.isOutOfStock ? null : onTap,
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ProductThumb(item.productName, imageUrl: item.imageUrl, size: 42),
                const Spacer(),
                if (inCart > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                    decoration: BoxDecoration(
                      color: AppColors.deep,
                      borderRadius: BorderRadius.circular(AppRadius.pill),
                    ),
                    child: Text(
                      '×$inCart',
                      style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 12),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              item.productName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 2),
            Row(
              children: [
                ColorDot(hex: item.colorHex, size: 12),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    item.variantLabel.isEmpty ? item.sku : item.variantLabel,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ),
              ],
            ),
            const Spacer(),
            Row(
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      Money.format(item.sellingPrice),
                      style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                  ),
                ),
                StockPill(item.availableQuantity),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
