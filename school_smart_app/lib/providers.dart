import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/api_client.dart';
import 'core/config.dart';
import 'core/session_store.dart';
import 'data/database.dart';
import 'data/models.dart';
import 'data/sync_service.dart';
import 'face/face_recognizer.dart';

final keyValueStoreProvider = Provider<KeyValueStore>(
  (_) => const SecureStore(),
);

final preferencesProvider = Provider<SharedPreferences>(
  (_) => throw UnimplementedError('overridden in main'),
);

final sessionStoreProvider = Provider(
  (ref) => SessionStore(ref.watch(keyValueStoreProvider)),
);

final apiProvider = Provider(
  (ref) => ApiClient(
    baseUrl: AppConfig.apiBaseUrl,
    sessions: ref.watch(sessionStoreProvider),
    onSessionEnded: () => ref.read(sessionProvider.notifier).expire(),
  ),
);

class SessionNotifier extends AsyncNotifier<User?> {
  @override
  Future<User?> build() async {
    final store = ref.watch(sessionStoreProvider);
    return await store.refreshToken() == null ? null : store.user();
  }

  Future<void> login(String username, String password) async {
    state = AsyncData(await ref.read(apiProvider).login(username, password));
  }

  Future<void> logout() async {
    final user = state.value;
    state = const AsyncData(null);
    await ref.read(apiProvider).logout();
    if (user == null) return;
    final file = await _databaseFile(user.id);
    for (final suffix in ['', '-wal', '-shm']) {
      final target = File('${file.path}$suffix');
      if (await target.exists()) await target.delete();
    }
    await ref.read(sessionStoreProvider).forgetDatabaseKey(user.id);
  }

  Future<void> expire() async {
    await ref.read(sessionStoreProvider).clear();
    state = const AsyncData(null);
  }
}

final sessionProvider = AsyncNotifierProvider<SessionNotifier, User?>(
  SessionNotifier.new,
);

Future<File> _databaseFile(String userId) async {
  final directory = await getApplicationSupportDirectory();
  return File(p.join(directory.path, 'schoolsmart_$userId.db'));
}

final databaseProvider = FutureProvider<AppDatabase>((ref) async {
  final user = await ref.watch(sessionProvider.future);
  if (user == null) throw StateError('signed out');
  final key = await ref.watch(sessionStoreProvider).databaseKey(user.id);
  final database = AppDatabase.encrypted(await _databaseFile(user.id), key);
  ref.onDispose(database.close);
  return database;
}, retry: (_, _) => null);

enum SyncPhase { idle, running, offline, failed }

class SyncNotifier extends Notifier<SyncPhase> {
  @override
  SyncPhase build() {
    final database = ref.watch(databaseProvider).value;
    if (database == null) return SyncPhase.idle;
    final service = SyncService(
      database,
      ref.watch(apiProvider),
      ref.watch(sessionStoreProvider).deviceId,
    );
    _service = service;
    final timer = Timer.periodic(const Duration(minutes: 5), (_) => run());
    ref.onDispose(() {
      timer.cancel();
      _service = null;
    });
    Future.microtask(run);
    return SyncPhase.idle;
  }

  SyncService? _service;

  Future<SyncPhase> run() async {
    final service = _service;
    if (service == null) return SyncPhase.idle;
    state = SyncPhase.running;
    SyncPhase result;
    try {
      await service.sync();
      result = SyncPhase.idle;
    } on ApiException catch (error) {
      result = error.isOffline ? SyncPhase.offline : SyncPhase.failed;
    } on Exception {
      result = SyncPhase.failed;
    }
    if (ref.mounted && identical(service, _service)) state = result;
    return result;
  }
}

final syncProvider = NotifierProvider<SyncNotifier, SyncPhase>(
  SyncNotifier.new,
);

Stream<T> _fromDatabase<T>(Ref ref, Stream<T> Function(AppDatabase) query) {
  final database = ref.watch(databaseProvider).value;
  return database == null ? const Stream.empty() : query(database);
}

final pendingCountProvider = StreamProvider(
  (ref) => _fromDatabase(ref, (db) => db.watchPendingCount()),
);

final rejectedCountProvider = StreamProvider(
  (ref) => _fromDatabase(ref, (db) => db.watchRejectedCount()),
);

final syncStateProvider = StreamProvider(
  (ref) => _fromDatabase(ref, (db) => db.watchSyncState()),
);

final classesProvider = StreamProvider(
  (ref) => _fromDatabase(ref, (db) => db.watchClasses()),
);

typedef RosterQuery = ({String? classId, String day});

final rosterProvider = StreamProvider.autoDispose
    .family<List<RosterEntry>, RosterQuery>(
      (ref, query) => _fromDatabase(
        ref,
        (db) => db.watchRoster(
          classId: query.classId,
          day: DateTime.parse(query.day),
        ),
      ),
    );

final studentProvider = FutureProvider.autoDispose
    .family<StudentDetails, String>(
      (ref, id) => ref.watch(apiProvider).student(id),
      retry: (_, _) => null,
    );

final usersProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(apiProvider).users(),
  retry: (_, _) => null,
);

final adminClassesProvider = FutureProvider.autoDispose(
  (ref) => ref.watch(apiProvider).classes(),
  retry: (_, _) => null,
);

final faceRecognizerProvider = FutureProvider<FaceRecognizer>(
  (_) => FaceRecognizer.load(),
  retry: (_, _) => null,
);

class LocaleNotifier extends Notifier<Locale> {
  static const _key = 'selected_language';

  @override
  Locale build() =>
      Locale(ref.watch(preferencesProvider).getString(_key) ?? 'vi');

  void select(String code) {
    state = Locale(code);
    ref.read(preferencesProvider).setString(_key, code);
  }
}

final localeProvider = NotifierProvider<LocaleNotifier, Locale>(
  LocaleNotifier.new,
);

class ThemeNotifier extends Notifier<ThemeMode> {
  static const _key = 'app_theme';

  @override
  ThemeMode build() =>
      ThemeMode.values.asNameMap()[ref
          .watch(preferencesProvider)
          .getString(_key)] ??
      ThemeMode.system;

  void select(ThemeMode mode) {
    state = mode;
    ref.read(preferencesProvider).setString(_key, mode.name);
  }
}

final themeProvider = NotifierProvider<ThemeNotifier, ThemeMode>(
  ThemeNotifier.new,
);
