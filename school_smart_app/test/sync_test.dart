import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_smart_app/core/api_client.dart';
import 'package:school_smart_app/core/session_store.dart';
import 'package:school_smart_app/data/database.dart';
import 'package:school_smart_app/data/sync_service.dart';

import 'support.dart';

void main() {
  final today = DateTime.now();
  late AppDatabase db;
  late List<Map<String, dynamic>> pages;
  late List<RequestOptions> pulls;
  late List<List<dynamic>> pushed;
  late String Function(Map<String, dynamic>) outcome;
  late FakeServer server;
  late SyncService sync;

  setUp(() {
    db = AppDatabase(NativeDatabase.memory());
    pages = [];
    pulls = [];
    pushed = [];
    outcome = (_) => 'applied';
    server = FakeServer((request, body) {
      switch (request.path) {
        case '/auth/refresh':
          return (200, session(1));
        case '/attendance/batch':
          final records = (body! as Map)['records'] as List;
          pushed.add(records);
          return (
            200,
            [
              for (final r in records.cast<Map<String, dynamic>>())
                {
                  'student_id': r['student_id'],
                  'date': r['date'],
                  'outcome': outcome(r),
                },
            ],
          );
        default:
          pulls.add(request);
          return (200, pages.isEmpty ? page() : pages.removeAt(0));
      }
    });
    final sessions = SessionStore(
      MemoryStore()..values['refresh_token'] = 'refresh0',
    );
    sync = SyncService(
      db,
      ApiClient(
        baseUrl: 'http://test',
        sessions: sessions,
        onSessionEnded: () {},
        adapter: server,
      ),
      sessions.deviceId,
    );
  });

  tearDown(() => db.close());

  Future<void> mark(String id, String status, {DateTime? at}) => db.mark(
    studentId: id,
    day: today,
    status: status,
    method: 'manual',
    at: at,
  );

  test('pulls every page and resumes from the stored cursor', () async {
    pages = [
      page(
        reset: true,
        hasMore: true,
        cursor: 5,
        classes: [classJson('10A')],
        students: [studentJson('a')],
      ),
      page(cursor: 9, students: [studentJson('b')]),
    ];
    await sync.sync();
    expect(await db.watchRoster(classId: '10A').first, hasLength(2));
    expect(pulls.map((r) => r.queryParameters['since']), [0, 5]);
    await sync.sync();
    expect(pulls.last.queryParameters, {'since': 9, 'scope': 'all'});
  });

  test('offline marks survive and are sent exactly once', () async {
    server.offline = true;
    await mark('a', 'present');
    await expectLater(sync.sync(), throwsA(isA<ApiException>()));
    expect(await db.watchPendingCount().first, 1);
    server.offline = false;
    await sync.sync();
    await sync.sync();
    expect(pushed, hasLength(1));
    expect(await db.watchPendingCount().first, 0);
  });

  test('large backlogs are split into batches', () async {
    for (var i = 0; i < 620; i++) {
      await mark('$i', 'present');
    }
    await sync.sync();
    expect(pushed.map((b) => b.length), [500, 120]);
  });

  test('a mark changed while sending stays pending', () async {
    await mark('a', 'absent', at: DateTime(2026, 1, 1, 7));
    final [sent] = await db.pendingAttendance(10);
    await mark('a', 'late', at: DateTime(2026, 1, 1, 8));
    await db.settle(sent, rejected: false);
    expect((await db.pendingAttendance(10)).single.status, 'late');
  });

  test('rejected marks are flagged instead of retried forever', () async {
    outcome = (_) => 'rejected';
    await mark('a', 'present');
    await sync.sync();
    await sync.sync();
    expect(pushed, hasLength(1));
    expect(await db.watchRejectedCount().first, 1);
  });

  test('the newest mark wins when pulling', () async {
    final date = dayKey(today);
    await mark('newer-local', 'late', at: today);
    await mark('older-local', 'late', at: today);
    await db.applyChanges(
      page(
        attendance: [
          attendanceJson(
            'newer-local',
            date,
            'absent',
            today.subtract(const Duration(hours: 1)),
          ),
          attendanceJson(
            'older-local',
            date,
            'absent',
            today.add(const Duration(hours: 1)),
          ),
        ],
      ),
    );
    expect((await db.attendanceOf('newer-local', today))!.status, 'late');
    final replaced = (await db.attendanceOf('older-local', today))!;
    expect((replaced.status, replaced.pending), ('absent', false));
  });

  test(
    'removals and resets erase face templates but keep the outbox',
    () async {
      Map<String, dynamic> template(String id, String student, bool erased) => {
        'id': id,
        'student_id': student,
        'model': 'm',
        'embedding': erased ? null : base64Encode(List.filled(512, 0)),
      };
      await db.applyChanges(
        page(
          students: [studentJson('a'), studentJson('b')],
          templates: [
            template('t1', 'a', false),
            template('t2', 'b', false),
            template('t3', 'b', false),
          ],
        ),
      );
      expect(await db.templatesOf('10A', 'm'), hasLength(3));
      await db.applyChanges(
        page(
          students: [studentJson('a', removed: true)],
          templates: [template('t2', 'b', true)],
        ),
      );
      expect(await db.select(db.templates).get(), hasLength(1));
      await mark('b', 'present');
      await db.applyChanges(page(reset: true));
      expect(await db.select(db.templates).get(), isEmpty);
      expect(await db.watchPendingCount().first, 1);
    },
  );

  test('the database file is encrypted and needs its key', () async {
    final directory = await Directory.systemTemp.createTemp('schoolsmart');
    addTearDown(() => directory.delete(recursive: true));
    final file = File('${directory.path}/a.db');
    final first = AppDatabase.encrypted(file, 'a' * 64);
    await first.applyChanges(page(students: [studentJson('visible')]));
    await first.close();
    final raw = latin1.decode(await file.readAsBytes());
    expect(raw.contains('SQLite format 3'), isFalse);
    expect(raw.contains('visible'), isFalse);
    final reopened = AppDatabase.encrypted(file, 'a' * 64);
    expect(await reopened.select(reopened.students).get(), hasLength(1));
    await reopened.close();
    final wrong = AppDatabase.encrypted(file, 'b' * 64);
    await expectLater(wrong.select(wrong.students).get(), throwsA(anything));
    await wrong.close();
  });
}
