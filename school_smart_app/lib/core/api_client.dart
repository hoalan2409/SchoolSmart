import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';

import '../data/models.dart';
import 'session_store.dart';

class ApiException implements Exception {
  const ApiException(this.code, this.message);

  static const offline = ApiException('offline', 'offline');

  final String code;
  final String message;

  bool get isOffline => code == 'offline';
  bool get isUnauthorized => code == 'unauthorized';

  @override
  String toString() => message;
}

class ApiClient {
  ApiClient({
    required String baseUrl,
    required this._sessions,
    required this.onSessionEnded,
    HttpClientAdapter? adapter,
  }) : _dio = Dio(
         BaseOptions(
           baseUrl: baseUrl,
           connectTimeout: const Duration(seconds: 10),
           sendTimeout: const Duration(seconds: 30),
           receiveTimeout: const Duration(seconds: 30),
           validateStatus: (_) => true,
         ),
       ) {
    if (adapter != null) _dio.httpClientAdapter = adapter;
  }

  final Dio _dio;
  final SessionStore _sessions;
  final void Function() onSessionEnded;

  String? _accessToken;
  Future<void>? _refreshing;

  Future<User> login(String username, String password) async {
    final session = await _send('POST', '/auth/login', {
      'username': username,
      'password': password,
    });
    await _adopt(session as Map<String, dynamic>);
    final user = User.fromJson(
      await _authorized('GET', '/auth/me') as Map<String, dynamic>,
    );
    await _sessions.saveUser(user);
    return user;
  }

  Future<void> logout() async {
    final token = await _sessions.refreshToken();
    _accessToken = null;
    await _sessions.clear();
    if (token == null) return;
    try {
      await _send('POST', '/auth/logout', {'refresh_token': token});
    } on ApiException {
      return;
    }
  }

  Future<void> changePassword(String current, String next) async {
    final session = await _authorized('PUT', '/auth/password', {
      'current_password': current,
      'new_password': next,
    });
    await _adopt(session as Map<String, dynamic>);
  }

  Future<Map<String, dynamic>> pull(int cursor, String scope) async =>
      await _authorized('GET', '/sync', null, {'since': cursor, 'scope': scope})
          as Map<String, dynamic>;

  Future<List<Map<String, dynamic>>> submitAttendance(
    String deviceId,
    List<Map<String, dynamic>> records,
  ) async {
    final outcomes = await _authorized('POST', '/attendance/batch', {
      'device_id': deviceId,
      'records': records,
    });
    return (outcomes as List).cast<Map<String, dynamic>>();
  }

  Future<ClassReport> report(String classId, String from, String to) async {
    final json = await _authorized('GET', '/attendance/report', null, {
      'class_id': classId,
      'from': from,
      'to': to,
    }) as Map<String, dynamic>;
    return ClassReport(
      json['days'] as int,
      _list(json['students'], ReportRow.fromJson),
    );
  }

  Future<StudentDetails> student(String id) async =>
      _student(await _authorized('GET', '/students/$id'));

  Future<StudentDetails> saveStudent(StudentDetails student) async => _student(
    student.id.isEmpty
        ? await _authorized('POST', '/students', student.toInput())
        : await _authorized(
            'PUT',
            '/students/${student.id}',
            student.toInput(),
          ),
  );

  Future<void> deleteStudent(String id) =>
      _authorized('DELETE', '/students/$id');

  Future<StudentDetails> enrollFace(
    String id, {
    required String guardian,
    required String model,
    required List<List<double>> embeddings,
  }) async => _student(
    await _authorized('PUT', '/students/$id/faces', {
      'consent_guardian': guardian,
      'model': model,
      'embeddings': [for (final e in embeddings) encodeEmbedding(e)],
    }),
  );

  Future<void> eraseFace(String id) =>
      _authorized('DELETE', '/students/$id/faces');

  Future<List<SchoolClass>> classes() async =>
      _list(await _authorized('GET', '/classes'), SchoolClass.fromJson);

  Future<void> createClass(String name) =>
      _authorized('POST', '/classes', {'name': name});

