import 'dart:convert';
import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';

part 'database.g.dart';

@DataClassName('ClassRow')
class Classes extends Table {
  TextColumn get id => text()();
  TextColumn get name => text()();
  BoolColumn get isActive => boolean()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('StudentRow')
class Students extends Table {
  TextColumn get id => text()();
  TextColumn get code => text()();
  TextColumn get fullName => text()();
  TextColumn get classId => text()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('TemplateRow')
class Templates extends Table {
  TextColumn get id => text()();
  TextColumn get studentId => text()();
  TextColumn get model => text()();
  BlobColumn get embedding => blob()();

  @override
  Set<Column> get primaryKey => {id};
}

@DataClassName('AttendanceRow')
class AttendanceEntries extends Table {
  TextColumn get studentId => text()();
  TextColumn get date => text()();
  TextColumn get status => text()();
  TextColumn get method => text()();
  RealColumn get similarity => real().nullable()();
  IntColumn get capturedAt => integer()();
  BoolColumn get pending => boolean().withDefault(const Constant(false))();
  BoolColumn get rejected => boolean().withDefault(const Constant(false))();

  @override
  Set<Column> get primaryKey => {studentId, date};
}

@DataClassName('SyncStateRow')
class SyncStates extends Table {
  IntColumn get id => integer().withDefault(const Constant(0))();
  IntColumn get cursor => integer().withDefault(const Constant(0))();
  TextColumn get scope => text().withDefault(const Constant(''))();
  IntColumn get syncedAt => integer().nullable()();

  @override
  Set<Column> get primaryKey => {id};
}

class RosterEntry {
  const RosterEntry(this.student, this.attendance, this.enrolled);

