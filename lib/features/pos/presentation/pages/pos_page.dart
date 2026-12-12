import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../app/theme.dart';
import '../../../../core/utils/money.dart';
import '../../../../core/widgets/ui.dart';
import '../cubit/cart_cubit.dart';
import '../cubit/catalog_cubit.dart';
import '../widgets/cart_sheet.dart';
import '../widgets/catalog_tile.dart';

class PosPage extends StatefulWidget {
  const PosPage({super.key});

  @override
  State<PosPage> createState() => _PosPageState();
}

class _PosPageState extends State<PosPage> {
  /// تصفية حسب التصنيف (null = الكل).
  String? _category;

  @override
  Widget build(BuildContext context) {
    return BlocListener<CartCubit, CartState>(
      listenWhen: (_, s) => s.message != null,
      listener: (context, s) => ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(s.message!))),
      child: Stack(
        children: [
          Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                child: SearchField(hint: 'ابحث بالاسم أو الكود أو SKU', onChanged: context.read<CatalogCubit>().search),
              ),
              BlocBuilder<CatalogCubit, CatalogState>(
                buildWhen: (a, b) => a.items != b.items,
                builder: (context, state) {
                  final categories = {for (final i in state.items) ?i.categoryName}.toList()..sort();
                  if (categories.length < 2) return const SizedBox.shrink();
                  return SizedBox(
                    height: 44,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      children: [
                        for (final c in [null, ...categories])
                          Padding(
                            padding: const EdgeInsetsDirectional.only(end: 8),
                            child: ChoiceChip(
                              label: Text(c ?? 'الكل'),
                              selected: _category == c,
                              showCheckmark: false,
                              onSelected: (_) => setState(() => _category = c),
                            ),
                          ),
                      ],
                    ),
                  );
                },
              ),
              Expanded(child: _CatalogGrid(category: _category)),
            ],
          ),
          const Positioned(left: 16, right: 16, bottom: 12, child: _CartBar()),
        ],
      ),
    );
  }
}

class _CatalogGrid extends StatelessWidget {
  const _CatalogGrid({required this.category});

  final String? category;

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CatalogCubit, CatalogState>(
      builder: (context, state) {
        switch (state.status) {
          case CatalogStatus.initial:
          case CatalogStatus.loading:
            return const Center(child: CircularProgressIndicator());
          case CatalogStatus.failure:
            return EmptyState(icon: Icons.error_outline, title: 'حدث خطأ', message: state.error);
          case CatalogStatus.loaded:
            final items = category == null
                ? state.items
                : state.items.where((i) => i.categoryName == category).toList();
            if (items.isEmpty) {
              return EmptyState(
                icon: Icons.checkroom_rounded,
                title: state.query.isEmpty ? 'لا توجد منتجات بعد' : 'لا توجد نتائج',
                message: state.query.isEmpty ? 'تظهر الأصناف هنا بعد أول مزامنة مع السيرفر.' : 'جرّب كلمة أخرى.',
              );
            }
            return BlocBuilder<CartCubit, CartState>(
              builder: (context, cart) => GridView.builder(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
                gridDelegate: const SliverGridDelegateWithMaxCrossAxisExtent(
                  maxCrossAxisExtent: 220,
                  mainAxisExtent: 168,
                  crossAxisSpacing: 12,
                  mainAxisSpacing: 12,
                ),
                itemCount: items.length,
                itemBuilder: (context, i) {
                  final item = items[i];
                  return CatalogTile(
                    item: item,
                    inCart: cart.quantityOf(item.variantId),
                    onTap: () => context.read<CartCubit>().add(item),
                  );
                },
              ),
            );
        }
      },
    );
  }
}

/// شريط السلة العائم (داكن): عدد القطع والإجمالي.
class _CartBar extends StatelessWidget {
  const _CartBar();

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<CartCubit, CartState>(
      builder: (context, cart) {
        return AnimatedSlide(
          offset: cart.isEmpty ? const Offset(0, 1.6) : Offset.zero,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOutCubic,
          child: Material(
            color: AppColors.deep,
            borderRadius: BorderRadius.circular(AppRadius.card),
            elevation: 6,
            shadowColor: const Color(0x55231A0B),
            child: InkWell(
              borderRadius: BorderRadius.circular(AppRadius.card),
              onTap: cart.isEmpty ? null : () => CartSheet.show(context),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      alignment: Alignment.center,
                      decoration: const BoxDecoration(color: AppColors.accent, shape: BoxShape.circle),
                      child: Text(
                        '${cart.itemCount}',
                        style: const TextStyle(fontWeight: FontWeight.w700, color: AppColors.onAccent),
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Text(
                      'عرض السلة',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
                    ),
                    const Spacer(),
                    Text(
                      Money.format(cart.total),
                      style: const TextStyle(color: AppColors.accentLight, fontWeight: FontWeight.w700, fontSize: 16),
                    ),
                    const SizedBox(width: 6),
                    const Icon(Icons.chevron_left_rounded, color: Colors.white70),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
