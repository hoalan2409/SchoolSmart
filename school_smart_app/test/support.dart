import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:school_smart_app/core/session_store.dart';

class MemoryStore implements KeyValueStore {
  final values = <String, String>{};

  @override
  Future<String?> read(String key) async => values[key];

  @override
  Future<void> write(String key, String value) async => values[key] = value;

  @override
  Future<void> delete(String key) async => values.remove(key);
}

typedef Handler = (int, Object?) Function(RequestOptions request, Object? body);

class FakeServer implements HttpClientAdapter {
  FakeServer(this.handler);

  Handler handler;
  bool offline = false;
  final log = <String>[];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    await Future<void>.delayed(const Duration(milliseconds: 5));
    if (offline) {
      throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      );
    }
    log.add('${options.method} ${options.path}');
    final (status, body) = handler(options, options.data);
    return ResponseBody.fromString(
      body == null ? '' : jsonEncode(body),
      status,
      headers: {
        if (body != null) 'content-type': ['application/json'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> session(int n) => {
  'access_token': 'access$n',
  'refresh_token': 'refresh$n',
  'expires_in': 900,
};

Map<String, dynamic> page({
  bool reset = false,
  bool hasMore = false,
  int cursor = 1,
  List<Map<String, dynamic>> classes = const [],
  List<Map<String, dynamic>> students = const [],
  List<Map<String, dynamic>> templates = const [],
  List<Map<String, dynamic>> attendance = const [],
}) => {
  'reset': reset,
  'scope': 'all',
  'cursor': cursor,
  'has_more': hasMore,
  'classes': classes,
  'students': students,
  'templates': templates,
  'attendance': attendance,
};

Map<String, dynamic> classJson(String id) => {
  'id': id,
  'name': id,
  'is_active': true,
};

Map<String, dynamic> studentJson(
  String id, {
  String classId = '10A',
  bool removed = false,
}) => {
  'id': id,
  'code': 'C-$id',
  'full_name': 'Student $id',
  'class_id': classId,
  'removed': removed,
};

Map<String, dynamic> attendanceJson(
  String studentId,
  String date,
  String status,
  DateTime at,
) => {
  'student_id': studentId,
  'date': date,
  'status': status,
  'method': 'manual',
  'similarity': null,
  'captured_at': at.toUtc().toIso8601String(),
};
