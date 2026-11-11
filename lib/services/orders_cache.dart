/// Buyurtma oqimlarining ichki mexanizmi.
///
/// Uch vazifani bajaradi:
///  1. **Ulashish** - bitta Firebase so'roviga nechta ekran qarasa ham,
///     tarmoqqa bitta tinglovchi chiqadi va ma'lumot bir marta o'qiladi.
///  2. **Kesh** - oxirgi natija saqlanadi, yangi ekran ochilganda darhol
///     beriladi (bekorga "yuklanmoqda" ko'rinmaydi).
///  3. **Bo'shatish** - oxirgi obunachi ketganda tinglovchi yopiladi,
///     ya'ni yopiq ekran uchun trafik sarflanmaydi.
library;

import 'dart:async';

import 'package:firebase_database/firebase_database.dart';
import 'package:flutter/foundation.dart';

import '../models/order.dart';
import '../utils/firebase_map.dart';

/// Har doim eng yaqin topshirish sanasiga ega buyurtma birinchi keladi.
/// Muddati bo'lmagan buyurtmalar oxiriga tushadi, lekin yo'qolmaydi.
/// Muddatlar teng bo'lsa, yangi buyurtma birinchi.
int byDeadlineThenNewest(Order a, Order b) {
  final ad = a.deadline;
  final bd = b.deadline;
  if (ad == null && bd == null) return b.id.compareTo(a.id);
  if (ad == null) return 1;
  if (bd == null) return -1;
  final cmp = ad.compareTo(bd);
  return cmp != 0 ? cmp : b.id.compareTo(a.id);
}

List<Order> _parseOrders(Object? raw) {
  final map = asFirebaseMap(raw);
  final orders = <Order>[];
  for (final entry in map.entries) {
    if (entry.value is! Map) continue;
    try {
      orders.add(Order.fromMap(entry.key, entry.value as Map));
    } catch (e, st) {
      // Bitta buzilgan yozuv butun ro'yxatni yo'qotmasin - shu yozuvni
      // o'tkazib yuboramiz, qolganlari ko'rsatiladi.
      debugPrint('Buyurtmani o\'qib bo\'lmadi (${entry.key}): $e\n$st');
    }
  }
  orders.sort(byDeadlineThenNewest);
  return orders;
}

/// Ulashiladigan oqimlar uchun umumiy asos: oxirgi qiymatni eslab qoladi
/// va obunachi qolmaganda o'zini bo'shatadi.
abstract class SharedOrders {
  SharedOrders(this.key, this.onRelease, {this.keepAlive = false}) {
    _controller = StreamController<List<Order>>.broadcast(
      onListen: start,
      onCancel: _handleLastCancel,
    );
  }

  final String key;
  final void Function(String key) onRelease;

  /// true bo'lsa obunachi qolmasa ham tinglovchi yopilmaydi - operatsion
  /// (kundalik ish) oqimi doim issiq turishi kerak.
  final bool keepAlive;

  late final StreamController<List<Order>> _controller;
  List<Order>? _last;
  Object? _error;

  bool get isActive;

  @protected
  void start();

  @protected
  void stop();

  @protected
  void emit(List<Order> orders) {
    _error = null;
    _last = orders;
    if (!_controller.isClosed) _controller.add(orders);
  }

  @protected
  void emitError(Object error) {
    _error = error;
    if (!_controller.isClosed) _controller.addError(error);
  }

  /// Obunachiga avval keshdagi qiymat, keyin jonli yangilanishlar beriladi.
  Stream<List<Order>> stream() async* {
    final cached = _last;
    final error = _error;
    if (cached != null) {
      yield cached;
    } else if (error != null) {
      throw error;
    }
    yield* _controller.stream;
  }

  void _handleLastCancel() {
    if (keepAlive) return;
    stop();
    onRelease(key);
  }

  /// Xatolikdan keyin qayta ulanish.
  void restart() {
    stop();
    _error = null;
    start();
  }

  Future<void> dispose() async {
    stop();
    _last = null;
    _error = null;
    await _controller.close();
  }
}

/// Bitta Firebase so'rovi - masalan "holati = yuvishda" yoki
/// "deliveredAt 1-30 sentabr oralig'ida".
class SharedOrderQuery extends SharedOrders {
  SharedOrderQuery(
    String key,
    this._query,
    void Function(String key) onRelease, {
    bool keepAlive = false,
    this.syncOffline = false,
  }) : super(key, onRelease, keepAlive: keepAlive);

  final Query _query;

  /// true bo'lsa Firebase bu so'rovni fonda ham yangilab turadi va
  /// keshda saqlaydi - ilova ochilishi bilan ma'lumot tayyor bo'ladi.
  final bool syncOffline;

