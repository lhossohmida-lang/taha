// ignore_for_file: subtype_of_sealed_class, must_be_immutable
import 'package:cloud_firestore/cloud_firestore.dart';

typedef Json = Map<String, dynamic>;

/// Firestore مصغّرة في الذاكرة: ما تحتاجه مستودعات المال والمخزون فقط.
///
/// تلتزم بقواعد الأصل التي تهمّنا: الدفعة كلها أو لا شيء، تعديل وثيقة غير
/// موجودة يُفشل الدفعة، والقراءة في المعاملة قبل الكتابة.
class MiniFirestore implements FirebaseFirestore {
  final Map<String, Json> docs = {};

  Json? operator [](String path) => docs[path];

  /// وثائق مجموعة: المعرّف ← البيانات.
  Map<String, Json> under(String collection) => {
        for (final e in docs.entries)
          if (e.key.startsWith('$collection/') &&
              !e.key.substring(collection.length + 1).contains('/'))
            e.key.substring(collection.length + 1): e.value,
      };

  void commit(List<void Function(Map<String, Json>)> writes) {
    final next = {for (final e in docs.entries) e.key: Json.of(e.value)};
    for (final w in writes) {
      w(next);
    }
    docs
      ..clear()
      ..addAll(next);
  }

  @override
  CollectionReference<Json> collection(String path) => _Col(this, path);

  @override
  WriteBatch batch() => _Batch(this);

  @override
  Future<T> runTransaction<T>(
    TransactionHandler<T> handler, {
    Duration timeout = const Duration(seconds: 30),
    int maxAttempts = 5,
  }) async {
    final tx = _Tx(this);
    final result = await handler(tx);
    commit(tx.writes);
    return result;
  }

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

void Function(Map<String, Json>) _set(String path, Json data) =>
    (all) => all[path] = Json.of(data);

void Function(Map<String, Json>) _update(String path, Map data) => (all) {
      final doc = all[path];
      if (doc == null) throw StateError('NOT_FOUND $path');
      data.forEach((k, v) => doc['$k'] = _resolve(doc['$k'], v));
    };

Object? _resolve(Object? old, Object? v) {
  // FieldValue.increment لا يكشف قيمته: نعرفها بمقارنته بمثله.
  if (v is! FieldValue) return v;
  for (var n = -5000; n <= 5000; n++) {
    if (v == FieldValue.increment(n) ||
        v == FieldValue.increment(n.toDouble())) {
      return (old as num? ?? 0) + n;
    }
  }
  throw UnsupportedError('FieldValue');
}

class _Col extends _Query implements CollectionReference<Json> {
  _Col(super.db, super.path);

  @override
  DocumentReference<Json> doc([String? id]) => _Doc(db, '$path/$id');

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Query implements Query<Json> {
  _Query(this.db, this.path, [this.field, this.value]);
  final MiniFirestore db;
  final String path;
  final Object? field;
  final Object? value;

  @override
  Query<Json> limit(int n) => this;

  @override
  Future<QuerySnapshot<Json>> get([GetOptions? options]) async => _QuerySnap([
        for (final e in db.under(path).entries)
          if (field == null || e.value[field] == value)
            _Snap(_Doc(db, '$path/${e.key}'), Json.of(e.value)),
      ]);

  @override
  Query<Json> where(Object field,
          {Object? isEqualTo,
          Object? isNotEqualTo,
          Object? isLessThan,
          Object? isLessThanOrEqualTo,
          Object? isGreaterThan,
          Object? isGreaterThanOrEqualTo,
          Object? arrayContains,
          Iterable<Object?>? arrayContainsAny,
          Iterable<Object?>? whereIn,
          Iterable<Object?>? whereNotIn,
          bool? isNull}) =>
      _Query(db, path, field, isEqualTo);

  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _QuerySnap implements QuerySnapshot<Json> {
  _QuerySnap(this.docs);
  @override
  final List<QueryDocumentSnapshot<Json>> docs;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Snap implements QueryDocumentSnapshot<Json> {
  _Snap(this.reference, this._data);
  final Json? _data;
  @override
  final DocumentReference<Json> reference;
  @override
  String get id => reference.id;
  @override
  bool get exists => _data != null;
  @override
  Json data() => _data ?? (throw StateError('missing'));
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Doc implements DocumentReference<Json> {
  _Doc(this.db, this.path);
  final MiniFirestore db;
  @override
  final String path;
  @override
  String get id => path.split('/').last;
  @override
  CollectionReference<Json> collection(String p) => _Col(db, '$path/$p');
  @override
  Future<DocumentSnapshot<Json>> get([GetOptions? options]) async =>
      _Snap(this, db.docs[path] == null ? null : Json.of(db.docs[path]!));
  @override
  Future<void> set(Json data, [SetOptions? options]) async =>
      db.commit([_set(path, data)]);
  @override
  Future<void> delete() async => db.commit([(all) => all.remove(path)]);
  @override
  bool operator ==(Object other) => other is _Doc && other.path == path;
  @override
  int get hashCode => path.hashCode;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _Batch implements WriteBatch {
  _Batch(this.db);
  final MiniFirestore db;
  final writes = <void Function(Map<String, Json>)>[];
  @override
  void set<T>(DocumentReference<T> d, T data, [SetOptions? options]) =>
      writes.add(_set(d.path, data as Json));
  @override
  void update<T>(DocumentReference<T> d, T data) =>
      writes.add(_update(d.path, data as Map));
  @override
  void delete(DocumentReference d) => writes.add((all) => all.remove(d.path));
  @override
  Future<void> commit() async => db.commit(writes);
}

class _Tx implements Transaction {
  _Tx(this.db);
  final MiniFirestore db;
  final writes = <void Function(Map<String, Json>)>[];
  @override
  Future<DocumentSnapshot<T>> get<T extends Object?>(
      DocumentReference<T> d) async {
    if (writes.isNotEmpty) throw StateError('read after write');
    return await _Doc(db, d.path).get() as DocumentSnapshot<T>;
  }

  @override
  Transaction set<T>(DocumentReference<T> d, T data, [SetOptions? options]) {
    writes.add(_set(d.path, data as Json));
    return this;
  }

  @override
  Transaction update(DocumentReference d, Map<Object, Object?> data) {
    writes.add(_update(d.path, data));
    return this;
  }

  @override
  Transaction delete(DocumentReference d) {
    writes.add((all) => all.remove(d.path));
    return this;
  }
}
