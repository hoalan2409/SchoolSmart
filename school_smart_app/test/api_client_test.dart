import 'package:flutter_test/flutter_test.dart';
import 'package:school_smart_app/core/api_client.dart';
import 'package:school_smart_app/core/session_store.dart';

import 'support.dart';

void main() {
  late MemoryStore store;
  late int ended;

  ApiClient client(FakeServer server) => ApiClient(
    baseUrl: 'http://test',
    sessions: SessionStore(store),
    onSessionEnded: () => ended++,
    adapter: server,
  );

  setUp(() {
    store = MemoryStore()..values['refresh_token'] = 'refresh0';
    ended = 0;
  });

  test('parallel requests share one refresh and rotate the token', () async {
    final server = FakeServer((request, body) {
      if (request.path == '/auth/refresh') return (200, session(1));
      expect(request.headers['Authorization'], 'Bearer access1');
      return (200, <Object>[]);
    });
    final api = client(server);
    await Future.wait([api.classes(), api.users(), api.classes()]);
    expect(server.log.where((l) => l.contains('refresh')), hasLength(1));
    expect(store.values['refresh_token'], 'refresh1');
  });

  test('an expired access token is renewed and the request repeated', () async {
    var refreshes = 0;
    final server = FakeServer((request, body) {
      if (request.path == '/auth/refresh') return (200, session(++refreshes));
      return request.headers['Authorization'] == 'Bearer access2'
          ? (200, <Object>[])
          : (401, {'code': 'unauthorized', 'message': ''});
    });
    expect(await client(server).classes(), isEmpty);
    expect(refreshes, 2);
    expect(ended, 0);
  });

  test('a rejected refresh ends the session, being offline does not', () async {
    final server = FakeServer(
      (_, _) => (401, {'code': 'unauthorized', 'message': ''}),
    );
    final api = client(server..offline = true);
    await expectLater(
      api.classes(),
      throwsA(isA<ApiException>().having((e) => e.isOffline, 'offline', true)),
    );
    expect(ended, 0);
    server.offline = false;
    await expectLater(api.classes(), throwsA(isA<ApiException>()));
    expect(ended, 1);
  });

  test('server messages and gateway errors are mapped', () async {
    var reply = (409, {'code': 'conflict', 'message': 'taken'} as Object?);
    final server = FakeServer(
      (request, _) =>
          request.path == '/auth/refresh' ? (200, session(1)) : reply,
    );
    final api = client(server);
    await expectLater(
      api.createClass('x'),
      throwsA(isA<ApiException>().having((e) => e.message, 'message', 'taken')),
    );
    reply = (503, null);
    await expectLater(
      api.createClass('x'),
      throwsA(isA<ApiException>().having((e) => e.isOffline, 'offline', true)),
    );
  });
}
