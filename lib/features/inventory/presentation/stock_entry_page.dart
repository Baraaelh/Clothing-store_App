import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/theme.dart';
import '../../../core/data/reference_data.dart';
import '../../../core/di/injection.dart';
import '../../../core/session/session_manager.dart';
import '../../../core/utils/money.dart';
import '../../../core/widgets/party_picker.dart';
import '../../../core/widgets/ui.dart';
import '../domain/stock_entry.dart';
import 'inventory_cubit.dart';

/// استلام بضاعة من مورد (فاتورة شراء) أو إدخال بضاعة أول المدة بنفس نموذج الويب.
class StockEntryPage extends StatefulWidget {
  const StockEntryPage({super.key});

  static Future<void> open(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => BlocProvider(
        create: (_) => StockEntryCubit(sl(), sl(), sl(), sl(), sl())..load(),
        child: const StockEntryPage(),
      ),
    ),
  );

  @override
  State<StockEntryPage> createState() => _StockEntryPageState();
}

/// سطر في الجدول مع حقول قابلة للتعديل.
class _Line {
  _Line.existing(StockLine stock)
    : base = StockEntryRow(variant: stock.variant, productName: stock.productName, quantity: 1, unitCost: 0),
      qty = TextEditingController(text: '1'),
      cost = TextEditingController(
        text: stock.variant.averageCost == null || stock.variant.averageCost == 0
            ? ''
            : Money.toDecimalString(stock.variant.averageCost!),
      ),
      price = TextEditingController(text: Money.toDecimalString(stock.variant.price)),
      minPrice = TextEditingController();

  _Line.created(this.base, {required int qty, required int? cost, required int? price, required int? minPrice})
    : qty = TextEditingController(text: '$qty'),
      cost = TextEditingController(text: cost == null ? '' : Money.toDecimalString(cost)),
      price = TextEditingController(text: price == null ? '' : Money.toDecimalString(price)),
      minPrice = TextEditingController(text: minPrice == null ? '' : Money.toDecimalString(minPrice));

  final StockEntryRow base;
  final TextEditingController qty;
  final TextEditingController cost;
  final TextEditingController price;
  final TextEditingController minPrice;

  StockEntryRow row() => StockEntryRow(
    variant: base.variant,
    product: base.product,
    colorId: base.colorId,
    sizeId: base.sizeId,
    colorName: base.colorName,
    sizeName: base.sizeName,
    productName: base.productName,
    quantity: int.tryParse(qty.text.trim()) ?? 0,
    unitCost: _money(cost.text),
    price: base.isNew ? _money(price.text) : base.variant!.price,
    minPrice: minPrice.text.trim().isEmpty ? null : _money(minPrice.text),
  );

  void dispose() {
    for (final c in [qty, cost, price, minPrice]) {
      c.dispose();
    }
  }
}

int _money(String t) => Money.fromDecimal(num.tryParse(t.trim()) ?? 0);

class _StockEntryPageState extends State<StockEntryPage> {
  late StockEntryKind _kind = (sl<SessionManager>().current?.canPurchase ?? false)
      ? StockEntryKind.purchase
      : StockEntryKind.opening;
  Party? _supplier;
  PaymentAccount? _account;
  final _invoice = TextEditingController();
  final _payment = TextEditingController();
  final _notes = TextEditingController();
  final _evidence = TextEditingController();
  DateTime _openingDate = DateTime.now();
  DateTime _invoiceDate = DateTime.now();
  // دقيقة للخلف: السيرفر يرفض وقت جرد بعد وقته الحالي (فرق الساعة بين الجهاز والسيرفر).
  DateTime _countedAt = DateTime.now().subtract(const Duration(minutes: 1));
  bool _confirmed = false;
  final List<_Line> _lines = [];
  int _productSeq = 0;

  @override
  void dispose() {
    for (final c in [_invoice, _payment, _notes, _evidence]) {
      c.dispose();
    }
    for (final l in _lines) {
      l.dispose();
    }
    super.dispose();
  }

