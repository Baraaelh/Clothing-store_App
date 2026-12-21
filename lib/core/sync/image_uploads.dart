import 'dart:typed_data';

import 'package:equatable/equatable.dart';
import 'package:sqflite/sqflite.dart';

import '../database/app_database.dart';
import '../database/schema.dart';

/// صورة لون بانتظار الرفع (أو فشلت).
class PendingImage extends Equatable {
  const PendingImage({
    required this.id,
    required this.operationUuid,
    required this.userId,
    required this.branchId,
    required this.colorId,
    required this.productName,
    required this.fileName,
    required this.bytes,
    required this.status,
    required this.attempts,
    this.productOperationUuid,
    this.productId,
    this.colorName,
    this.errorMessage,
  });

  factory PendingImage.fromDb(Map<String, Object?> r) => PendingImage(
    id: r['id']! as int,
    operationUuid: r['operation_uuid']! as String,
    userId: r['user_id']! as int,
    branchId: r['branch_id']! as int,
    productOperationUuid: r['product_operation_uuid'] as String?,
    productId: r['product_id'] as int?,
    colorId: r['color_id']! as int,
    productName: r['product_name']! as String,
    colorName: r['color_name'] as String?,
    fileName: r['file_name']! as String,
    bytes: r['bytes']! as Uint8List,
    status: r['status']! as String,
    errorMessage: r['error_message'] as String?,
    attempts: r['attempts']! as int,
  );

  final int id;

  /// ثابت منذ الإنشاء: إعادة الرفع بنفس المعرف ترجع already_applied بدل صورة ثانية.
  final String operationUuid;
  final int userId;
  final int branchId;

  /// عملية `product.create` التي يُنتظر قبولها لمعرفة رقم المنتج على السيرفر.
  final String? productOperationUuid;
  final int? productId;
  final int colorId;
  final String productName;
  final String? colorName;
  final String fileName;
  final Uint8List bytes;
  final String status;
  final String? errorMessage;
  final int attempts;

  String get label => colorName == null ? productName : '$productName — $colorName';

  @override
  List<Object?> get props => [id, operationUuid, status, productId, errorMessage, attempts];
}

/// طابور صور الألوان: تُحفظ محليًا مع المستند، وتُرفع بعد قبول المنتج.
class ImageUploadStore {
  ImageUploadStore(this._appDb);

  final AppDatabase _appDb;

  Future<void> enqueue(
    DatabaseExecutor txn, {
    required String operationUuid,
    required int userId,
    required int branchId,
    required int colorId,
    required String productName,
    required String fileName,
    required Uint8List bytes,
    String? productOperationUuid,
    int? productId,
    String? colorName,
  }) async {
    assert(productOperationUuid != null || productId != null);
    await txn.insert(Tables.pendingImages, {
      'operation_uuid': operationUuid,
      'user_id': userId,
      'branch_id': branchId,
      'product_operation_uuid': productOperationUuid,
      'product_id': productId,
      'color_id': colorId,
      'product_name': productName,
      'color_name': colorName,
      'file_name': fileName,
      'bytes': bytes,
      'status': ImageUploadStatus.pending,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  Future<List<PendingImage>> list({required int userId, required List<String> statuses, int? branchId}) async {
    final db = await _appDb.database;
    final rows = await db.query(
      Tables.pendingImages,
      where:
          'user_id = ? AND status IN (${List.filled(statuses.length, '?').join(',')})'
          '${branchId == null ? '' : ' AND branch_id = ?'}',
      whereArgs: [userId, ...statuses, ?branchId],
      orderBy: 'id',
    );
    return rows.map(PendingImage.fromDb).toList();
  }

  /// صور بانتظار الرفع لمنتج (لعرضها قبل وصولها من السيرفر).
  Future<Set<int>> pendingColors({int? productId, String? productOperationUuid}) async {
    final db = await _appDb.database;
    final rows = await db.query(
      Tables.pendingImages,
      columns: ['color_id'],
      where: "status = 'pending' AND ${productId != null ? 'product_id = ?' : 'product_operation_uuid = ?'}",
      whereArgs: [productId ?? productOperationUuid],
    );
    return {for (final r in rows) r['color_id']! as int};
  }

  Future<void> markDone(int id) =>
      _set(id, {'status': ImageUploadStatus.done, 'error_message': null, 'bytes': Uint8List(0)});

  Future<void> markFailed(int id, String message) =>
      _set(id, {'status': ImageUploadStatus.failed, 'error_message': message});

  Future<void> setProduct(int id, int productId) => _set(id, {'product_id': productId});

  Future<void> markRetry(int id, String message) async {
    final db = await _appDb.database;
    await db.rawUpdate('UPDATE ${Tables.pendingImages} SET attempts = attempts + 1, error_message = ? WHERE id = ?', [
      message,
      id,
    ]);
  }

  /// إعادة محاولة صورة فاشلة (مثلًا بعد حذف الصورة القديمة من الويب).
  Future<void> retry(int id) => _set(id, {'status': ImageUploadStatus.pending, 'error_message': null});

  Future<void> remove(int id) async {
    final db = await _appDb.database;
    await db.delete(Tables.pendingImages, where: 'id = ?', whereArgs: [id]);
  }

  Future<void> _set(int id, Map<String, Object?> values) async {
    final db = await _appDb.database;
    await db.update(Tables.pendingImages, values, where: 'id = ?', whereArgs: [id]);
  }
}
