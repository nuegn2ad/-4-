import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../models/app_user.dart';
import '../models/rental_item.dart';
import '../models/rental_record.dart';
import 'accounts.dart';
import 'initial_items.dart';
import 'notifications.dart';
import 'rental_backend.dart';
import 'rental_store.dart';

class _Fail implements Exception {
  _Fail(this.message);

  final String message;
}

/// Firestore를 저장소로 쓰는 구현
class FirebaseBackend implements RentalBackend {
  FirebaseBackend(this.store);

  final RentalStore store;
  final FirebaseFirestore _db = FirebaseFirestore.instance;
  final List<StreamSubscription<dynamic>> _subs = [];

  late bool _isAdmin;
  bool _itemsReady = false;
  bool _rentalsReady = false;
  bool _seeding = false;
  bool _busy = false;
  List<QueryDocumentSnapshot<Map<String, dynamic>>> _rentalDocs = [];

  CollectionReference<Map<String, dynamic>> get _items =>
      _db.collection('items');
  CollectionReference<Map<String, dynamic>> get _rentals =>
      _db.collection('rentals');
  CollectionReference<Map<String, dynamic>> get _notifications =>
      _db.collection('notifications');
  CollectionReference<Map<String, dynamic>> get _users =>
      _db.collection('users');

  // ───────── 실시간 구독 ─────────

  @override
  void start(AppUser user) {
    stop();
    _isAdmin = user.isAdmin;
    final myKey = _isAdmin ? adminName : user.studentId;

    _subs.add(_items.snapshots().listen(_onItems, onError: _onError));
    _subs.add(_rentals.snapshots().listen(_onRentals, onError: _onError));
    _subs.add(
      _notifications
          .where('userId', isEqualTo: myKey)
          .snapshots()
          .listen(_onNotifications, onError: _onError),
    );

    if (_isAdmin) {
      _subs.add(_users.snapshots().listen(_onUsers, onError: _onError));
    } else {
      _subs.add(
        _users.doc(user.uid).snapshots().listen(_onOwnUser, onError: _onError),
      );
    }
  }

  @override
  void stop() {
    for (final s in _subs) {
      s.cancel();
    }
    _subs.clear();
    _itemsReady = false;
    _rentalsReady = false;
    _seeding = false;
    _busy = false;
    _rentalDocs = [];
  }

  void _onError(Object error, [StackTrace? stack]) {
    debugPrint('Firestore 오류: $error');
    store.setSyncState(
      loading: false,
      error: '서버에서 데이터를 불러오지 못했습니다. 보안 규칙과 로그인 상태를 확인해 주세요.',
    );
  }

  void _finishLoading() {
    if (_itemsReady && _rentalsReady) {
      store.setSyncState(loading: false, error: null);
    } else {
      store.refresh();
    }
  }

  int _order(Map<String, dynamic> m) => (m['order'] as num?)?.toInt() ?? 0;

  void _onItems(QuerySnapshot<Map<String, dynamic>> snap) {
    // 물품이 하나도 없으면 관리자가 처음 로그인할 때 기본 물품을 채웁니다.
    if (snap.docs.isEmpty && _isAdmin && !_seeding && !_busy) {
      _seeding = true;
      _seedItems()
          .catchError((Object e) => debugPrint('기본 물품 등록 실패: $e'))
          .whenComplete(() => _seeding = false);
    }

    final docs = [...snap.docs]
      ..sort((a, b) => _order(a.data()).compareTo(_order(b.data())));
    final byId = {for (final i in store.items) i.id: i};
    final next = <RentalItem>[];

    for (final d in docs) {
      final m = d.data();
      final item = byId[d.id] ??
          RentalItem(
            id: d.id,
            name: '',
            description: '',
            total: 0,
            icon: Icons.inventory_2_outlined,
          );
      item.name = (m['name'] as String?) ?? '';
      item.description = (m['description'] as String?) ?? '';
      item.total = (m['total'] as num?)?.toInt() ?? 0;
      item.note = (m['note'] as String?) ?? '';
      final iconIndex = (m['icon'] as num?)?.toInt() ?? -1;
      item.icon = (iconIndex >= 0 && iconIndex < itemIconChoices.length)
          ? itemIconChoices[iconIndex]
          : Icons.inventory_2_outlined;
      next.add(item);
    }

    store.items
      ..clear()
      ..addAll(next);
    _itemsReady = true;
    _rebuildRentals();
    _finishLoading();
  }

  void _onRentals(QuerySnapshot<Map<String, dynamic>> snap) {
    _rentalDocs = snap.docs;
    _rentalsReady = true;
    _rebuildRentals();
    _finishLoading();
  }

