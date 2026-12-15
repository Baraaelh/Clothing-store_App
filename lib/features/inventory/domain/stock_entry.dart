import 'package:equatable/equatable.dart';

import '../../../core/data/reference_data.dart';
import '../../products/domain/product.dart';

enum StockEntryKind {
  /// فاتورة شراء من مورد (تُحفظ وتُعتمد على السيرفر مباشرة).
  purchase,

  /// بضاعة أول المدة (فقط قبل إغلاق فترة الإعداد في الفرع).
  opening,
}

/// منتج جديد يُدخل مع بضاعة أول المدة، بنفس حقول نموذج الويب:
/// الاسم، الكود (اختياري)، التصنيف. ألوانه ومقاساته في أسطر [StockEntryRow].
class NewProductSpec extends Equatable {
  const NewProductSpec({required this.key, required this.name, required this.categoryId, this.categoryName, this.code});

  /// مفتاح محلي يجمع أسطر المنتج نفسه.
  final String key;
  final String name;
  final String? code;
  final int categoryId;
  final String? categoryName;

  @override
  List<Object?> get props => [key, name, code, categoryId, categoryName];
}

/// سطر إدخال: صنف موجود ([variant]) أو تركيبة لون/مقاس لمنتج جديد ([product]).
class StockEntryRow extends Equatable {
  const StockEntryRow({
    required this.productName,
    required this.quantity,
    required this.unitCost,
    this.variant,
    this.product,
    this.colorId = 0,
    this.sizeId = 0,
    this.colorName,
    this.sizeName,
    this.price = 0,
    this.minPrice,
    this.physicalCount,
  }) : assert(variant != null || product != null);

  final VariantInfo? variant;
  final NewProductSpec? product;
  final int colorId;
  final int sizeId;
  final String? colorName;
  final String? sizeName;
  final String productName;
  final int quantity;

  /// تكلفة القطعة بالأغورة.
  final int unitCost;

  /// سعر البيع بالأغورة (للصنف الموجود يبقى سعره الحالي، كما في الويب).
  final int price;
  final int? minPrice;

  /// العدد الموجود فعليًا بعد الجرد (التشغيل التدريجي، لصنف له رصيد سابق).
  final int? physicalCount;

  bool get isNew => variant == null;

  /// الرصيد المسجل حاليًا للصنف الموجود في الفرع.
  int get recorded => variant?.quantity ?? 0;

  String get key => variant != null ? 'v${variant!.id}' : '${product!.key}:$colorId:$sizeId';

  String get label => variant?.label ?? [colorName, sizeName].whereType<String>().join(' / ');

  @override
  List<Object?> get props => [
    variant,
    product,
    colorId,
    sizeId,
    productName,
    quantity,
    unitCost,
    price,
    minPrice,
    physicalCount,
  ];
}

/// إثبات بضاعة قديمة لم تُسجل أثناء التشغيل التدريجي (نفس حقول الويب).
class OpeningDeclaration extends Equatable {
  const OpeningDeclaration({required this.countedAt, required this.evidence, required this.confirmed});

  final DateTime countedAt;
  final String evidence;
  final bool confirmed;

  @override
  List<Object?> get props => [countedAt, evidence, confirmed];
}

class StockEntryDraft extends Equatable {
  const StockEntryDraft({
    required this.kind,
    required this.rows,
    this.supplier,
    this.invoiceNumber,
    this.initialPayment = 0,
    this.account,
    this.notes,
    this.openingDate,
    this.progressive = false,
    this.declaration,
  });

  final StockEntryKind kind;
  final List<StockEntryRow> rows;
  final Party? supplier;
  final String? invoiceNumber;
  final int initialPayment;
  final PaymentAccount? account;
  final String? notes;

  /// تاريخ الرصيد (أثناء الإعداد). في التشغيل التدريجي يكون تاريخ اليوم دائمًا.
  final DateTime? openingDate;

  /// الفرع في وضع التشغيل التدريجي: الإدخال يحتاج [declaration].
  final bool progressive;
  final OpeningDeclaration? declaration;