  StreamSubscription<DatabaseEvent>? _sub;
  bool _syncRequested = false;

  @override
  bool get isActive => _sub != null;

  @override
  void start() {
    if (_sub != null) return;
    if (syncOffline && !_syncRequested) {
      _syncRequested = true;
      // Kesh yoqilmagan bo'lsa xatolik beradi - bu halokatli emas,
      // shunchaki oflayn tayyorlik bo'lmaydi.
      _query.keepSynced(true).catchError(
            (Object e) => debugPrint('keepSynced ishlamadi ($key): $e'),
          );
    }
    _sub = _query.onValue.listen(
      (event) => emit(_parseOrders(event.snapshot.value)),
      onError: (Object e) {
        debugPrint('Buyurtmalar so\'rovida xatolik ($key): $e');
        emitError(e);
      },
    );
  }

  @override
  void stop() {
    _sub?.cancel();
    _sub = null;
  }

  @override
  Future<void> dispose() async {
    // `keepSynced` tinglovchidan mustaqil ishlaydi - chiqishda uni ham
    // o'chirmasak, Firebase ruxsati olib tashlangan ma'lumotni fonda
    // sinxronlashda davom etardi.
    if (_syncRequested) {
      _syncRequested = false;
      await _query.keepSynced(false).catchError(
            (Object e) => debugPrint('keepSynced o\'chmadi ($key): $e'),
          );
    }
    await super.dispose();
  }
}

/// Bir nechta so'rov natijasini bitta ro'yxatga birlashtiradi (buyurtma
/// id'si bo'yicha takrorlanmaydi).
///
/// Barcha manbalar kamida bir marta javob bermaguncha hech narsa
/// chiqarilmaydi - aks holda ekran yarim ma'lumot bilan chizilib, keyin
/// raqamlar sakrab o'zgarardi.
class MergedOrderStream extends SharedOrders {
  MergedOrderStream(
    String key,
    this._sources,
    void Function(String key) onRelease, {
    bool keepAlive = false,
  }) : super(key, onRelease, keepAlive: keepAlive);

  /// Har safar yangi obuna ochilishi uchun oqim yasovchi funksiyalar.
  final List<Stream<List<Order>> Function()> _sources;

  final _subs = <StreamSubscription<List<Order>>>[];
  List<List<Order>?> _latest = const [];

  @override
  bool get isActive => _subs.isNotEmpty;

  @override
  void start() {
    if (_subs.isNotEmpty) return;
    _latest = List<List<Order>?>.filled(_sources.length, null);
    for (var i = 0; i < _sources.length; i++) {
      final index = i;
      _subs.add(
        _sources[index]().listen(
          (orders) {
            if (index >= _latest.length) return;
            _latest[index] = orders;
            _emitIfReady();
          },
          onError: emitError,
        ),
      );
    }
  }

  void _emitIfReady() {
    if (_latest.any((list) => list == null)) return;
    final byId = <int, Order>{};
    for (final list in _latest) {
      for (final order in list!) {
        byId[order.id] = order;
      }
    }
    final merged = byId.values.toList()..sort(byDeadlineThenNewest);
    emit(merged);
  }

  @override
  void stop() {
    for (final sub in _subs) {
      sub.cancel();
    }
    _subs.clear();
    _latest = const [];
  }
}

/// Ochiq so'rovlar reyestri - bir xil kalitli so'rov ikki marta
/// ochilmasligini ta'minlaydi.
class OrdersQueryRegistry {
  final _entries = <String, SharedOrders>{};

  Stream<List<Order>> query(
    String key,
    Query Function() build, {
    bool keepAlive = false,
    bool syncOffline = false,
  }) {
    final entry = _entries.putIfAbsent(
      key,
      () => SharedOrderQuery(
        key,
        build(),
        _release,
        keepAlive: keepAlive,
        syncOffline: syncOffline,
      ),
    );
    return entry.stream();
  }

  Stream<List<Order>> merged(
    String key,
    List<Stream<List<Order>> Function()> sources, {
    bool keepAlive = false,
  }) {
    final entry = _entries.putIfAbsent(
      key,
      () => MergedOrderStream(key, sources, _release, keepAlive: keepAlive),
    );
    return entry.stream();
  }

  void _release(String key) => _entries.remove(key);

  /// Xatolikdan keyin barcha ochiq so'rovlarni qayta ulaydi.
  void restartAll() {
    for (final entry in _entries.values.toList()) {
      if (entry.isActive || entry.keepAlive) entry.restart();
    }
  }

  /// Tizimdan chiqishda - hamma narsa yopiladi.
  Future<void> disposeAll() async {
    final entries = _entries.values.toList();
    _entries.clear();
    for (final entry in entries) {
      await entry.dispose();
    }
  }
}
