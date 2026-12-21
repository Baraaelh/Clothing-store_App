import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/theme.dart';
import '../../../../core/utils/money.dart';
import '../../../../core/widgets/ui.dart';
import '../cubit/cart_cubit.dart';
import '../cubit/catalog_cubit.dart';
import 'checkout_sheet.dart';

class CartSheet extends StatelessWidget {
  const CartSheet({super.key});

  static Future<void> show(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    // النافذة route منفصل: نمرر لها الـ cubits التي تحتاجها هي ونافذة الدفع.
    builder: (_) => MultiBlocProvider(
      providers: [
        BlocProvider.value(value: context.read<CartCubit>()),
        BlocProvider.value(value: context.read<CatalogCubit>()),
      ],
      child: const CartSheet(),
    ),
  );

  @override
  Widget build(BuildContext context) {
    return BlocConsumer<CartCubit, CartState>(
      listener: (context, cart) {
        if (cart.isEmpty) Navigator.of(context).pop();
      },
      builder: (context, cart) {
        final cubit = context.read<CartCubit>();
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.7,
          maxChildSize: 0.95,
          builder: (context, scroll) => Column(
            children: [
              Expanded(
                child: ListView(
                  controller: scroll,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  children: [
                    for (final line in cart.lines)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: AppCard(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              InitialAvatar(line.item.productName, size: 42),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(line.item.productName, style: const TextStyle(fontWeight: FontWeight.w700)),
                                    Text(
                                      '${line.item.variantLabel} • ${Money.format(line.unitPrice)}',
                                      style: const TextStyle(color: AppColors.muted, fontSize: 12),
                                    ),
                                  ],
                                ),
                              ),
                              _QtyStepper(
                                quantity: line.quantity,
                                onMinus: () => cubit.setQuantity(line.item.variantId, line.quantity - 1),
                                onPlus: () => cubit.setQuantity(line.item.variantId, line.quantity + 1),
                              ),
                              SizedBox(
                                width: 78,
                                child: Text(
                                  Money.format(line.lineTotal),
                                  textAlign: TextAlign.end,
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    _totalRow(context, 'المجموع', cart.subtotal),
                    if (cart.discount > 0) _totalRow(context, 'الخصم', -cart.discount),
                    _totalRow(context, 'الإجمالي', cart.total, bold: true),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        TextButton(onPressed: cubit.clear, child: const Text('إفراغ السلة')),
                        const Spacer(),
                        FilledButton.icon(
                          style: FilledButton.styleFrom(minimumSize: const Size(180, 52)),
                          onPressed: () => CheckoutSheet.show(context),
                          icon: const Icon(Icons.payments_outlined),
                          label: const Text('إتمام البيع'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _totalRow(BuildContext context, String label, int amount, {bool bold = false}) {
    final style = bold ? Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.bold) : null;
    return Row(
      children: [
        Text(label, style: style),
        const Spacer(),
        Text(Money.format(amount), style: style),
      ],
    );
  }
}

class _QtyStepper extends StatelessWidget {
  const _QtyStepper({required this.quantity, required this.onMinus, required this.onPlus});

  final int quantity;
  final VoidCallback onMinus;
  final VoidCallback onPlus;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(AppRadius.pill)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.remove_rounded, size: 18),
            onPressed: onMinus,
          ),
          Text('$quantity', style: const TextStyle(fontWeight: FontWeight.w700)),
          IconButton(
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.add_rounded, size: 18),
            onPressed: onPlus,
          ),
        ],
      ),
    );
  }
}