  final StudentRow student;
  final AttendanceRow? attendance;
  final bool enrolled;
}

String dayKey(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

@DriftDatabase(
  tables: [Classes, Students, Templates, AttendanceEntries, SyncStates],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase(super.executor);

  factory AppDatabase.encrypted(File file, String key) {
    assert(RegExp(r'^[0-9a-f]{64}$').hasMatch(key));
    return AppDatabase(
      NativeDatabase.createInBackground(
        file,
        setup: (db) {
          if (db.select('pragma cipher').isEmpty) {
            throw StateError('SQLite was built without encryption');
          }
          db.execute("pragma key = '$key'");
          db.execute('pragma journal_mode = wal');
        },
      ),
    );
  }

  @override
  int get schemaVersion => 1;

  Stream<List<ClassRow>> watchClasses() =>
      (select(classes)
            ..where((c) => c.isActive)
            ..orderBy([(c) => OrderingTerm(expression: c.name)]))
          .watch();

  Stream<List<RosterEntry>> watchRoster({String? classId, DateTime? day}) {
    final key = dayKey(day ?? DateTime.now());
    final enrolled = existsQuery(
      select(templates)..where((t) => t.studentId.equalsExp(students.id)),
    );
    final query =
        select(students).join([
            leftOuterJoin(
              attendanceEntries,
              attendanceEntries.studentId.equalsExp(students.id) &
                  attendanceEntries.date.equals(key),
            ),
          ])
          ..addColumns([enrolled])
          ..orderBy([OrderingTerm(expression: students.code)]);
    if (classId != null) query.where(students.classId.equals(classId));
    return query.watch().map(
      (rows) => [
        for (final row in rows)
          RosterEntry(
            row.readTable(students),
            row.readTableOrNull(attendanceEntries),
            row.read(enrolled) ?? false,
          ),
      ],
    );
  }

  Future<List<TemplateRow>> templatesOf(String classId, String model) {
    final query = select(templates).join([
      innerJoin(
        students,
        students.id.equalsExp(templates.studentId),
        useColumns: false,
      ),
    ])..where(students.classId.equals(classId) & templates.model.equals(model));
    return query.map((row) => row.readTable(templates)).get();
  }

  Future<void> mark({
    required String studentId,
    required DateTime day,
    required String status,
    required String method,
    double? similarity,
    DateTime? at,
  }) => into(attendanceEntries).insertOnConflictUpdate(
    AttendanceEntriesCompanion.insert(
      studentId: studentId,
      date: dayKey(day),
      status: status,
      method: method,
      similarity: Value(similarity),
      capturedAt: (at ?? DateTime.now()).microsecondsSinceEpoch,
      pending: const Value(true),
      rejected: const Value(false),
    ),
  );

  Future<AttendanceRow?> attendanceOf(String studentId, DateTime day) =>
      (select(attendanceEntries)..where(
            (a) => a.studentId.equals(studentId) & a.date.equals(dayKey(day)),
          ))
          .getSingleOrNull();

  Future<List<AttendanceRow>> pendingAttendance(int limit) =>
      (select(attendanceEntries)
            ..where((a) => a.pending)
            ..orderBy([(a) => OrderingTerm(expression: a.capturedAt)])
            ..limit(limit))
          .get();

  Stream<int> watchPendingCount() => _countWhere(attendanceEntries.pending);

  Stream<int> watchRejectedCount() => _countWhere(attendanceEntries.rejected);

  Stream<int> _countWhere(Expression<bool> filter) {
    final total = countAll();
    return (selectOnly(attendanceEntries)
          ..addColumns([total])
          ..where(filter))
        .map((row) => row.read(total) ?? 0)
        .watchSingle();
  }

  Future<void> settle(AttendanceRow sent, {required bool rejected}) =>
      (update(attendanceEntries)..where(
            (a) =>
                a.studentId.equals(sent.studentId) &
                a.date.equals(sent.date) &
                a.capturedAt.equals(sent.capturedAt),
          ))
          .write(
            AttendanceEntriesCompanion(
              pending: const Value(false),
              rejected: Value(rejected),
            ),
          );

  Future<SyncStateRow> syncState() async =>
      await select(syncStates).getSingleOrNull() ??
      const SyncStateRow(id: 0, cursor: 0, scope: '');

  Stream<SyncStateRow?> watchSyncState() =>
      select(syncStates).watchSingleOrNull();

  Future<void> applyChanges(Map<String, dynamic> page) => transaction(() async {
    if (page['reset'] as bool) {
      await delete(classes).go();
      await delete(students).go();
      await delete(templates).go();
      await (delete(attendanceEntries)..where((a) => a.pending.not())).go();
    }
    for (final json in _rows(page, 'classes')) {
      await into(classes).insertOnConflictUpdate(
        ClassesCompanion.insert(
          id: json['id'] as String,
          name: json['name'] as String,
          isActive: json['is_active'] as bool,
        ),
      );
    }
    for (final json in _rows(page, 'students')) {
      final id = json['id'] as String;
      if (json['removed'] as bool) {
        await (delete(students)..where((s) => s.id.equals(id))).go();
        await (delete(templates)..where((t) => t.studentId.equals(id))).go();
        await (delete(
          attendanceEntries,
        )..where((a) => a.studentId.equals(id) & a.pending.not())).go();
        continue;
      }
      await into(students).insertOnConflictUpdate(
        StudentsCompanion.insert(
          id: id,
          code: json['code'] as String,
          fullName: json['full_name'] as String,
          classId: json['class_id'] as String,
        ),
      );
    }
    for (final json in _rows(page, 'templates')) {
      final id = json['id'] as String;
      final embedding = json['embedding'] as String?;
      if (embedding == null) {
        await (delete(templates)..where((t) => t.id.equals(id))).go();
        continue;
      }
      await into(templates).insertOnConflictUpdate(
        TemplatesCompanion.insert(
          id: id,
          studentId: json['student_id'] as String,
          model: json['model'] as String,
          embedding: Uint8List.fromList(base64Decode(embedding)),
        ),
      );
    }
    for (final json in _rows(page, 'attendance')) {
      final capturedAt = DateTime.parse(json['captured_at'] as String)
          .microsecondsSinceEpoch;
      final studentId = json['student_id'] as String;
      final date = json['date'] as String;
      final local =
          await (select(attendanceEntries)..where(
                (a) => a.studentId.equals(studentId) & a.date.equals(date),
              ))
              .getSingleOrNull();
      if (local != null && local.pending && local.capturedAt > capturedAt) {
        continue;
      }
      await into(attendanceEntries).insertOnConflictUpdate(
        AttendanceEntriesCompanion.insert(
          studentId: studentId,
          date: date,
          status: json['status'] as String,
          method: json['method'] as String,
          similarity: Value((json['similarity'] as num?)?.toDouble()),
          capturedAt: capturedAt,
          pending: const Value(false),
          rejected: const Value(false),
        ),
      );
    }
    await into(syncStates).insertOnConflictUpdate(
      SyncStatesCompanion.insert(
        id: const Value(0),
        cursor: Value(page['cursor'] as int),
        scope: Value(page['scope'] as String),
        syncedAt: Value(DateTime.now().microsecondsSinceEpoch),
      ),
    );
  });

  List<Map<String, dynamic>> _rows(Map<String, dynamic> page, String key) =>
      (page[key] as List).cast<Map<String, dynamic>>();
}
