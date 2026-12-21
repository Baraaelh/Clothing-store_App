import 'dart:typed_data';

import 'package:equatable/equatable.dart';

import '../../../core/data/reference_data.dart';
import '../../products/domain/product.dart';

enum StockEntryKind {
  /// فاتورة شراء من مورد (تُحفظ وتُعتمد على السيرفر مباشرة).
  purchase,

  /// بضاعة أول المدة (فقط قبل إغلاق فترة الإعداد في الفرع).
  opening,
}

/// صورة لون اختارها المستخدم (تُرفع بعد قبول المنتج على السيرفر).
class ColorImage extends Equatable {
  const ColorImage({required this.bytes, required this.fileName});

  final Uint8List bytes;
  final String fileName;

  /// حد السيرفر: 4 ميجابايت.
  static const maxBytes = 4 * 1024 * 1024;

  @override
  List<Object?> get props => [fileName, bytes.length];
}

/// منتج جديد يُدخل مع بضاعة أول المدة أو فاتورة الشراء، بنفس حقول نموذج الويب:
/// الاسم، الكود (اختياري)، التصنيف، وصورة اختيارية لكل لون. ألوانه ومقاساته في أسطر [StockEntryRow].
class NewProductSpec extends Equatable {
  const NewProductSpec({
    required this.key,
    required this.name,
    required this.categoryId,
    this.categoryName,
    this.code,
    this.images = const {},
  });

  /// مفتاح محلي يجمع أسطر المنتج نفسه.
  final String key;
  final String name;
  final String? code;
  final int categoryId;
  final String? categoryName;

  /// صورة لكل لون (المفتاح رقم اللون)، مشتركة بين كل مقاساته كما في الويب.
  final Map<int, ColorImage> images;

  @override
  List<Object?> get props => [key, name, code, categoryId, categoryName, images];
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

  bool get isNew => variant == null;

  /// الرصيد المسجل حاليًا للصنف الموجود في الفرع.
  int get recorded => variant?.quantity ?? 0;

  String get key => variant != null ? 'v${variant!.id}' : '${product!.key}:$colorId:$sizeId';

  String get label => variant?.label ?? [colorName, sizeName].whereType<String>().join(' / ');

  @override
  List<Object?> get props => [variant, product, colorId, sizeId, productName, quantity, unitCost, price, minPrice];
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
    this.invoiceDate,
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

  /// تاريخ فاتورة الشراء (لا يتجاوز اليوم). الافتراضي اليوم.
  final DateTime? invoiceDate;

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
      if (r.price < 0 || r.price > _maxMoney) return '$line: سعر البيع غير صحيح';
      final p = r.product;
      if (p != null) {
        if (p.name.trim().isEmpty || p.name.trim().length > 200) return '$line: اكتب اسم المنتج';
        final code = p.code?.trim().toUpperCase() ?? '';
        if (code.isNotEmpty && (code.length > 50 || !_code.hasMatch(code))) {
          return 'كود المنتج يقبل أحرفًا إنجليزية وأرقامًا وشرطة أو شرطة سفلية';
        }
        if (r.price <= 0) return '$line: أدخل سعر البيع للتركيبة الجديدة';
        if (r.minPrice != null && r.minPrice! > r.price) return '$line: الحد الأدنى لا يتجاوز سعر البيع';
      }
      if (kind == StockEntryKind.purchase) continue;
      if (progressive) {
        if (r.unitCost == 0) return '$line: تكلفة البضاعة القديمة مطلوبة';
        // الصنف المسجل برصيد يحتاج "العدد الفعلي بعد الجرد"، وهذا الحقل لا يقبله السيرفر من الجوال بعد.
        if (r.recorded > 0) {
          return '$line: هذا الصنف عليه رصيد مسجل (${r.recorded}). سجّل الكمية الجديدة بفاتورة شراء، '
              'أو أدخل الجرد الفعلي من الويب';
        }
      } else if (r.recorded > 0) {
        return '$line: هذا الصنف له رصيد سابق في الفرع؛ استخدم فاتورة شراء';
      }
    }
    final products = <String>{for (final r in rows) ?r.product?.key};
    if (products.length > 50) return 'يمكن إضافة 50 منتجًا جديدًا كحد أقصى في المستند الواحد';
    for (final r in rows) {
      final n = rows.where((x) => x.product != null && x.product!.key == r.product?.key).length;
      if (n > 100) return 'المنتج ${r.productName}: الحد الأقصى 100 تركيبة لون ومقاس';
    }
    if (kind == StockEntryKind.purchase) {
      if (supplier == null) return 'اختر المورد';
      final date = invoiceDate;
      if (date != null && _day(date).isAfter(_day(at))) return 'تاريخ الفاتورة لا يمكن أن يكون في المستقبل';
      if ((notes?.length ?? 0) > 2000) return 'الملاحظات طويلة جدًا';
      if ((invoiceNumber?.trim().length ?? 0) > 100) return 'رقم فاتورة المورد طويل جدًا';
      if (initialPayment > total) return 'الدفعة أكبر من قيمة الفاتورة';
      if (initialPayment > 0 && account == null) return 'اختر الحساب الذي ستدفع منه';
      return null;
    }
    if (progressive) {
      final d = declaration;
      if (d == null || d.evidence.trim().length < 5) return 'اكتب مرجع إثبات البضاعة القديمة (5 أحرف على الأقل)';
      if (!d.confirmed) return 'أكّد أن الكميات موجودة فعليًا ومملوكة قبل بدء استخدام النظام';
      if (d.countedAt.isAfter(at)) return 'وقت الجرد لا يكون بعد الوقت الحالي';
      if (!_sameDay(d.countedAt, at)) return 'وقت الجرد يجب أن يكون اليوم';
    } else {
      final date = openingDate;
      if (date == null) return 'اختر تاريخ الرصيد';
      if (_day(date).isAfter(_day(at))) {
        return 'تاريخ الرصيد الافتتاحي لا يمكن أن يكون في المستقبل';
      }
    }
    return null;
  }

  static DateTime _day(DateTime d) => DateTime(d.year, d.month, d.day);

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
    invoiceDate,
    openingDate,
    progressive,
    declaration,
  ];
}
