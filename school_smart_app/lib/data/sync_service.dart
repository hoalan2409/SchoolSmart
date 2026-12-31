import '../core/api_client.dart';
import 'database.dart';

class SyncService {
  SyncService(this._database, this._api, this._deviceId);

  static const _batch = 500;

  final AppDatabase _database;
  final ApiClient _api;
  final Future<String> Function() _deviceId;

  Future<void>? _running;
  bool _again = false;

  Future<void> sync() {
    if (_running != null) {
      _again = true;
      return _running!;
    }
    return _running = _loop().whenComplete(() => _running = null);
  }

  Future<void> _loop() async {
    do {
      _again = false;
      await _push();
      await _pull();
    } while (_again);
  }

  Future<void> _push() async {
    while (true) {
      final rows = await _database.pendingAttendance(_batch);
      if (rows.isEmpty) return;
      final outcomes = await _api.submitAttendance(await _deviceId(), [
        for (final row in rows)
          {
            'student_id': row.studentId,
            'date': row.date,
            'status': row.status,
            'method': row.method,
            'similarity': row.similarity,
            'captured_at': DateTime.fromMicrosecondsSinceEpoch(
              row.capturedAt,
              isUtc: true,
            ).toIso8601String(),
          },
      ]);
      if (outcomes.length != rows.length) {
        throw const ApiException('internal', 'incomplete batch response');
      }
      for (final (i, row) in rows.indexed) {
        await _database.settle(
          row,
          rejected: outcomes[i]['outcome'] == 'rejected',
        );
      }
    }
  }

  Future<void> _pull() async {
    while (true) {
      final state = await _database.syncState();
      final page = await _api.pull(state.cursor, state.scope);
      await _database.applyChanges(page);
      if (!(page['has_more'] as bool)) return;
    }
  }
}
