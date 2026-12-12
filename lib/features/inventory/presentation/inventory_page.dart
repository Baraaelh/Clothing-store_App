import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../app/theme.dart';
import '../../../core/di/injection.dart';
import '../../../core/session/session_manager.dart';
import '../../../core/sync/sync_cubit.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/color_dot.dart';
import '../../../core/widgets/ui.dart';
import 'inventory_cubit.dart';
import 'stock_entry_page.dart';

class InventoryPage extends StatelessWidget {
  const InventoryPage({super.key});

  @override
  Widget build(BuildContext context) {
    final session = sl<SessionManager>().current;
    final canReceive = (session?.canPurchase ?? false) || (session?.canOpeningStock ?? false);
    return BlocListener<SyncCubit, SyncState>(
      listenWhen: (a, b) => a.lastSyncAt != b.lastSyncAt,
      listener: (context, _) => context.read<InventoryCubit>().load(),
      child: Scaffold(
        floatingActionButton: canReceive
            ? FloatingActionButton.extended(
                heroTag: 'receive-goods',
                onPressed: () => StockEntryPage.open(context),
                icon: const Icon(Icons.move_to_inbox_rounded),
                label: const Text('استلام بضاعة', style: TextStyle(fontWeight: FontWeight.w700)),
              )
            : null,
        body: BlocBuilder<InventoryCubit, InventoryState>(
          builder: (context, state) {
            final cubit = context.read<InventoryCubit>();
            return CustomScrollView(
              slivers: [
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                  sliver: SliverToBoxAdapter(
                    child: Column(
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: StatTile(
                                label: 'قطعة بالمخزون',
                                value: '${state.totalUnits}',
                                icon: Icons.inventory_2_rounded,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: StatTile(
                                label: 'قاربت على النفاد',
                                value: '${state.lowCount}',
                                icon: Icons.trending_down_rounded,
                                tone: PillTone.warning,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: StatTile(
                                label: 'نفدت',
                                value: '${state.outCount}',
                                icon: Icons.remove_shopping_cart_rounded,
                                tone: PillTone.danger,
                              ),
                            ),
                          ],
                        ),
                        if (state.totalValue != null) ...[
                          const SizedBox(height: 10),
                          AppCard(
                            color: AppColors.deep,
                            child: Row(
                              children: [
                                const Icon(Icons.account_balance_wallet_rounded, color: AppColors.accentLight),
                                const SizedBox(width: 10),
                                const Text('قيمة المخزون بالتكلفة', style: TextStyle(color: Colors.white70)),
                                const Spacer(),
                                Text(
                                  Money.format(state.totalValue!),
                                  style: const TextStyle(
                                    color: AppColors.accentLight,
                                    fontWeight: FontWeight.w700,
                                    fontSize: 17,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                        const SizedBox(height: 12),
                        SearchField(hint: 'ابحث بالاسم أو SKU', onChanged: cubit.search),
                        const SizedBox(height: 10),
                        SizedBox(
                          height: 40,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            children: [
                              for (final f in StockFilter.values)
                                Padding(
                                  padding: const EdgeInsetsDirectional.only(end: 8),
                                  child: ChoiceChip(
                                    label: Text(f.label),
                                    selected: state.filter == f,
                                    showCheckmark: false,
                                    onSelected: (_) => cubit.setFilter(f),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                    ),
                  ),
                ),
                if (state.loading)
                  const SliverFillRemaining(child: Center(child: CircularProgressIndicator()))
                else if (state.lines.isEmpty)
                  const SliverFillRemaining(
                    hasScrollBody: false,
                    child: EmptyState(icon: Icons.inventory_2_outlined, title: 'لا توجد أصناف'),
                  )
                else
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(16, 6, 16, 96),
                    sliver: SliverList.separated(
                      itemCount: state.lines.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 10),
                      itemBuilder: (context, i) {
                        final line = state.lines[i];
                        final v = line.variant;
                        return AppCard(
                          child: Row(
                            children: [
                              InitialAvatar(line.productName, size: 44),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(line.productName, style: const TextStyle(fontWeight: FontWeight.w700)),
                                    const SizedBox(height: 2),
                                    Row(
                                      children: [
                                        ColorDot(hex: v.colorHex, size: 12),
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            [v.label, v.sku].where((s) => s.isNotEmpty).join(' • '),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(color: AppColors.muted, fontSize: 12),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Column(
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  StockPill(v.available ?? 0),
                                  if ((v.reserved ?? 0) > 0) ...[
                                    const SizedBox(height: 4),
                                    Text(
                                      'محجوز ${v.reserved} من ${v.quantity}',
                                      style: const TextStyle(color: AppColors.muted, fontSize: 11),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        );
                      },
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }
}
