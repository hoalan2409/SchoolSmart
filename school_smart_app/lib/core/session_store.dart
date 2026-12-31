import 'dart:convert';
import 'dart:math';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../data/models.dart';

abstract interface class KeyValueStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureStore implements KeyValueStore {
  const SecureStore();

  static const _storage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

class SessionStore {
  SessionStore(this._store);

  static const _refreshToken = 'refresh_token';
  static const _user = 'user';
  static const _device = 'device_id';

  final KeyValueStore _store;

  Future<String?> refreshToken() => _store.read(_refreshToken);

  Future<void> saveRefreshToken(String token) =>
      _store.write(_refreshToken, token);

  Future<User?> user() async {
    final raw = await _store.read(_user);
    return raw == null
        ? null
        : User.fromJson(jsonDecode(raw) as Map<String, dynamic>);
  }

  Future<void> saveUser(User user) =>
      _store.write(_user, jsonEncode(user.toJson()));

  Future<void> clear() async {
    await _store.delete(_refreshToken);
    await _store.delete(_user);
  }

  Future<String> deviceId() => _persistent(_device, 16);

  Future<String> databaseKey(String userId) => _persistent('db_$userId', 32);

  Future<void> forgetDatabaseKey(String userId) => _store.delete('db_$userId');

  Future<String> _persistent(String key, int bytes) async {
    final existing = await _store.read(key);
    if (existing != null) return existing;
    final random = Random.secure();
    final value = [
      for (var i = 0; i < bytes; i++)
        random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ].join();
    await _store.write(key, value);
    return value;
  }
}
