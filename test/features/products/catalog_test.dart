import 'dart:typed_data';

import 'package:anaqa_mobile/core/database/app_database.dart';
import 'package:anaqa_mobile/core/sync/change_applier.dart';
import 'package:anaqa_mobile/core/database/schema.dart';
import 'package:anaqa_mobile/core/sync/image_uploads.dart';
import 'package:anaqa_mobile/core/sync/outbox.dart';
import 'package:anaqa_mobile/core/utils/money.dart';
import 'package:anaqa_mobile/features/inventory/data/stock_entry_data_source.dart';
import 'package:anaqa_mobile/features/inventory/domain/stock_entry.dart';
import 'package:anaqa_mobile/core/data/reference_data.dart';
import 'package:anaqa_mobile/features/products/data/catalog_local_data_source.dart';
import 'package:anaqa_mobile/features/products/domain/product.dart';
import 'package:anaqa_mobile/features/products/presentation/products_cubit.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/test_database.dart';

void main() {
  late AppDatabase db;
  late Outbox outbox;
  late CatalogLocalDataSource catalog;

  setUp(() async {
    db = await createTestDatabase();
    outbox = Outbox(db);
    catalog = CatalogLocalDataSource(db, outbox);
    final d = await db.database;
    await d.transaction((txn) => const ChangeApplier().apply(txn, seedChanges()));
  });

  test('product list aggregates variants, prices and availability', () async {
    final p = (await catalog.products()).single;
    expect(p.variantCount, 2);
    expect(p.totalAvailable, 5);
    expect(p.minPrice, 4500);
    final detail = (await catalog.product(5))!;
    expect(detail.revision, 'p5');
    expect(detail.variants.map((v) => v.quantity), [5, null]);
    expect(detail.variants.last.minPrice, 4000);
  });

  test('product.create sends client uuids, decimal prices, and minimum only when allowed', () async {
    const draft = ProductDraft(
      name: 'بنطال',
      categoryId: 1,
      variants: [VariantDraft(colorId: 2, sizeId: 3, price: 8000, minPrice: 7000)],
    );
    final uuid = await catalog.createProduct(testSession, draft, includeMinimum: false);
    final op = (await outbox.find(uuid))!;
    expect(op.type, 'product.create');
    expect(op.payload['client_uuid'], isA<String>());
    final v = (op.payload['variants']! as List).single as Map;
    expect(v['client_uuid'], isA<String>());
    expect(v['selling_price'], '80.00');
    expect(v.containsKey('minimum_selling_price'), isFalse);
  });

  test('product.update sends expected_revision and all variants (existing by id, new by client uuid)', () async {
    final current = (await catalog.product(5))!;
    final draft = ProductDraft(
      name: 'قميص قطن',
      categoryId: 1,
      variants: [
        for (final v in current.variants) VariantDraft(id: v.id, colorId: v.colorId, sizeId: v.sizeId, price: 5000),
        const VariantDraft(colorId: 2, sizeId: 99, price: 5000),
      ],
    );
    final op = (await outbox.find(await catalog.updateProduct(testSession, current, draft, includeMinimum: true)))!;
    expect(op.payload['product_id'], 5);
    expect(op.payload['expected_revision'], 'p5');
    final variants = op.payload['variants']! as List;
    expect(variants.map((v) => (v as Map)['id']), [12, 13, null]);
    expect((variants.last as Map)['client_uuid'], isA<String>());
  });

  test('product form validation', () {
    expect(ProductFormCubit.validate(const ProductDraft(name: '', categoryId: 1, variants: [])), contains('اسم'));
    expect(
      ProductFormCubit.validate(
        const ProductDraft(
          name: 'x',
          categoryId: 1,
          variants: [VariantDraft(colorId: 1, sizeId: 1, price: 100), VariantDraft(colorId: 1, sizeId: 1, price: 100)],
        ),
      ),
      contains('مكررة'),
    );
  });

  test('purchase.create payload with an initial cash payment', () async {
    final variant = (await catalog.variants(productId: 5)).first;
    final draft = StockEntryDraft(
      kind: StockEntryKind.purchase,
      supplier: const Party(id: 4, name: 'مورد'),
      initialPayment: 2000,
      account: const PaymentAccount(id: 9, name: 'درج', type: 'cash'),
      rows: [StockEntryRow(variant: variant, productName: 'قميص', quantity: 4, unitCost: 2000)],
    );
    expect(draft.validate(), isNull);
    final uuid = await StockEntryDataSource(db, outbox).submit(testSession, draft, now: DateTime(2026, 11, 20));
    final op = (await outbox.find(uuid))!;
    expect(op.type, 'purchase.create');
    expect(op.payload, {
      'supplier_id': 4,
      'invoice_date': '2026-11-20',
      'initial_payment': '20.00',
      'payment_method': 'cash',
      'payment_details': {'account_id': 9, 'confirmed': true},
      'rows': [
        {'product_variant_id': 12, 'quantity': 4, 'unit_cost': '20.00'},
      ],
    });
  });

  test('opening stock with a new product enqueues product.create then opening rows by variant_uuid', () async {
    final existing = (await catalog.variants(productId: 5)).last; // بدون رصيد
    const spec = NewProductSpec(key: 'p0', name: ' قميص قطني ', code: 'shirt-1', categoryId: 3, categoryName: 'رجالي');
    final draft = StockEntryDraft(
      kind: StockEntryKind.opening,
      openingDate: DateTime(2026, 11, 18),
      notes: 'جرد البداية',
      rows: [
        const StockEntryRow(
          product: spec,
          productName: 'قميص قطني',
          colorId: 1,
          sizeId: 2,
          quantity: 3,
          unitCost: 2000,
          price: 3500,
        ),
        const StockEntryRow(
          product: spec,
          productName: 'قميص قطني',
          colorId: 1,
          sizeId: 4,
          quantity: 2,
          unitCost: 2000,
          price: 3500,
        ),
        StockEntryRow(variant: existing, productName: 'بنطال', quantity: 1, unitCost: 1500),
      ],
    );
    expect(draft.validate(now: DateTime(2026, 11, 20)), isNull);
    final uuid = await StockEntryDataSource(db, outbox).submit(testSession, draft, now: DateTime(2026, 11, 20));
    final ops = await outbox.list(statuses: [OutboxStatus.pending], userId: testSession.userId);
    final product = ops.singleWhere((o) => o.type == 'product.create');
    final opening = ops.singleWhere((o) => o.uuid == uuid);
    expect(opening.type, 'opening_stock.create');
    expect(opening.dependencies, [product.uuid]);
    expect(product.payload['name'], 'قميص قطني');
    expect(product.payload['code'], 'SHIRT-1');
    expect(product.payload['category_id'], 3);
    final variants = (product.payload['variants']! as List).cast<Map<String, Object?>>();
    expect(variants.map((v) => [v['color_id'], v['size_id'], v['selling_price']]), [
      [1, 2, '35.00'],
      [1, 4, '35.00'],
    ]);
    expect(opening.payload['opening_date'], '2026-11-18');
    expect(opening.payload['notes'], 'جرد البداية');
    expect(opening.payload.containsKey('progressive_opening'), isFalse);
    expect(opening.payload['rows'], [
      {'variant_uuid': variants[0]['client_uuid'], 'qty': 3, 'cost': '20.00', 'price': '35.00'},
      {'variant_uuid': variants[1]['client_uuid'], 'qty': 2, 'cost': '20.00', 'price': '35.00'},
      {'product_variant_id': existing.id, 'qty': 1, 'cost': '15.00', 'price': Money.toDecimalString(existing.price)},
    ]);
    // المنتج يُرسل قبل أول المدة في نفس الدفعة (السيرفر يطبق التبعيات بالترتيب).
    final due = await outbox.due(userId: testSession.userId, branchId: testSession.branchId);
    expect(due.map((o) => o.type), ['product.create', 'opening_stock.create']);
  });

  test('progressive opening sends the web declaration and only web row keys', () async {
    final now = DateTime(2026, 11, 20, 15, 30);
    const spec = NewProductSpec(key: 'p', name: 'قميص', categoryId: 1);
    final draft = StockEntryDraft(
      kind: StockEntryKind.opening,
      progressive: true,
      declaration: OpeningDeclaration(
        countedAt: DateTime(2026, 11, 20, 15),
        evidence: 'جرد الرف الخلفي',
        confirmed: true,
      ),
      rows: const [
        StockEntryRow(
          product: spec,
          productName: 'قميص',
          colorId: 1,
          sizeId: 1,
          quantity: 3,
          unitCost: 1500,
          price: 3000,
        ),
      ],
    );
    expect(draft.validate(now: now), isNull);
    final uuid = await StockEntryDataSource(db, outbox).submit(testSession, draft, now: now);
    final op = (await outbox.find(uuid))!;
    expect(op.payload['opening_date'], '2026-11-20');
    expect(op.payload['progressive_opening'], {
      'kind': 'late_unrecorded',
      'counted_at': DateTime(2026, 11, 20, 15).toUtc().toIso8601String(),
      'evidence': 'جرد الرف الخلفي',
      'confirmed': true,
    });
    expect(((op.payload['rows']! as List).single as Map).keys.toSet(), {'variant_uuid', 'qty', 'cost', 'price'});
  });

  test('purchase can add a new product with color image like the web', () async {
    final images = ImageUploadStore(db);
    final spec = NewProductSpec(
      key: 'n',
      name: 'فستان',
      categoryId: 1,
      images: {
        1: ColorImage(bytes: Uint8List.fromList([1, 2, 3]), fileName: 'red.jpg'),
      },
    );
    final stocked = (await catalog.variants(productId: 5)).first;
    final draft = StockEntryDraft(
      kind: StockEntryKind.purchase,
      supplier: const Party(id: 9, name: 'مورد'),
      invoiceDate: DateTime(2026, 11, 18),
      notes: ' دفعة الشتاء ',
      rows: [
        StockEntryRow(
          product: spec,
          productName: 'فستان',
          colorId: 1,
          colorName: 'أحمر',
          sizeId: 1,
          quantity: 4,
          unitCost: 2000,
          price: 5000,
        ),
        StockEntryRow(variant: stocked, productName: 'بنطال', quantity: 2, unitCost: 1500),
      ],
    );
    expect(draft.validate(now: DateTime(2026, 11, 20)), isNull);
    final uuid = await StockEntryDataSource(db, outbox, images).submit(testSession, draft, now: DateTime(2026, 11, 20));
    final op = (await outbox.find(uuid))!;
    expect(op.payload['invoice_date'], '2026-11-18');
    expect(op.payload['notes'], 'دفعة الشتاء');
    final rows = (op.payload['rows']! as List).cast<Map<String, Object?>>();
    expect(rows.first.keys.toSet(), {'variant_uuid', 'quantity', 'unit_cost'});
    expect(rows.last['product_variant_id'], stocked.id);
    expect(op.dependencies, hasLength(1));
    final product = (await outbox.find(op.dependencies.single))!;
    expect(product.type, 'product.create');
    expect(((product.payload['variants']! as List).single as Map)['client_uuid'], rows.first['variant_uuid']);
    final queued = await images.list(userId: testSession.userId, statuses: const [ImageUploadStatus.pending]);
    expect(queued.single.productOperationUuid, product.uuid);
    expect(queued.single.label, 'فستان — أحمر');
  });

  test('opening validation mirrors the web rules', () async {
    final stocked = (await catalog.variants(productId: 5)).first;
    final now = DateTime(2026, 11, 20, 12);
    StockEntryDraft opening(
      List<StockEntryRow> rows, {
      bool progressive = false,
      OpeningDeclaration? d,
      DateTime? date,
    }) => StockEntryDraft(
      kind: StockEntryKind.opening,
      rows: rows,
      progressive: progressive,
      declaration: d,
      openingDate: date ?? now,
    );
    final row = StockEntryRow(variant: stocked, productName: 'بنطال', quantity: 3, unitCost: 1500);
    expect(opening([row]).validate(now: now), contains('رصيد سابق'));
    expect(opening([], date: DateTime(2026, 11, 21)).validate(now: now), contains('صنفًا'));
    const spec = NewProductSpec(key: 'p', name: 'قميص', code: 'قميص', categoryId: 1);
    const fresh = StockEntryRow(
      product: spec,
      productName: 'قميص',
      colorId: 1,
      sizeId: 1,
      quantity: 1,
      unitCost: 0,
      price: 1000,
    );
    expect(opening([fresh]).validate(now: now), contains('كود المنتج'));
    const ok = NewProductSpec(key: 'p', name: 'قميص', categoryId: 1);
    const okRow = StockEntryRow(
      product: ok,
      productName: 'قميص',
      colorId: 1,
      sizeId: 1,
      quantity: 1,
      unitCost: 0,
      price: 1000,
    );
    expect(opening([okRow], date: DateTime(2026, 11, 21)).validate(now: now), contains('المستقبل'));
    expect(opening([okRow]).validate(now: now), isNull);
    final d = OpeningDeclaration(countedAt: now, evidence: 'جرد فعلي', confirmed: true);
    expect(opening([okRow], progressive: true, d: d).validate(now: now), contains('التكلفة'.substring(0, 2)));
    expect(opening([row], progressive: true, d: d).validate(now: now), contains('فاتورة شراء'));
    expect(
      opening(
        [
          const StockEntryRow(
            product: ok,
            productName: 'قميص',
            colorId: 1,
            sizeId: 1,
            quantity: 1,
            unitCost: 500,
            price: 1000,
          ),
        ],
        progressive: true,
        d: OpeningDeclaration(countedAt: now, evidence: 'abc', confirmed: true),
      ).validate(now: now),
      contains('مرجع'),
    );
  });
}