  static const _maxMoney = 999999999; // 9,999,999.99 ₪
  static final _code = RegExp(r'^[A-Z0-9_-]+$');

  int get total => rows.fold(0, (s, r) => s + r.quantity * r.unitCost);

  String? validate({DateTime? now}) {
    final at = now ?? DateTime.now();
    if (rows.isEmpty) return 'أضف صنفًا واحدًا على الأقل';
    if (rows.length > 300) return 'يمكن حفظ 300 سطر كحد أقصى في المستند الواحد';
    final keys = <String>{};
    for (final (i, r) in rows.indexed) {
      final line = 'السطر ${i + 1} (${r.productName})';
      if (!keys.add(r.key)) return '$line: الصنف مكرر';
      if (r.quantity <= 0 || r.quantity > 1000000) return '$line: أدخل كمية صحيحة';
      if (r.unitCost < 0 || r.unitCost > _maxMoney) return '$line: تكلفة الوحدة غير صحيحة';
      if (kind == StockEntryKind.purchase) {
        if (r.isNew) return '$line: فاتورة الشراء للأصناف الموجودة فقط';
        continue;
      }
      if (r.price < 0 || r.price > _maxMoney) return '$line: سعر البيع غير صحيح';
      final p = r.product;
      if (p != null) {
        if (p.name.trim().isEmpty || p.name.trim().length > 200) return '$line: اكتب اسم المنتج';
        final code = p.code?.trim().toUpperCase() ?? '';
        if (code.isNotEmpty && (code.length > 50 || !_code.hasMatch(code))) {
          return 'كود المنتج يقبل أحرفًا إنجليزية وأرقامًا وشرطة أو شرطة سفلية';
        }
        if (r.price <= 0) return '$line: أدخل سعر البيع للتركيبة الجديدة';
      }
      if (progressive) {
        if (r.unitCost == 0) return '$line: تكلفة البضاعة القديمة مطلوبة';
        if (r.recorded > 0 && r.physicalCount != r.recorded + r.quantity) {
          return '$line: العدد الموجود فعليًا يجب أن يساوي الرصيد المسجل ${r.recorded} + الكمية الجديدة';
        }
      } else if (r.recorded > 0) {
        return '$line: هذا الصنف له رصيد سابق في الفرع؛ استخدم فاتورة شراء';
      }
    }
    if (kind == StockEntryKind.purchase) {
      if (supplier == null) return 'اختر المورد';
      if (initialPayment > total) return 'الدفعة أكبر من قيمة الفاتورة';
      if (initialPayment > 0 && account == null) return 'اختر الحساب الذي ستدفع منه';
      return null;
    }
    if (progressive) {
      final d = declaration;
      if (d == null || d.evidence.trim().length < 5) return 'اكتب مرجع إثبات البضاعة القديمة (5 أحرف على الأقل)';
      if (!d.confirmed) return 'أكّد أن الكميات موجودة فعليًا ومملوكة قبل بدء استخدام النظام';
      if (d.countedAt.isAfter(at.add(const Duration(minutes: 1)))) return 'وقت الجرد لا يكون بعد الوقت الحالي';
      if (!_sameDay(d.countedAt, at)) return 'وقت الجرد يجب أن يكون اليوم';
    } else {
      final date = openingDate;
      if (date == null) return 'اختر تاريخ الرصيد';
      if (DateTime(date.year, date.month, date.day).isAfter(DateTime(at.year, at.month, at.day))) {
        return 'تاريخ الرصيد الافتتاحي لا يمكن أن يكون في المستقبل';
      }
    }
    return null;
  }

  static bool _sameDay(DateTime a, DateTime b) => a.year == b.year && a.month == b.month && a.day == b.day;

  @override
  List<Object?> get props => [
    kind,
    rows,
    supplier,
    invoiceNumber,
    initialPayment,
    account,
    notes,
    openingDate,
    progressive,
    declaration,
  ];
}
