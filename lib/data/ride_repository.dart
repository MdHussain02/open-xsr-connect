import 'package:sembast/sembast.dart';

import 'ride.dart';

/// Persists rides locally and exposes a reactive list.
class RideRepository {
  RideRepository(this._db);

  final Database _db;
  final StoreRef<String, Map<String, Object?>> _store =
      stringMapStoreFactory.store('rides');

  Future<void> save(Ride ride) =>
      _store.record(ride.id).put(_db, ride.toMap());

  Future<void> delete(String id) => _store.record(id).delete(_db);

  Future<Ride?> get(String id) async {
    final rec = await _store.record(id).get(_db);
    return rec == null ? null : Ride.fromMap(rec);
  }

  /// Newest first, reactive.
  Stream<List<Ride>> watchAll() {
    final q = _store.query(
      finder: Finder(sortOrders: [SortOrder('startedAt', false)]),
    );
    return q.onSnapshots(_db).map(
          (records) => records.map((r) => Ride.fromMap(r.value)).toList(),
        );
  }
}
