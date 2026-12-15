import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../core/data/reference_data.dart';
import '../../../core/session/session_manager.dart';
import '../../../core/sync/sync_engine.dart';
import '../../products/data/catalog_local_data_source.dart';
import '../../products/domain/product.dart';
import '../data/stock_entry_data_source.dart';
import '../domain/stock_entry.dart';

enum StockFilter {
  all('الكل'),
  low('قليل (3 أو أقل)'),
  out('نفد');

  const StockFilter(this.label);

  final String label;
}

/// صف في قائمة المخزون: الصنف مع اسم منتجه.
class StockLine extends Equatable {
  const StockLine({required this.productName, required this.variant});

  final String productName;
  final VariantInfo variant;

  @override
  List<Object?> get props => [productName, variant];
}

class InventoryState extends Equatable {
  const InventoryState({
    this.lines = const [],
    this.filter = StockFilter.all,
    this.query = '',
    this.loading = true,
    this.totalUnits = 0,
    this.totalValue,
    this.lowCount = 0,
    this.outCount = 0,
  });

  final List<StockLine> lines;
  final StockFilter filter;
  final String query;
  final bool loading;
  final int totalUnits;

  /// قيمة المخزون بالتكلفة (فقط لمن يملك صلاحية التكلفة).
  final int? totalValue;

  /// أصناف قاربت على النفاد / نفدت (من كل الأصناف، بغض النظر عن الفلتر).
  final int lowCount;
  final int outCount;

  @override
  List<Object?> get props => [lines, filter, query, loading, totalUnits, totalValue, lowCount, outCount];
}

class InventoryCubit extends Cubit<InventoryState> {
  InventoryCubit(this._catalog, this._session) : super(const InventoryState());

  final CatalogLocalDataSource _catalog;
  final SessionManager _session;

  Future<void> load() => _run(state.query, state.filter);

  Future<void> search(String query) => _run(query.trim(), state.filter);

  Future<void> setFilter(StockFilter filter) => _run(state.query, filter);

  Future<void> _run(String query, StockFilter filter) async {
    final products = {for (final p in await _catalog.products()) p.id: p.name};
    final variants = await _catalog.variantsWithProduct(query: query);
    final all = [
      for (final (productId, v) in variants)
        if (v.quantity != null) StockLine(productName: products[productId] ?? '', variant: v),
    ];
    final filtered = switch (filter) {
      StockFilter.all => all,
      StockFilter.low => all.where((l) => (l.variant.available ?? 0) > 0 && (l.variant.available ?? 0) <= 3).toList(),
      StockFilter.out => all.where((l) => (l.variant.available ?? 0) <= 0).toList(),
    };
    final canCost = _session.current?.canSeeCost ?? false;
    final units = all.fold(0, (s, l) => s + (l.variant.quantity ?? 0));
    final value = canCost ? all.fold(0, (s, l) => s + (l.variant.quantity ?? 0) * (l.variant.averageCost ?? 0)) : null;
    if (isClosed) return;
    emit(
      InventoryState(
        lines: filtered,
        filter: filter,
        query: query,
        loading: false,
        totalUnits: units,
        totalValue: value,
        lowCount: all.where((l) => (l.variant.available ?? 0) > 0 && (l.variant.available ?? 0) <= 3).length,
        outCount: all.where((l) => (l.variant.available ?? 0) <= 0).length,
      ),
    );
  }
}

/// وضع الفرع كما يرجعه السيرفر (`operation-state`).
enum BranchMode {
  /// فترة الإعداد: أول المدة بتاريخ رصيد حر (لا يتجاوز اليوم)، والبيع غير مسموح بعد.
  setup,

  /// تشغيل تدريجي: أول المدة يحتاج إثبات جرد اليوم، مثل الويب.
  progressive,

  /// أُغلقت فترة الإعداد: لا أول مدة، فقط فواتير شراء.
  full,

  /// لم تصل حالة الفرع من السيرفر بعد.
  unknown;

  static BranchMode parse(Object? v) => switch (v) {
    'setup' => setup,
    'progressive' => progressive,
    'full' => full,
    _ => unknown,
  };
}

class StockEntryState extends Equatable {
  const StockEntryState({
    this.variants = const [],
    this.accounts = const [],
    this.categories = const [],
    this.colors = const [],
    this.sizes = const [],
    this.openingAllowed = false,
    this.canCreateProducts = false,
    this.mode = BranchMode.unknown,
    this.salesAllowed,
    this.loading = true,
    this.saving = false,
    this.saved = false,
    this.error,
  });

