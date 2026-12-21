import '../../../core/data/reference_data.dart';
import '../../../core/database/app_database.dart';
import '../../../core/session/session.dart';
import '../../../core/sync/image_uploads.dart';
import '../../../core/sync/outbox.dart';
import '../../../core/utils/money.dart';
import '../domain/stock_entry.dart';

/// إدخال بضاعة: فاتورة شراء (`purchase.create`) أو بضاعة أول المدة (`opening_stock.create`).
/// الكمية لا تُضاف محليًا: تظهر بعد اعتماد السيرفر والمزامنة.
///
/// الشراء وأول المدة يتبعان نموذج الويب: المنتج الجديد (اسم، كود، تصنيف، ألوان × مقاسات، سعر)
/// يُرسل أولًا كـ `product.create`، ثم تُربط أسطر الرصيد بأصنافه عبر `variant_uuid` مع تبعية للعملية.
class StockEntryDataSource {
  StockEntryDataSource(this._appDb, this._outbox, [this._images]);

  final AppDatabase _appDb;
  final Outbox _outbox;
  final ImageUploadStore? _images;

  /// يعيد معرّف العملية الرئيسية (الشراء أو أول المدة).
  Future<String> submit(Session session, StockEntryDraft draft, {DateTime? now}) async {
    final db = await _appDb.database;
    final at = (now ?? DateTime.now()).toLocal();
    final uuid = _outbox.newUuid();
    final qty = draft.rows.fold(0, (s, r) => s + r.quantity);
    final value = draft.rows.fold(0, (s, r) => s + r.quantity * r.unitCost);

    // المنتجات الجديدة (في الشراء وأول المدة كما في الويب): عملية product.create لكل منتج،
    // وأسطر المستند تشير لأصنافها بـ variant_uuid مع تبعية للعملية.
    final includeMinimum = session.canManageMinimumPrice;
    final productOps = <String, ({String uuid, NewProductSpec spec, Map<String, Object?> payload})>{};
    final variantUuids = <String, String>{};
    final colorNames = <String, String?>{};
    for (final r in draft.rows.where((r) => r.isNew)) {
      final spec = r.product!;
      final op = productOps.putIfAbsent(
        spec.key,
        () => (
          uuid: _outbox.newUuid(),
          spec: spec,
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
      colorNames['${spec.key}:${r.colorId}'] = r.colorName;
      (op.payload['variants']! as List<Map<String, Object?>>).add({
        'client_uuid': variantUuid,
        'color_id': r.colorId,
        'size_id': r.sizeId,
        'selling_price': Money.toDecimalString(r.price),
        if (includeMinimum) 'minimum_selling_price': r.minPrice == null ? null : Money.toDecimalString(r.minPrice!),
      });
    }

    final String type;
    final String summary;
    final Map<String, Object?> payload;
    final notes = draft.notes?.trim() ?? '';
    if (draft.kind == StockEntryKind.purchase) {
      final paying = draft.initialPayment > 0 && draft.account != null;
      type = 'purchase.create';
      summary = 'شراء $qty قطعة بـ ${Money.format(value)} — ${draft.supplier?.name ?? ''}';
      payload = {
        'supplier_id': draft.supplier!.id,
        'invoice_date': _date(draft.invoiceDate ?? at),
        if (draft.invoiceNumber?.trim().isNotEmpty ?? false) 'supplier_invoice_number': draft.invoiceNumber!.trim(),
        if (notes.isNotEmpty) 'notes': notes,
        'initial_payment': Money.toDecimalString(paying ? draft.initialPayment : 0),
        if (paying) ...{
          'payment_method': _method(draft.account!),
          'payment_details': {'account_id': draft.account!.id, 'confirmed': true},
        },
        'rows': [
          for (final r in draft.rows)
            {
              if (r.isNew) 'variant_uuid': variantUuids[r.key] else 'product_variant_id': r.variant!.id,
              'quantity': r.quantity,
              'unit_cost': Money.toDecimalString(r.unitCost),
            },
        ],
      };
    } else {
      final d = draft.declaration;
      type = 'opening_stock.create';
      summary = 'بضاعة أول المدة: $qty قطعة بـ ${Money.format(value)}';
      payload = {
        'opening_date': _date(draft.progressive ? at : (draft.openingDate ?? at)),
        if (notes.isNotEmpty) 'notes': notes,
        if (draft.progressive && d != null)
          'progressive_opening': {
            'kind': 'late_unrecorded',
            'counted_at': d.countedAt.toUtc().toIso8601String(),
            'evidence': d.evidence.trim(),
            'confirmed': true,
          },
        // نفس مفاتيح سطر الويب فقط (السيرفر يرفض أي حقل غير مدعوم).
        'rows': [
          for (final r in draft.rows)
            {
              if (r.isNew) 'variant_uuid': variantUuids[r.key] else 'product_variant_id': r.variant!.id,
              'qty': r.quantity,
              'cost': Money.toDecimalString(r.unitCost),
              'price': Money.toDecimalString(r.isNew ? r.price : r.variant!.price),
            },
        ],
      };
    }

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
        final images = _images;
        if (images == null) continue;
        for (final e in op.spec.images.entries) {
          await images.enqueue(
            txn,
            operationUuid: _outbox.newUuid(),
            userId: session.userId,
            branchId: session.branchId,
            productOperationUuid: op.uuid,
            colorId: e.key,
            productName: op.spec.name.trim(),
            colorName: colorNames['${op.spec.key}:${e.key}'],
            fileName: e.value.fileName,
            bytes: e.value.bytes,
          );
        }
      }
      await _outbox.enqueue(
        txn,
        uuid: uuid,
        type: type,
        branchId: session.branchId,
        userId: session.userId,
        summary: summary,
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