  void _rebuildRentals() {
    final byId = {for (final i in store.items) i.id: i};
    final list = <RentalRecord>[];

    for (final d in _rentalDocs) {
      final m = d.data();
      final item = byId[m['itemId']];
      if (item == null) continue;
      try {
        list.add(RentalRecord.fromMap(d.id, m, item));
      } catch (e) {
        debugPrint('신청 문서를 읽지 못했습니다(${d.id}): $e');
      }
    }

    list.sort((a, b) => a.requestedAt.compareTo(b.requestedAt));
    store.rentals
      ..clear()
      ..addAll(list);
  }

  void _onNotifications(QuerySnapshot<Map<String, dynamic>> snap) {
    final list = <AppNotification>[];
    for (final d in snap.docs) {
      try {
        list.add(AppNotification.fromJson(d.data(), id: d.id));
      } catch (e) {
        debugPrint('알림 문서를 읽지 못했습니다(${d.id}): $e');
      }
    }
    store.notifications
      ..clear()
      ..addAll(list);
    store.refresh();
  }

  AppUser _userFrom(String uid, Map<String, dynamic> m) {
    return AppUser(
      uid: uid,
      studentId: (m['studentId'] as String?) ?? '',
      name: (m['name'] as String?) ?? '',
      createdAt: DateTime.tryParse((m['createdAt'] as String?) ?? ''),
    );
  }

  void _onUsers(QuerySnapshot<Map<String, dynamic>> snap) {
    final list = [for (final d in snap.docs) _userFrom(d.id, d.data())]
      ..sort((a, b) => a.studentId.compareTo(b.studentId));
    store.users
      ..clear()
      ..addAll(list);
    store.refresh();
  }

  void _onOwnUser(DocumentSnapshot<Map<String, dynamic>> snap) {
    final data = snap.data();
    store.users.clear();
    if (snap.exists && data != null) {
      store.users.add(_userFrom(snap.id, data));
    }
    store.refresh();
  }

  // ───────── 신청 ─────────

  @override
  Future<RequestResult> createRental({
    required RentalItem item,
    required int quantity,
    required DateTime startDate,
    required DateTime returnDate,
    required String studentId,
    required AppNotification note,
  }) async {
    final itemRef = _items.doc(item.id);
    final rentalRef = _rentals.doc();
    final noteRef = _notifications.doc();

    try {
      late RentalRecord created;

      // 같은 물품을 동시에 신청해도 물품 문서(rev)를 함께 읽고 고치기 때문에
      // 한쪽이 먼저 저장되면 다른 쪽은 자동으로 다시 계산합니다.
      await _db.runTransaction<void>((tx) async {
        final itemSnap = await tx.get(itemRef);
        final data = itemSnap.data();
        if (!itemSnap.exists || data == null) {
          throw _Fail('물품을 찾을 수 없습니다.');
        }
        final total = (data['total'] as num).toInt();

        // 서버의 최신 신청 목록으로 남은 수량을 다시 계산
        final fresh = await _rentals
            .where('itemId', isEqualTo: item.id)
            .get(const GetOptions(source: Source.server));
        final records = <RentalRecord>[];
        for (final d in fresh.docs) {
          try {
            records.add(RentalRecord.fromMap(d.id, d.data(), item));
          } catch (_) {}
        }

        final available = store.availableForIn(
          records,
          item,
          startDate,
          returnDate,
          total: total,
        );
        if (quantity > available) {
          throw _Fail(
            available == 0
                ? '선택한 기간에는 신청 가능한 수량이 없습니다. 다른 날짜를 선택해 주세요.'
                : '선택한 기간에 신청 가능한 수량은 $available개입니다.',
          );
        }

        final record = RentalRecord(
          id: rentalRef.id,
          item: item,
          quantity: quantity,
          startDate: startDate,
          returnDate: returnDate,
          studentId: studentId,
        );
        tx.set(rentalRef, record.toMap());
        tx.update(itemRef, {'rev': FieldValue.increment(1)});
        tx.set(noteRef, note.toJson());
        created = record;
      });

      return RequestResult(record: created);
    } on _Fail catch (e) {
      return RequestResult(error: e.message);
    } on FirebaseException catch (e) {
      debugPrint('신청 실패: ${e.code} ${e.message}');
      return RequestResult(error: '서버 오류가 발생했습니다. (${e.code})');
    } catch (e) {
      debugPrint('신청 실패: $e');
      return const RequestResult(error: '신청하지 못했습니다. 네트워크를 확인해 주세요.');
    }
  }

  /// 신청 문서의 단계를 바꾸고 알림을 함께 저장합니다.
  /// 이미 다른 사람이 처리했다면(현재 단계가 from에 없으면) false.
  Future<bool> _transition(
    RentalRecord record,
    Set<String> from,
    Map<String, dynamic> changes,
    AppNotification note,
  ) async {
    if (record.id.isEmpty) return false;
    final ref = _rentals.doc(record.id);
    final noteRef = _notifications.doc();

    try {
      return await _db.runTransaction<bool>((tx) async {
        final snap = await tx.get(ref);
        final stage = snap.data()?['stage'];
        if (!snap.exists || !from.contains(stage)) return false;
        tx.update(ref, changes);
        tx.set(noteRef, note.toJson());
        return true;
      });
    } on FirebaseException catch (e) {
      debugPrint('처리 실패: ${e.code} ${e.message}');
      return false;
    }
  }

