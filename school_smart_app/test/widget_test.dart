import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:school_smart_app/core/api_client.dart';
import 'package:school_smart_app/data/database.dart';
import 'package:school_smart_app/main.dart';
import 'package:school_smart_app/providers.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'support.dart';

void main() {
  testWidgets('sign in, sync, mark a student absent, deliver it', (
    tester,
  ) async {
    tester.view
      ..physicalSize = const Size(1080, 2280)
      ..devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    SharedPreferences.setMockInitialValues({'selected_language': 'en'});
    final preferences = await SharedPreferences.getInstance();
    final delivered = <dynamic>[];
    var pulls = 0;
    final server = FakeServer((request, body) {
      switch (request.path) {
        case '/auth/login':
          return (body! as Map)['password'] == 'right'
              ? (200, session(1))
              : (401, {'code': 'bad_credentials', 'message': ''});
        case '/auth/me':
          return (
            200,
            {'id': 'u', 'username': 't', 'full_name': 'Lan', 'role': 'teacher'},
          );
        case '/attendance/batch':
          final records = (body! as Map)['records'] as List;
          delivered.addAll(records);
          return (
            200,
            [
              for (final r in records)
                {
                  'student_id': (r as Map)['student_id'],
                  'date': r['date'],
                  'outcome': 'applied',
                },
            ],
          );
        default:
          return (
            200,
            pulls++ == 0
                ? page(
                    reset: true,
                    classes: [classJson('10A')],
                    students: [studentJson('An')],
                  )
                : page(),
          );
      }
    });
    final db = AppDatabase(NativeDatabase.memory());
    addTearDown(db.close);

    Future<void> settle() async {
      for (var i = 0; i < 12; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump(const Duration(milliseconds: 100));
      }
    }

    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          preferencesProvider.overrideWithValue(preferences),
          keyValueStoreProvider.overrideWithValue(MemoryStore()),
          databaseProvider.overrideWith((ref) async => db),
          apiProvider.overrideWith(
            (ref) => ApiClient(
              baseUrl: 'http://test',
              sessions: ref.watch(sessionStoreProvider),
              onSessionEnded: () {},
              adapter: server,
            ),
          ),
        ],
        child: const SchoolSmartApp(),
      ),
    );
    await settle();

    await tester.enterText(find.byType(TextField).first, 't');
    await tester.enterText(find.byType(TextField).last, 'wrong');
    await tester.tap(find.byType(FilledButton));
    await settle();
    expect(find.text('Incorrect username or password.'), findsOneWidget);

    await tester.enterText(find.byType(TextField).last, 'right');
    await tester.tap(find.byType(FilledButton));
    await settle();
    expect(find.text('Hello, Lan'), findsOneWidget);

    await tester.tap(find.text('Attendance').last);
    await settle();
    expect(find.text('Student An'), findsOneWidget);
    await tester.tap(find.text('Not marked'));
    await settle();
    await tester.tap(find.text('Absent').last);
    await settle();
    expect(delivered.single['status'], 'absent');
    expect((await tester.runAsync(() => db.watchPendingCount().first)), 0);

    for (final tab in ['Students', 'Settings']) {
      await tester.tap(find.text(tab).last);
      await settle();
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox());
    await settle();
  });
}