  final List<StockLine> variants;
  final List<PaymentAccount> accounts;
  final List<NamedRef> categories;
  final List<NamedRef> colors;
  final List<NamedRef> sizes;

  /// بضاعة أول المدة متاحة فقط قبل إغلاق فترة الإعداد في الفرع.
  final bool openingAllowed;

  /// إنشاء منتج جديد من نموذج أول المدة (صلاحية إدارة الكتالوج).
  final bool canCreateProducts;
  final BranchMode mode;
  final bool? salesAllowed;
  final bool loading;
  final bool saving;
  final bool saved;
  final String? error;

  bool get progressive => mode == BranchMode.progressive;

  StockEntryState copyWith({
    List<StockLine>? variants,
    List<PaymentAccount>? accounts,
    List<NamedRef>? categories,
    List<NamedRef>? colors,
    List<NamedRef>? sizes,
    bool? openingAllowed,
    bool? canCreateProducts,
    BranchMode? mode,
    bool? salesAllowed,
    bool? loading,
    bool? saving,
    bool? saved,
    String? error,
  }) => StockEntryState(
    variants: variants ?? this.variants,
    accounts: accounts ?? this.accounts,
    categories: categories ?? this.categories,
    colors: colors ?? this.colors,
    sizes: sizes ?? this.sizes,
    openingAllowed: openingAllowed ?? this.openingAllowed,
    canCreateProducts: canCreateProducts ?? this.canCreateProducts,
    mode: mode ?? this.mode,
    salesAllowed: salesAllowed ?? this.salesAllowed,
    loading: loading ?? this.loading,
    saving: saving ?? this.saving,
    saved: saved ?? this.saved,
    error: error,
  );

  @override
  List<Object?> get props => [
    variants,
    accounts,
    categories,
    colors,
    sizes,
    openingAllowed,
    canCreateProducts,
    mode,
    salesAllowed,
    loading,
    saving,
    saved,
    error,
  ];
}

class StockEntryCubit extends Cubit<StockEntryState> {
  StockEntryCubit(this._catalog, this._reference, this._entries, this._session, this._sync)
    : super(const StockEntryState());

  final CatalogLocalDataSource _catalog;
  final ReferenceData _reference;
  final StockEntryDataSource _entries;
  final SessionManager _session;
  final SyncEngine _sync;

  Future<void> load() async {
    final session = _session.current;
    if (session == null) return;
    final products = {for (final p in await _catalog.products(includeInactive: false)) p.id: p.name};
    final variants = [
      for (final (productId, v) in await _catalog.variantsWithProduct(activeOnly: true))
        StockLine(productName: products[productId] ?? '', variant: v),
    ];
    final accounts = await _reference.accounts();
    final categories = await _reference.categories();
    final colors = await _reference.colors();
    final sizes = await _reference.sizes();
    final known = await _catalog.isBranchKnown(session.branchId);
    final closedAt = await _catalog.branchOpeningClosedAt(session.branchId);
    if (isClosed) return;
    emit(
      state.copyWith(
        variants: variants,
        accounts: accounts,
        categories: categories,
        colors: colors,
        sizes: sizes,
        openingAllowed: session.canOpeningStock && known && closedAt == null,
        canCreateProducts: session.canManageCatalog,
        mode: _mode(await _sync.operationState()),
        salesAllowed: (await _sync.operationState())?['sales_allowed'] as bool?,
        loading: false,
      ),
    );
    // حالة الفرع قد تتغير (مثلًا بدء التشغيل التدريجي من الويب): حدّثها إن توفر اتصال.
    await _sync.refreshOperationState();
    final fresh = await _sync.operationState();
    if (isClosed) return;
    emit(state.copyWith(mode: _mode(fresh), salesAllowed: fresh?['sales_allowed'] as bool?));
  }

  static BranchMode _mode(Map<String, Object?>? op) => BranchMode.parse(op?['mode']);

  Future<List<Party>> searchSuppliers(String query) => _reference.suppliers(query: query);

  Future<void> submit(StockEntryDraft draft) async {
    final error = draft.validate();
    if (error != null) return emit(state.copyWith(error: error));
    final session = _session.current;
    if (session == null) return;
    emit(state.copyWith(saving: true));
    await _entries.submit(session, draft);
    if (!isClosed) emit(state.copyWith(saving: false, saved: true));
  }
}