  @override
  Future<bool> cancelRental(RentalRecord record, AppNotification note) {
    return _transition(
      record,
      {'pending', 'approved'},
      {'stage': RentalStage.cancelled.name},
      note,
    );
  }

  @override
  Future<bool> approveRental(RentalRecord record, AppNotification note) {
    return _transition(
      record,
      {'pending'},
      {
        'stage': RentalStage.approved.name,
        'decidedAt': DateTime.now().toIso8601String(),
      },
      note,
    );
  }

  @override
  Future<bool> rejectRental(
    RentalRecord record,
    String reason,
    AppNotification note,
  ) {
    return _transition(
      record,
      {'pending'},
      {
        'stage': RentalStage.rejected.name,
        'rejectReason': reason,
        'decidedAt': DateTime.now().toIso8601String(),
      },
      note,
    );
  }

  @override
  Future<bool> returnRental(RentalRecord record, AppNotification note) {
    return _transition(
      record,
      {'approved'},
      {
        'stage': RentalStage.returned.name,
        'returnedAt': DateTime.now().toIso8601String(),
      },
      note,
    );
  }

  // ───────── 물품 ─────────

  Map<String, dynamic> _itemMap(RentalItem item, {required int order}) => {
        'name': item.name,
        'description': item.description,
        'total': item.total,
        'note': item.note,
        'icon': itemIconChoices.indexOf(item.icon),
        'order': order,
        'rev': 0,
      };

  Future<void> _seedItems() async {
    final batch = _db.batch();
    final list = createInitialItems();
    for (var i = 0; i < list.length; i++) {
      batch.set(_items.doc(), _itemMap(list[i], order: i));
    }
    await batch.commit();
  }

  @override
  Future<void> addItem(RentalItem item) async {
    await _items.add(
      _itemMap(item, order: DateTime.now().millisecondsSinceEpoch),
    );
  }

  @override
  Future<void> updateItem(RentalItem item) async {
    await _items.doc(item.id).update({
      'name': item.name,
      'description': item.description,
      'total': item.total,
      'note': item.note,
    });
  }

  @override
  Future<bool> removeItem(RentalItem item) async {
    try {
      final rentals = await _rentals.where('itemId', isEqualTo: item.id).get();
      final batch = _db.batch();
      for (final d in rentals.docs) {
        batch.delete(d.reference);
      }
      batch.delete(_items.doc(item.id));
      await batch.commit();
      return true;
    } on FirebaseException catch (e) {
      debugPrint('물품 삭제 실패: ${e.code} ${e.message}');
      return false;
    }
  }

  // ───────── 알림 ─────────

  @override
  Future<void> markRead(AppNotification n) async {
    if (n.id.isEmpty) return;
    await _notifications.doc(n.id).update({'read': true});
  }

  @override
  Future<void> markAllRead(String userId) async {
    final batch = _db.batch();
    var count = 0;
    for (final n in store.notifications) {
      if (n.userId == userId && !n.read && n.id.isNotEmpty) {
        batch.update(_notifications.doc(n.id), {'read': true});
        count++;
      }
    }
    if (count > 0) await batch.commit();
  }

  // ───────── 시연 도구 ─────────

  Future<void> _deleteAll(CollectionReference<Map<String, dynamic>> col) async {
    while (true) {
      final snap = await col.limit(400).get();
      if (snap.docs.isEmpty) return;
      final batch = _db.batch();
      for (final d in snap.docs) {
        batch.delete(d.reference);
      }
      await batch.commit();
    }
  }

  @override
  Future<void> resetAll() async {
    _busy = true;
    try {
      await _deleteAll(_rentals);
      await _deleteAll(_notifications);
      await _deleteAll(_items);
      await _seedItems();
    } finally {
      _busy = false;
    }
  }

  @override
  Future<void> loadSample(
    List<SampleRental> rentals,
    List<AppNotification> notes,
  ) async {
    _busy = true;
    try {
      await _deleteAll(_rentals);
      await _deleteAll(_notifications);
      await _deleteAll(_items);

      final batch = _db.batch();
      final idByName = <String, String>{};
      final list = createInitialItems();
      for (var i = 0; i < list.length; i++) {
        final ref = _items.doc();
        idByName[list[i].name] = ref.id;
        batch.set(ref, _itemMap(list[i], order: i));
      }
      for (final s in rentals) {
        final itemId = idByName[s.itemName];
        if (itemId == null) continue;
        batch.set(_rentals.doc(), s.toDoc(itemId));
      }
      for (final n in notes) {
        batch.set(_notifications.doc(), n.toJson());
      }
      await batch.commit();
    } finally {
      _busy = false;
    }
  }
}