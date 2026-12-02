import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import '../utils/firebase_map.dart';
import 'db_paths.dart';
import 'imagekit_service.dart';
import 'workspace.dart';

/// Rasm turi: yuvishdan oldingi yoki keyingi holat.
enum PhotoKind {
  before('before', 'Oldin', 'Yuvishdan oldingi holati'),
  after('after', 'Keyin', 'Yuvilgandan keyingi holati');

  const PhotoKind(this.key, this.label, this.hint);

  final String key;
  final String label;
  final String hint;

  static PhotoKind fromKey(String? key) =>
      key == after.key ? PhotoKind.after : PhotoKind.before;
}

/// Bitta xizmatga biriktirilgan rasm.
class ItemPhoto {
  const ItemPhoto({
    required this.id,
    required this.kind,
    required this.url,
    required this.fileId,
    required this.at,
    this.byName = '',
  });

  factory ItemPhoto.fromMap(String id, Map<dynamic, dynamic> map) => ItemPhoto(
        id: id,
        kind: PhotoKind.fromKey(map['kind'] as String?),
        url: map['url'] as String? ?? '',
        fileId: map['fileId'] as String? ?? '',
        at: (map['at'] as num?)?.toInt() ?? 0,
        byName: map['byName'] as String? ?? '',
      );

  final String id;
  final PhotoKind kind;
  final String url;
  final String fileId;
  final int at;
  final String byName;
}

/// Xizmat rasmlari: har bir xizmatga 2 tagacha "oldin" va 2 tagacha
/// "keyin" rasm. Rasm fayli ImageKit'da, bazada faqat manzili.
///
/// Rasmlar [retention] (3 oy) dan keyin ko'rsatilmaydi va telefon
/// ilovasi ularni kuniga bir martadan ko'p bo'lmagan holda ImageKit'dan
/// ham o'chiradi (qarang: [cleanupIfDue]).
class PhotoService {
  PhotoService(
      {FirebaseDatabase? database, String? branchId, ImageKitService? imageKit})
      : _db = database ?? FirebaseDatabase.instance,
        _branchId = branchId ?? Workspace.instance.branchId,
        _imageKit = imageKit ?? ImageKitService();

  final FirebaseDatabase _db;
  final String _branchId;
  final ImageKitService _imageKit;

  static const maxPerKind = 2;
  static const retention = Duration(days: 90);

  BranchDb get _b => BranchDb(_db, _branchId);
  String get _base => DbPaths.branch(_branchId);

  static bool get isAvailable => ImageKitConfig.isConfigured;

  static bool isExpired(int at, DateTime now) =>
      at < now.subtract(retention).millisecondsSinceEpoch;

  /// Bitta xizmatning rasmlari (muddati o'tganlari ko'rsatilmaydi).
  Stream<List<ItemPhoto>> streamItemPhotos(int orderId, String itemKey) =>
      _b.photos.child('$orderId/$itemKey').onValue.map((event) {
        final now = DateTime.now();
        final result = <ItemPhoto>[];
        for (final e in asFirebaseMap(event.snapshot.value).entries) {
          if (e.value is! Map) continue;
          final photo = ItemPhoto.fromMap(e.key, e.value as Map);
          if (photo.url.isEmpty || isExpired(photo.at, now)) continue;
          result.add(photo);
        }
        result.sort((a, b) => a.at.compareTo(b.at));
        return result;
      });

  /// Rasmni ImageKit'ga yuklab, bazaga yozadi.
  Future<void> addPhoto({
    required int orderId,
    required String itemKey,
    required PhotoKind kind,
    required Uint8List bytes,
    required String byId,
    required String byName,
  }) async {
    final stamp = DateTime.now().millisecondsSinceEpoch;
    final file = await _imageKit.upload(
      bytes: bytes,
      fileName: '${orderId}_${itemKey}_${kind.key}_$stamp.jpg',
      folder: '/abror/$_branchId/$orderId',
      tags: [_branchId, kind.key],
    );
    final id = _b.photos.push().key!;
    try {
      await _db.ref().update({
        '$_base/photos/$orderId/$itemKey/$id': {
          'kind': kind.key,
          'url': file.url,
          'fileId': file.fileId,
          'at': ServerValue.timestamp,
          'byId': byId,
          'byName': byName,
          if (file.width > 0) 'w': file.width,
          if (file.height > 0) 'h': file.height,
        },
        '$_base/photoIndex/$id': {
          'at': ServerValue.timestamp,
          'fileId': file.fileId,
          'order': orderId,
          'item': itemKey,
        },
        '$_base/orders/$orderId/items/$itemKey/photoCount':
            ServerValue.increment(1),
      });
    } catch (e) {
      // Bazaga yozilmadi - ImageKit'da yetim fayl qolmasin.
      unawaited(_forget(file.fileId));
      rethrow;
    }
  }

