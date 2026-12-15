import '../../../core/data/reference_data.dart';
import '../../../core/database/app_database.dart';
import '../../../core/session/session.dart';
import '../../../core/sync/outbox.dart';
import '../../../core/utils/money.dart';
import '../domain/stock_entry.dart';

/// إدخال بضاعة: فاتورة شراء (`purchase.create`) أو بضاعة أول المدة (`opening_stock.create`).
/// الكمية لا تُضاف محليًا: تظهر بعد اعتماد السيرفر والمزامنة.
///
/// بضاعة أول المدة تتبع نموذج الويب: المنتج الجديد (اسم، كود، تصنيف، ألوان × مقاسات، سعر)
/// يُرسل أولًا كـ `product.create`، ثم تُربط أسطر الرصيد بأصنافه عبر `variant_uuid` مع تبعية للعملية.
class StockEntryDataSource {
  StockEntryDataSource(this._appDb, this._outbox);

  final AppDatabase _appDb;
  final Outbox _outbox;

  /// يعيد معرّف العملية الرئيسية (الشراء أو أول المدة).
  Future<String> submit(Session session, StockEntryDraft draft, {DateTime? now}) async {
    final db = await _appDb.database;
    final at = (now ?? DateTime.now()).toLocal();
    final uuid = _outbox.newUuid();
    final qty = draft.rows.fold(0, (s, r) => s + r.quantity);
    final value = draft.rows.fold(0, (s, r) => s + r.quantity * r.unitCost);

    if (draft.kind == StockEntryKind.purchase) {
      final paying = draft.initialPayment > 0 && draft.account != null;
      await db.transaction(
        (txn) => _outbox.enqueue(
          txn,
          uuid: uuid,
          type: 'purchase.create',
          branchId: session.branchId,
          userId: session.userId,
          summary: 'شراء $qty قطعة بـ ${Money.format(value)} — ${draft.supplier?.name ?? ''}',
          payload: {
            'supplier_id': draft.supplier!.id,
            'invoice_date': _date(at),
            if (draft.invoiceNumber?.trim().isNotEmpty ?? false) 'supplier_invoice_number': draft.invoiceNumber!.trim(),
            'initial_payment': Money.toDecimalString(paying ? draft.initialPayment : 0),
            if (paying) ...{
              'payment_method': _method(draft.account!),
              'payment_details': {'account_id': draft.account!.id, 'confirmed': true},
            },
            'rows': [
              for (final r in draft.rows)
                {
                  'product_variant_id': r.variant!.id,
                  'quantity': r.quantity,
                  'unit_cost': Money.toDecimalString(r.unitCost),
                },
            ],
          },
        ),
      );
      return uuid;
    }

    // ---------------------------------------------------- بضاعة أول المدة
    final includeMinimum = session.canManageMinimumPrice;
    final productOps = <String, ({String uuid, Map<String, Object?> payload})>{};
    final variantUuids = <String, String>{};
    for (final r in draft.rows.where((r) => r.isNew)) {
      final spec = r.product!;
      final op = productOps.putIfAbsent(
        spec.key,
        () => (
          uuid: _outbox.newUuid(),
          payload: {
            'client_uuid': _outbox.newUuid(),
            'name': spec.name.trim(),
            if (spec.code?.trim().isNotEmpty ?? false) 'code': spec.code!.trim().toUpperCase(),
            'category_id': spec.categoryId,
            'is_active': true,
            'variants': <Map<String, Object?>>[],
          },
        ),
      );
      final variantUuid = _outbox.newUuid();
      variantUuids[r.key] = variantUuid;
      (op.payload['variants']! as List<Map<String, Object?>>).add({
        'client_uuid': variantUuid,
        'color_id': r.colorId,
        'size_id': r.sizeId,
        'selling_price': Money.toDecimalString(r.price),
        if (includeMinimum) 'minimum_selling_price': r.minPrice == null ? null : Money.toDecimalString(r.minPrice!),
      });
    }

    final d = draft.declaration;
    final payload = <String, Object?>{
      'opening_date': _date(draft.progressive ? at : (draft.openingDate ?? at)),
      if (draft.notes?.trim().isNotEmpty ?? false) 'notes': draft.notes!.trim(),
      if (draft.progressive && d != null)
        'progressive_opening': {
          'kind': 'late_unrecorded',
          'counted_at': d.countedAt.toUtc().toIso8601String(),
          'evidence': d.evidence.trim(),
          'confirmed': true,
        },
      'rows': [
        for (final r in draft.rows)
          {
            if (r.isNew) 'variant_uuid': variantUuids[r.key] else 'product_variant_id': r.variant!.id,
            'qty': r.quantity,
            'cost': Money.toDecimalString(r.unitCost),
            'price': Money.toDecimalString(r.isNew ? r.price : r.variant!.price),
            if (r.physicalCount != null) 'physical_count': r.physicalCount,
          },
      ],
    };

    await db.transaction((txn) async {
      for (final op in productOps.values) {
        final variants = (op.payload['variants']! as List).length;
        await _outbox.enqueue(
          txn,
          uuid: op.uuid,
          type: 'product.create',
          branchId: session.branchId,
          userId: session.userId,
          summary: 'منتج جديد: ${op.payload['name']} ($variants صنف)',
          payload: op.payload,
        );
      }
      await _outbox.enqueue(
        txn,
        uuid: uuid,
        type: 'opening_stock.create',
        branchId: session.branchId,
        userId: session.userId,
        summary: 'بضاعة أول المدة: $qty قطعة بـ ${Money.format(value)}',
        payload: payload,
        dependencies: [for (final op in productOps.values) op.uuid],
      );
    });
    return uuid;
  }

  static String _method(PaymentAccount account) => switch (account.type) {
    'cash' || 'bank' || 'wallet' => account.type,
    _ => 'other',
  };

  static String _date(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}