  StockEntryDraft _draft(StockEntryState state) => StockEntryDraft(
    kind: _kind,
    supplier: _supplier,
    invoiceNumber: _invoice.text,
    initialPayment: _money(_payment.text),
    account: _account,
    notes: _notes.text,
    invoiceDate: _invoiceDate,
    openingDate: _openingDate,
    progressive: state.progressive,
    declaration: state.progressive
        ? OpeningDeclaration(countedAt: _countedAt, evidence: _evidence.text, confirmed: _confirmed)
        : null,
    rows: [for (final l in _lines) l.row()],
  );

  void _setKind(StockEntryKind kind) => setState(() => _kind = kind);

  @override
  Widget build(BuildContext context) {
    final session = sl<SessionManager>().current;
    return BlocConsumer<StockEntryCubit, StockEntryState>(
      listener: (context, state) {
        if (state.error != null) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(SnackBar(content: Text(state.error!), backgroundColor: AppColors.danger));
        }
        if (state.saved) {
          Navigator.of(context).pop();
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('حُفظ المستند. الكميات تظهر في الويب والتطبيق بعد اعتماد السيرفر والمزامنة.')),
          );
        }
      },
      builder: (context, state) {
        final cubit = context.read<StockEntryCubit>();
        final draft = _draft(state);
        final kinds = [
          if (session?.canPurchase ?? false) StockEntryKind.purchase,
          if (state.openingAllowed && state.mode != BranchMode.full) StockEntryKind.opening,
        ];
        if (!kinds.contains(_kind) && kinds.isNotEmpty) _kind = kinds.first;
        final opening = _kind == StockEntryKind.opening;
        return Scaffold(
          appBar: AppBar(title: Text(opening ? 'إدخال البضاعة الافتتاحية' : 'استلام بضاعة')),
          bottomNavigationBar: kinds.isEmpty
              ? null
              : SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: FilledButton(
                      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
                      onPressed: state.saving ? null : () => cubit.submit(draft),
                      child: Text(
                        opening
                            ? 'اعتماد البضاعة (${_lines.length} صنف • ${Money.format(draft.total)})'
                            : 'حفظ (${Money.format(draft.total)})',
                      ),
                    ),
                  ),
                ),
          body: state.loading
              ? const Center(child: CircularProgressIndicator())
              : kinds.isEmpty
              ? const EmptyState(
                  icon: Icons.lock_outline,
                  title: 'لا يمكن إدخال بضاعة هنا',
                  message: 'لا تملك صلاحية إدخال بضاعة في هذا الفرع، أو فترة الإعداد مغلقة.',
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  children: [
                    if (kinds.length > 1) ...[
                      SegmentedButton<StockEntryKind>(
                        segments: const [
                          ButtonSegment(value: StockEntryKind.purchase, label: Text('فاتورة شراء')),
                          ButtonSegment(value: StockEntryKind.opening, label: Text('بضاعة أول المدة')),
                        ],
                        selected: {_kind},
                        onSelectionChanged: (s) => _setKind(s.first),
                      ),
                      const SizedBox(height: 14),
                    ],
                    if (opening) ..._openingHeader(context, state) else ..._purchaseHeader(context, cubit),
                    const SizedBox(height: 18),
                    _sectionTitle(context, opening ? '1. إضافة الأصناف' : 'الأصناف'),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => _pickVariant(context, state.variants),
                            icon: const Icon(Icons.search),
                            label: const Text('منتج موجود'),
                          ),
                        ),
                        if (state.canCreateProducts) ...[
                          const SizedBox(width: 8),
                          Expanded(
                            child: FilledButton.tonalIcon(
                              onPressed: () => _newProduct(context, state),
                              icon: const Icon(Icons.add),
                              label: const Text('منتج جديد'),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (opening) ...[const SizedBox(height: 18), _sectionTitle(context, '2. الأصناف المدخلة')],
                    if (_lines.isEmpty)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Text(
                          'لم تُضف أصناف بعد',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppColors.muted),
                        ),
                      ),
                    for (final (i, line) in _lines.indexed) _lineCard(context, state, i, line, opening),
                    if (!opening) ..._purchasePayment(state, draft),
                    if (opening && _lines.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Text(
                          'سعر الصنف الموجود يبقى كما هو في بقية الفروع. الاعتماد يضيف البضاعة للمخزون '
                          'ولا ينشئ فاتورة شراء أو دينًا أو حركة صندوق.',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.muted),
                        ),
                      ),
                  ],
                ),
        );
      },
    );
  }

  Widget _sectionTitle(BuildContext context, String text) =>
      Text(text, style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700));

  List<Widget> _purchaseHeader(BuildContext context, StockEntryCubit cubit) => [
    PartyField(
      label: 'المورد',
      icon: Icons.local_shipping_outlined,
      value: _supplier,
      search: cubit.searchSuppliers,
      onChanged: (p) => setState(() => _supplier = p),
    ),
    const SizedBox(height: 12),
    TextField(
      controller: _invoice,
      maxLength: 100,
      decoration: const InputDecoration(labelText: 'رقم فاتورة المورد (اختياري)', counterText: ''),
    ),
    const SizedBox(height: 12),
    InkWell(
      onTap: () async {
        final today = DateTime.now();
        final picked = await showDatePicker(
          context: context,
          initialDate: _invoiceDate.isAfter(today) ? today : _invoiceDate,
          firstDate: DateTime(today.year - 5),
          lastDate: today,
        );
        if (picked != null) setState(() => _invoiceDate = picked);
      },
      child: InputDecorator(
        decoration: const InputDecoration(labelText: 'تاريخ الفاتورة', prefixIcon: Icon(Icons.event)),
        child: Text(_fmtDate(_invoiceDate)),
      ),
    ),
    if (!_isToday(_invoiceDate))
      const Padding(
        padding: EdgeInsets.only(top: 6),
        child: Text(
          'تاريخ سابق: يرفضه السيرفر إن كانت للأصناف حركات مخزون أحدث (نفس قاعدة الويب).',
          style: TextStyle(color: AppColors.warning, fontSize: 12),
        ),
      ),
    const SizedBox(height: 12),
    TextField(
      controller: _notes,
      maxLength: 2000,
      decoration: const InputDecoration(labelText: 'ملاحظات (اختياري)', counterText: ''),
    ),
  ];

  List<Widget> _openingHeader(BuildContext context, StockEntryState state) {
    final today = DateTime.now();
    return [
      _modeBanner(state),
      const SizedBox(height: 12),
      if (state.progressive)
        InputDecorator(
          decoration: const InputDecoration(labelText: 'تاريخ الرصيد', prefixIcon: Icon(Icons.event)),
          child: Text('${_fmtDate(today)} (اليوم)'),
        )
      else
        InkWell(
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: _openingDate.isAfter(today) ? today : _openingDate,
              firstDate: DateTime(today.year - 5),
              lastDate: today,
            );
            if (picked != null) setState(() => _openingDate = picked);
          },
          child: InputDecorator(
            decoration: const InputDecoration(labelText: 'تاريخ الرصيد', prefixIcon: Icon(Icons.event)),
            child: Text(_fmtDate(_openingDate)),
          ),
        ),
      const SizedBox(height: 12),
      TextField(
        controller: _notes,
        maxLength: 2000,
        decoration: const InputDecoration(
          labelText: 'ملاحظات (اختياري)',
          hintText: 'مثال: جرد البضاعة عند بدء العمل',
          counterText: '',
        ),
      ),
      if (state.progressive) ...[
        const SizedBox(height: 12),
        _declaration(context),
        const SizedBox(height: 6),
        Text(
          'مهم: زامن هذا الإدخال اليوم وأنت متصل. السيرفر يقبل إثبات البضاعة القديمة بتاريخ يوم الجرد نفسه فقط.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.warning),
        ),
      ],
    ];
  }

  Widget _modeBanner(StockEntryState state) {
    final (tone, icon, text) = switch (state.mode) {
      BranchMode.setup => (
        PillTone.accent,
        Icons.info_outline,
        state.salesAllowed == false
            ? 'الفرع في فترة الإعداد. سجّل بضاعتك الموجودة بدون فاتورة شراء. البيع يبدأ بعد تفعيل التشغيل من الويب.'
            : 'الفرع في فترة الإعداد. سجّل بضاعتك الموجودة بدون فاتورة شراء.',
      ),
      BranchMode.progressive => (
        PillTone.warning,
        Icons.fact_check_outlined,
        'الفرع في التشغيل التدريجي: سجّل فقط البضاعة القديمة التي وجدتها الآن، مع وقت الجرد ومرجع يثبت مصدرها.',
      ),
      BranchMode.full => (PillTone.neutral, Icons.lock_outline, 'أُغلقت فترة الإعداد. استخدم فاتورة شراء.'),
      BranchMode.unknown => (
        PillTone.neutral,
        Icons.cloud_off_outlined,
        'لم تصل حالة الفرع من السيرفر بعد. اتصل بالإنترنت وزامن ليُطبق نفس شروط الويب.',
      ),
    };
    final colors = switch (tone) {
      PillTone.warning => (const Color(0xFFFFF0D9), AppColors.warning),
      PillTone.accent => (AppColors.accentSoft, AppColors.onAccent),
      _ => (const Color(0xFFF1EDE5), AppColors.muted),
    };
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: colors.$1, borderRadius: BorderRadius.circular(AppRadius.field)),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, color: colors.$2, size: 20),
          const SizedBox(width: 8),
          Expanded(child: Text(text, style: const TextStyle(height: 1.5))),
        ],
      ),
    );
  }

  Widget _declaration(BuildContext context) => AppCard(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text('إثبات بضاعة قديمة لم تُسجل', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        InkWell(
          onTap: () async {
            final t = await showTimePicker(context: context, initialTime: TimeOfDay.fromDateTime(_countedAt));
            if (t == null) return;
            final now = DateTime.now();
            setState(() => _countedAt = DateTime(now.year, now.month, now.day, t.hour, t.minute));
          },
          child: InputDecorator(
            decoration: const InputDecoration(labelText: 'وقت جرد البضاعة الآن', prefixIcon: Icon(Icons.schedule)),
            child: Text(
              '${_fmtDate(_countedAt)}  ${_countedAt.hour.toString().padLeft(2, '0')}:${_countedAt.minute.toString().padLeft(2, '0')}',
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _evidence,
          maxLines: 3,
          minLines: 2,
          maxLength: 2000,
          onChanged: (_) => setState(() {}),
          decoration: const InputDecoration(
            labelText: 'مرجع إثبات البضاعة القديمة',
            hintText: 'مثال: جرد الرف الخلفي؛ البضاعة مملوكة قبل بدء استخدام النظام ولم تُسجل',
            counterText: '',
          ),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          value: _confirmed,
          onChanged: (v) => setState(() => _confirmed = v ?? false),
          title: const Text(
            'أؤكد أن هذه الكميات موجودة فعليًا ومملوكة قبل بدء استخدام النظام، ولم تُثبت سابقًا في افتتاح أو شراء أو مرتجع.',
            style: TextStyle(fontSize: 13, height: 1.5),
          ),
        ),
      ],
    ),
  );

  Widget _lineCard(BuildContext context, StockEntryState state, int i, _Line line, bool opening) {
    final base = line.base;
    final canMin = sl<SessionManager>().current?.canManageMinimumPrice ?? false;
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: AppCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                InitialAvatar(base.productName, size: 38),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(base.productName, style: const TextStyle(fontWeight: FontWeight.w700)),
                      Text(
                        [
                          base.label,
                          if (base.product?.categoryName != null) base.product!.categoryName!,
                          if (base.variant != null) base.variant!.sku,
                          if (base.product?.code?.isNotEmpty ?? false) base.product!.code!,
                        ].join(' • '),
                        style: const TextStyle(color: AppColors.muted, fontSize: 12),
                      ),
                    ],
                  ),
                ),
                if (base.isNew)
                  const StatusPill('جديد', tone: PillTone.accent)
                else if (base.recorded > 0)
                  StatusPill('الرصيد ${base.recorded}'),
                IconButton(
                  tooltip: 'حذف',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: () => setState(() => _lines.removeAt(i).dispose()),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(child: _num(line.qty, 'الكمية')),
                const SizedBox(width: 8),
                Expanded(child: _num(line.cost, 'تكلفة الوحدة ₪', decimal: true)),
                if (opening || base.isNew) ...[
                  const SizedBox(width: 8),
                  Expanded(child: _num(line.price, 'سعر البيع ₪', decimal: true, enabled: base.isNew)),
                ],
              ],
            ),
            if (base.isNew && canMin) ...[
              const SizedBox(height: 8),
              _num(line.minPrice, 'الحد الأدنى للبيع ₪ (اختياري)', decimal: true),
            ],
            if (opening && state.progressive && base.recorded > 0) ...[
              const SizedBox(height: 8),
              const Text(
                'عليه رصيد مسجل: الزيادة تُسجل بفاتورة شراء، أو بالجرد الفعلي من الويب.',
                style: TextStyle(color: AppColors.danger, fontSize: 12),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _num(TextEditingController c, String label, {bool decimal = false, bool enabled = true}) => TextField(
    controller: c,
    enabled: enabled,
    keyboardType: decimal ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.number,
    decoration: InputDecoration(labelText: label, isDense: true),
    onChanged: (_) => setState(() {}),
  );

  List<Widget> _purchasePayment(StockEntryState state, StockEntryDraft draft) => [
    const SizedBox(height: 16),
    TextField(
      controller: _payment,
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
      decoration: const InputDecoration(labelText: 'دفعة للمورد الآن (₪، اختياري)'),
      onChanged: (_) => setState(() {}),
    ),
    if (_money(_payment.text) > 0) ...[
      const SizedBox(height: 12),
      DropdownButtonFormField<PaymentAccount>(
        initialValue: _account,
        decoration: const InputDecoration(labelText: 'الدفع من حساب'),
        items: [for (final a in state.accounts) DropdownMenuItem(value: a, child: Text('${a.name} (${a.typeLabel})'))],
        onChanged: (a) => setState(() => _account = a),
      ),
    ],
    const SizedBox(height: 8),
    Text('المتبقي للمورد: ${Money.format((draft.total - draft.initialPayment).clamp(0, draft.total))}'),
  ];

  Future<void> _pickVariant(BuildContext context, List<StockLine> variants) async {
    final picked = await showModalBottomSheet<StockLine>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _VariantSearch(variants: variants),
    );
    if (picked != null && !_lines.any((l) => l.base.variant?.id == picked.variant.id)) {
      setState(() => _lines.add(_Line.existing(picked)));
    }
  }

  Future<void> _newProduct(BuildContext context, StockEntryState state) async {
    final canMin = sl<SessionManager>().current?.canManageMinimumPrice ?? false;
    final result = await showModalBottomSheet<_NewProductResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) =>
          _NewProductSheet(categories: state.categories, colors: state.colors, sizes: state.sizes, canMinimum: canMin),
    );
    if (result == null) return;
    final spec = NewProductSpec(
      key: 'p${_productSeq++}',
      name: result.name,
      code: result.code,
      categoryId: result.category.id,
      categoryName: result.category.name,
      images: result.images,
    );
    setState(() {
      for (final color in result.colors) {
        for (final size in result.sizes) {
          _lines.add(
            _Line.created(
              StockEntryRow(
                product: spec,
                productName: spec.name,
                colorId: color.id,
                sizeId: size.id,
                colorName: color.name,
                sizeName: size.name,
                quantity: 0,
                unitCost: 0,
              ),
              qty: result.qty,
              cost: result.cost,
              price: result.price,
              minPrice: result.minPrice,
            ),
          );
        }
      }
    });
  }

  static bool _isToday(DateTime d) {
    final n = DateTime.now();
    return d.year == n.year && d.month == n.month && d.day == n.day;
  }

  static String _fmtDate(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

class _NewProductResult {
  const _NewProductResult({
    required this.name,
    required this.code,
    required this.category,
    required this.colors,
    required this.sizes,
    required this.qty,
    required this.cost,
    required this.price,
    required this.minPrice,
    required this.images,
  });

  final Map<int, ColorImage> images;
  final String name;
  final String? code;
  final NamedRef category;
  final List<NamedRef> colors;
  final List<NamedRef> sizes;
  final int qty;
  final int? cost;
  final int? price;
  final int? minPrice;
}

/// منتج جديد بنفس حقول الويب: الاسم، الكود، التصنيف، الألوان، المقاسات، الكمية لكل تركيبة، التكلفة، السعر.
class _NewProductSheet extends StatefulWidget {
  const _NewProductSheet({
    required this.categories,
    required this.colors,
    required this.sizes,
    required this.canMinimum,
  });

  final List<NamedRef> categories;
  final List<NamedRef> colors;
  final List<NamedRef> sizes;
  final bool canMinimum;

  @override
  State<_NewProductSheet> createState() => _NewProductSheetState();
}

class _NewProductSheetState extends State<_NewProductSheet> {
  final _name = TextEditingController();
  final _code = TextEditingController();
  final _qty = TextEditingController();
  final _cost = TextEditingController();
  final _price = TextEditingController();
  final _min = TextEditingController();
  NamedRef? _category;
  final Set<int> _colors = {};
  final Set<int> _sizes = {};
  final Map<int, ColorImage> _images = {};
  String? _error;

  /// صورة اللون (اختيارية) كما في قسم "صور الألوان" بالويب.
  Future<void> _pickImage(int colorId) async {
    final source = await showModalBottomSheet<ImageSource>(
      context: context,
      showDragHandle: true,
      builder: (_) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_camera_outlined),
              title: const Text('الكاميرا'),
              onTap: () => Navigator.pop(context, ImageSource.camera),
            ),
            ListTile(
              leading: const Icon(Icons.photo_library_outlined),
              title: const Text('المعرض'),
              onTap: () => Navigator.pop(context, ImageSource.gallery),
            ),
            if (_images.containsKey(colorId))
              ListTile(
                leading: const Icon(Icons.delete_outline, color: AppColors.danger),
                title: const Text('إزالة الصورة'),
                onTap: () {
                  setState(() => _images.remove(colorId));
                  Navigator.pop(context);
                },
              ),
          ],
        ),
      ),
    );
    if (source == null) return;
    try {
      final file = await ImagePicker().pickImage(source: source, maxWidth: 1600, maxHeight: 1600, imageQuality: 85);
      if (file == null) return;
      final bytes = await file.readAsBytes();
      if (bytes.length > ColorImage.maxBytes) {
        return setState(() => _error = 'حجم الصورة أكبر من 4 ميجابايت');
      }
      final ext = file.name.toLowerCase().split('.').last;
      final name = ['jpg', 'jpeg', 'png', 'webp'].contains(ext) ? file.name : 'color-$colorId.jpg';
      setState(() {
        _images[colorId] = ColorImage(bytes: bytes, fileName: name);
        _error = null;
      });
    } on Exception {
      setState(() => _error = 'تعذر فتح الصورة. تأكد من إذن الكاميرا أو المعرض.');
    }
  }

  Widget _colorImages() {
    final selected = [
      for (final c in widget.colors)
        if (_colors.contains(c.id)) c,
    ];
    if (selected.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 16),
        const Text('صور الألوان (اختياري)', style: TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        const Text(
          'صورة لكل لون تظهر مع كل مقاساته. تُرفع تلقائيًا بعد اعتماد المنتج على السيرفر.',
          style: TextStyle(color: AppColors.muted, fontSize: 12),
        ),
        const SizedBox(height: 8),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final c in selected)
              InkWell(
                onTap: () => _pickImage(c.id),
                borderRadius: BorderRadius.circular(AppRadius.field),
                child: Column(
                  children: [
                    Container(
                      width: 76,
                      height: 76,
                      clipBehavior: Clip.antiAlias,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(AppRadius.field),
                        border: Border.all(color: AppColors.line),
                        color: AppColors.background,
                      ),
                      child: _images[c.id] == null
                          ? const Icon(Icons.add_a_photo_outlined, color: AppColors.muted)
                          : Image.memory(_images[c.id]!.bytes, fit: BoxFit.cover),
                    ),
                    const SizedBox(height: 4),
                    SizedBox(
                      width: 76,
                      child: Text(c.name, textAlign: TextAlign.center, maxLines: 1, overflow: TextOverflow.ellipsis),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ],
    );
  }

  @override
  void dispose() {
    for (final c in [_name, _code, _qty, _cost, _price, _min]) {
      c.dispose();
    }
    super.dispose();
  }

  int? _amount(TextEditingController c) => c.text.trim().isEmpty ? null : _money(c.text);

  void _submit() {
    final name = _name.text.trim();
    final code = _code.text.trim().toUpperCase();
    final qty = _qty.text.trim().isEmpty ? 1 : int.tryParse(_qty.text.trim());
    final error = switch (null) {
      _ when name.isEmpty => 'اكتب اسم المنتج',
      _ when code.isNotEmpty && !RegExp(r'^[A-Z0-9_-]+$').hasMatch(code) =>
        'كود المنتج يقبل أحرفًا إنجليزية وأرقامًا وشرطة أو شرطة سفلية',
      _ when _category == null => 'اختر التصنيف',
      _ when _colors.isEmpty => 'اختر لونًا واحدًا على الأقل',
      _ when _sizes.isEmpty => 'اختر مقاسًا واحدًا على الأقل',
      _ when qty == null || qty < 1 => 'الكمية لكل تركيبة يجب أن تكون 1 أو أكثر',
      _ when _colors.length * _sizes.length > 100 => 'الحد الأقصى 100 تركيبة لون ومقاس للمنتج الواحد',
      _ => null,
    };
    if (error != null) return setState(() => _error = error);
    Navigator.pop(
      context,
      _NewProductResult(
        name: name,
        code: code.isEmpty ? null : code,
        category: _category!,
        colors: [
          for (final c in widget.colors)
            if (_colors.contains(c.id)) c,
        ],
        sizes: [
          for (final s in widget.sizes)
            if (_sizes.contains(s.id)) s,
        ],
        qty: qty!,
        cost: _amount(_cost),
        price: _amount(_price),
        minPrice: widget.canMinimum ? _amount(_min) : null,
        images: {
          for (final e in _images.entries)
            if (_colors.contains(e.key)) e.key: e.value,
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final combos = _colors.length * _sizes.length;
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.88,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          children: [
            Text('منتج جديد', style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            Expanded(
              child: ListView(
                children: [
                  TextField(
                    controller: _name,
                    maxLength: 200,
                    decoration: const InputDecoration(
                      labelText: 'اسم المنتج',
                      hintText: 'مثال: قميص قطني',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _code,
                    maxLength: 50,
                    textDirection: TextDirection.ltr,
                    textCapitalization: TextCapitalization.characters,
                    decoration: const InputDecoration(
                      labelText: 'كود المنتج',
                      hintText: 'اختياري للمنتج الجديد',
                      counterText: '',
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<NamedRef>(
                    initialValue: _category,
                    decoration: const InputDecoration(labelText: 'التصنيف'),
                    items: [for (final c in widget.categories) DropdownMenuItem(value: c, child: Text(c.name))],
                    onChanged: (c) => setState(() => _category = c),
                  ),
                  const SizedBox(height: 16),
                  _chips('الألوان', widget.colors, _colors, showHex: true),
                  _colorImages(),
                  const SizedBox(height: 12),
                  _chips('المقاسات', widget.sizes, _sizes),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(child: _field(_qty, 'الكمية لكل تركيبة', hint: '1')),
                      const SizedBox(width: 8),
                      Expanded(child: _field(_cost, 'تكلفة الوحدة ₪', decimal: true)),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(child: _field(_price, 'سعر البيع ₪', decimal: true)),
                      if (widget.canMinimum) ...[
                        const SizedBox(width: 8),
                        Expanded(child: _field(_min, 'الحد الأدنى للبيع ₪', decimal: true, hint: 'اختياري')),
                      ],
                    ],
                  ),
                  if (_error != null)
                    Padding(
                      padding: const EdgeInsets.only(top: 12),
                      child: Text(_error!, style: const TextStyle(color: AppColors.danger)),
                    ),
                ],
              ),
            ),
            SafeArea(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: FilledButton(
                  style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(50)),
                  onPressed: _submit,
                  child: Text(combos == 0 ? 'إضافة التركيبات للجدول' : 'إضافة $combos تركيبة للجدول'),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _field(TextEditingController c, String label, {bool decimal = false, String? hint}) => TextField(
    controller: c,
    keyboardType: decimal ? const TextInputType.numberWithOptions(decimal: true) : TextInputType.number,
    decoration: InputDecoration(labelText: label, hintText: hint),
  );

  Widget _chips(String title, List<NamedRef> items, Set<int> selected, {bool showHex = false}) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
      const SizedBox(height: 6),
      if (items.isEmpty)
        const Text('لا توجد خيارات. زامن أولًا أو أضفها من الويب.', style: TextStyle(color: AppColors.muted)),
      Wrap(
        spacing: 6,
        runSpacing: 6,
        children: [
          for (final item in items)
            FilterChip(
              label: Text(item.name),
              avatar: showHex && item.hex != null ? CircleAvatar(backgroundColor: _hex(item.hex!), radius: 8) : null,
              selected: selected.contains(item.id),
              onSelected: (v) => setState(() => v ? selected.add(item.id) : selected.remove(item.id)),
            ),
        ],
      ),
    ],
  );

  static Color? _hex(String hex) {
    final v = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
    return v == null ? null : Color(0xFF000000 | v);
  }
}

class _VariantSearch extends StatefulWidget {
  const _VariantSearch({required this.variants});

  final List<StockLine> variants;

  @override
  State<_VariantSearch> createState() => _VariantSearchState();
}

class _VariantSearchState extends State<_VariantSearch> {
  String _q = '';

  @override
  Widget build(BuildContext context) {
    final q = _q.trim();
    final results = q.isEmpty
        ? widget.variants
        : widget.variants
              .where((l) => l.productName.contains(q) || l.variant.sku.toLowerCase().contains(q.toLowerCase()))
              .toList();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.75,
      child: Padding(
        padding: EdgeInsets.fromLTRB(16, 0, 16, MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          children: [
            TextField(
              autofocus: true,
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'ابحث بالاسم أو الكود'),
              onChanged: (v) => setState(() => _q = v),
            ),
            Expanded(
              child: ListView(
                children: [
                  for (final l in results)
                    ListTile(
                      title: Text(l.productName),
                      subtitle: Text('${l.variant.label} • ${l.variant.sku}'),
                      trailing: Text(l.variant.quantity == null ? 'بدون رصيد' : 'الرصيد ${l.variant.quantity}'),
                      onTap: () => Navigator.pop(context, l),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