  /// Yuklangan, lekin bazaga yozilmagan faylni o'chirishga urinadi.
  Future<void> _forget(String fileId) async {
    if (kIsWeb) {
      await _b.photoTrash.child(fileId).set(ServerValue.timestamp);
      return;
    }
    try {
      await _imageKit.deleteFile(fileId);
    } catch (_) {
      await _b.photoTrash.child(fileId).set(ServerValue.timestamp);
    }
  }

  /// Rasmni o'chiradi. Telefonda - ImageKit'dan darhol; web'da fayl
  /// "chiqindi"ga yoziladi va telefon ilovasi keyin o'chiradi.
  Future<void> deletePhoto({
    required int orderId,
    required String itemKey,
    required ItemPhoto photo,
  }) async {
    var removed = false;
    if (!kIsWeb) {
      try {
        await _imageKit.deleteFile(photo.fileId);
        removed = true;
      } catch (_) {
        removed = false;
      }
    }
    await _db.ref().update({
      '$_base/photos/$orderId/$itemKey/${photo.id}': null,
      '$_base/photoIndex/${photo.id}': null,
      if (!removed) '$_base/photoTrash/${photo.fileId}': ServerValue.timestamp,
      '$_base/orders/$orderId/items/$itemKey/photoCount':
          ServerValue.increment(-1),
    });
  }

  /// Muddati o'tgan rasmlarni va "chiqindi"dagi fayllarni o'chiradi.
  ///
  /// Faqat telefon ilovasida va kuniga ko'pi bilan bir marta ishlaydi
  /// (bir nechta telefon bo'lsa ham - vaqt belgisi tranzaksiya bilan
  /// band qilinadi). Har safar 60 tagacha fayl - qolgani ertaga.
  Future<void> cleanupIfDue() async {
    if (kIsWeb || !ImageKitConfig.isConfigured) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    const gap = Duration(hours: 20);
    try {
      final claim = await _b.photoMeta.child('cleanedAt').runTransaction((v) {
        final last = (v as num?)?.toInt() ?? 0;
        if (now - last < gap.inMilliseconds) return Transaction.abort();
        return Transaction.success(now);
      });
      if (!claim.committed) return;

      final cutoff = now - retention.inMilliseconds;
      final expired = await _b.photoIndex
          .orderByChild('at')
          .endAt(cutoff.toDouble())
          .limitToFirst(60)
          .get();
      final trash = await _b.photoTrash.limitToFirst(60).get();

      final expiredEntries = <String, Map<dynamic, dynamic>>{
        for (final e in asFirebaseMap(expired.value).entries)
          if (e.value is Map) e.key: e.value as Map,
      };
      final trashIds = asFirebaseMap(trash.value).keys.toList();
      final fileIds = <String>{
        ...trashIds,
        for (final e in expiredEntries.values)
          if ((e['fileId'] as String? ?? '').isNotEmpty) e['fileId'] as String,
      }.toList();
      final deleted = await _imageKit.deleteFiles(fileIds);

      final updates = <String, Object?>{};
      for (final id in trashIds) {
        if (deleted.contains(id)) updates['$_base/photoTrash/$id'] = null;
      }
      final counts = <String, int>{};
      for (final e in expiredEntries.entries) {
        final fileId = e.value['fileId'] as String? ?? '';
        if (fileId.isNotEmpty && !deleted.contains(fileId)) continue;
        final order = e.value['order'];
        final item = e.value['item'] as String? ?? '';
        updates['$_base/photoIndex/${e.key}'] = null;
        if (order != null && item.isNotEmpty) {
          updates['$_base/photos/$order/$item/${e.key}'] = null;
          counts['$order/$item'] = (counts['$order/$item'] ?? 0) + 1;
        }
      }
      if (updates.isNotEmpty) await _db.ref().update(updates);
      // Sanoqlar alohida va faqat xizmat hali mavjud bo'lsa: o'chirilgan
      // xizmat yo'liga yozilsa, faqat sanoqdan iborat "soxta" xizmat paydo
      // bo'lardi.
      for (final c in counts.entries) {
        final parts = c.key.split('/');
        try {
          await _db
              .ref('$_base/orders/${parts[0]}/items/${parts[1]}')
              .runTransaction((value) {
            if (value is! Map) return Transaction.abort();
            final item = Map<String, Object?>.from(value);
            final current = (item['photoCount'] as num?)?.toInt() ?? 0;
            item['photoCount'] = current > c.value ? current - c.value : 0;
            return Transaction.success(item);
          }, applyLocally: false);
        } catch (_) {}
      }
    } catch (e) {
      debugPrint('Rasmlarni tozalab bo\'lmadi: $e');
    }
  }
}