  Future<void> updateClass(String id, {String? name, bool? isActive}) =>
      _authorized('PATCH', '/classes/$id', {
        'name': ?name,
        'is_active': ?isActive,
      });

  Future<Set<String>> classTeachers(String id) async {
    final json = await _authorized(
      'GET',
      '/classes/$id/teachers',
    ) as Map<String, dynamic>;
    return (json['user_ids'] as List).cast<String>().toSet();
  }

  Future<void> setClassTeachers(String id, Set<String> userIds) => _authorized(
    'PUT',
    '/classes/$id/teachers',
    {'user_ids': userIds.toList()},
  );

  Future<List<User>> users() async =>
      _list(await _authorized('GET', '/users'), User.fromJson);

  Future<void> createUser({
    required String username,
    required String fullName,
    required String password,
    required String role,
  }) => _authorized('POST', '/users', {
    'username': username,
    'full_name': fullName,
    'password': password,
    'role': role,
  });

  Future<void> updateUser(String id, {bool? isActive, String? password}) =>
      _authorized('PATCH', '/users/$id', {
        'is_active': ?isActive,
        'password': ?password,
      });

  static String encodeEmbedding(List<double> values) {
    final data = ByteData(values.length * 4);
    for (final (i, value) in values.indexed) {
      data.setFloat32(i * 4, value, Endian.little);
    }
    return base64Encode(data.buffer.asUint8List());
  }

  static List<double> decodeEmbedding(Uint8List bytes) {
    final data = ByteData.sublistView(bytes);
    return [
      for (var i = 0; i + 4 <= bytes.length; i += 4)
        data.getFloat32(i, Endian.little),
    ];
  }

  StudentDetails _student(Object? json) =>
      StudentDetails.fromJson(json! as Map<String, dynamic>);

  List<T> _list<T>(Object? json, T Function(Map<String, dynamic>) parse) => [
    for (final item in json! as List) parse(item as Map<String, dynamic>),
  ];

  Future<void> _adopt(Map<String, dynamic> session) async {
    await _sessions.saveRefreshToken(session['refresh_token'] as String);
    _accessToken = session['access_token'] as String;
  }

  Future<Object?> _authorized(
    String method,
    String path, [
    Object? body,
    Map<String, dynamic>? query,
  ]) async {
    if (_accessToken == null) await _refresh();
    final used = _accessToken;
    try {
      return await _send(method, path, body, query, used);
    } on ApiException catch (error) {
      if (!error.isUnauthorized) rethrow;
    }
    if (_accessToken == used) await _refresh();
    return _send(method, path, body, query, _accessToken);
  }

  Future<void> _refresh() =>
      _refreshing ??= _renew().whenComplete(() => _refreshing = null);

  Future<void> _renew() async {
    final token = await _sessions.refreshToken();
    try {
      if (token == null) {
        throw const ApiException('unauthorized', 'signed out');
      }
      final session = await _send('POST', '/auth/refresh', {
        'refresh_token': token,
      });
      await _adopt(session as Map<String, dynamic>);
    } on ApiException catch (error) {
      if (error.isUnauthorized) {
        _accessToken = null;
        onSessionEnded();
      }
      rethrow;
    }
  }

  Future<Object?> _send(
    String method,
    String path, [
    Object? body,
    Map<String, dynamic>? query,
    String? token,
  ]) async {
    final Response<Object?> response;
    try {
      response = await _dio.request<Object?>(
        path,
        data: body,
        queryParameters: query,
        options: Options(
          method: method,
          headers: {if (token != null) 'Authorization': 'Bearer $token'},
        ),
      );
    } on DioException {
      throw ApiException.offline;
    }
    final status = response.statusCode ?? 0;
    if (status >= 200 && status < 300) return response.data;
    final data = response.data;
    if (data is Map<String, dynamic> && data['code'] is String) {
      throw ApiException(data['code'] as String, '${data['message']}');
    }
    throw status >= 502 && status <= 504
        ? ApiException.offline
        : ApiException('internal', 'HTTP $status');
  }
}
