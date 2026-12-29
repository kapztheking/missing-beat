import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:missing_beat/party_client.dart';
import 'package:missing_beat/party_protocol.dart';
import 'package:web_socket_channel/io.dart';

Map<String, dynamic> welcomePayload({String name = 'Kapz'}) => {
      'type': 'welcome',
      'token': 'token-1',
      'code': 'WXYZ',
      'qr': 'MBPARTY:WXYZ',
      'phase': 'lobby',
      'hostId': 'p1',
      'difficulty': 'easy',
      'category': 'R&B',
      'you': {
        'id': 'p1',
        'name': name,
        'host': true,
        'lives': 3,
        'score': 0,
        'answered': false,
        'eliminated': false,
      },
      'players': [
        {
          'id': 'p1',
          'name': name,
          'host': true,
          'lives': 3,
          'score': 0,
          'connected': true,
          'answered': false,
          'eliminated': false,
        },
      ],
    };

class PartyTestServer {
  PartyTestServer(this.server);

  final HttpServer server;
  int healthFailures = 0;
  int healthHits = 0;
  int createHits = 0;
  Map<String, dynamic>? lastEnter;
  Duration welcomeDelay = Duration.zero;
  bool dropNextWelcome = false;
  String? joinError;

  String get api => 'http://127.0.0.1:${server.port}';

  static Future<PartyTestServer> start() async {
    final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
    final harness = PartyTestServer(server);
    server.listen(harness._handle);
    return harness;
  }

  Future<void> _handle(HttpRequest request) async {
    if (request.uri.path == '/health') {
      healthHits += 1;
      if (healthFailures > 0) {
        healthFailures -= 1;
        request.response.statusCode = 503;
        await request.response.close();
        return;
      }
      request.response.headers.contentType = ContentType.json;
      request.response.write(jsonEncode({'status': 'ok', 'partyRooms': 0}));
      await request.response.close();
      return;
    }
    if (request.uri.path == '/party' &&
        WebSocketTransformer.isUpgradeRequest(request)) {
      final socket = await WebSocketTransformer.upgrade(request);
      socket.listen((raw) async {
        final message = jsonDecode(raw as String) as Map<String, dynamic>;
        if (message['type'] == 'ping') {
          socket.add(jsonEncode({'type': 'pong'}));
          return;
        }
        if (message['type'] == 'create' || message['type'] == 'join') {
          lastEnter = message;
          createHits += 1;
          if (message['type'] == 'join' && joinError != null) {
            socket.add(jsonEncode({'type': 'error', 'error': joinError}));
            return;
          }
          if (dropNextWelcome) {
            dropNextWelcome = false;
            return;
          }
          if (welcomeDelay > Duration.zero) {
            await Future<void>.delayed(welcomeDelay);
          }
          socket.add(jsonEncode(
              welcomePayload(name: '${message['name'] ?? 'Kapz'}')));
        }
      });
      return;
    }
    request.response.statusCode = 404;
    await request.response.close();
  }

  Future<void> close() => server.close(force: true);
}

PartyClient clientFor(PartyTestServer server, {Duration? wakeTimeout}) {
  return PartyClient(
    api: server.api,
    socketFactory: (uri) => IOWebSocketChannel.connect(uri),
    wakeTimeout: wakeTimeout ?? const Duration(seconds: 4),
    connectAttemptTimeout: const Duration(seconds: 2),
    healthAttemptTimeout: const Duration(seconds: 2),
    replyTimeout: const Duration(milliseconds: 400),
    retryDelay: const Duration(milliseconds: 40),
  );
}

void main() {
  test('health and socket URLs stay aligned with the API origin', () {
    expect(partyHealthUrl('https://missing-beat-api.onrender.com'),
        'https://missing-beat-api.onrender.com/health');
    expect(partySocketUrl('https://missing-beat-api.onrender.com'),
        'wss://missing-beat-api.onrender.com/party');
  });

  test('create waits for the socket and welcome after a cold-start 503',
      () async {
    final server = await PartyTestServer.start();
    server.healthFailures = 2;
    final client = clientFor(server);
    addTearDown(() async {
      await client.close();
      await server.close();
    });
    await client.create(name: 'Kapz', difficulty: 'easy', category: 'R&B');
    expect(client.code, 'WXYZ');
    expect(server.healthHits, greaterThanOrEqualTo(3));
    expect(server.createHits, 1);
    expect(server.lastEnter?['countdown'], isTrue);
  });

  test('join recovers after the server wakes up', () async {
    final server = await PartyTestServer.start();
    server.healthFailures = 1;
    final client = clientFor(server);
    addTearDown(() async {
      await client.close();
      await server.close();
    });
    await client.join(name: 'Bea', code: 'WXYZ');
    expect(client.code, 'WXYZ');
    expect(server.createHits, 1);
    expect(server.lastEnter?['countdown'], isTrue);
  });

  test('slow welcome still completes instead of hanging silently', () async {
    final server = await PartyTestServer.start();
    server.welcomeDelay = const Duration(milliseconds: 120);
    final client = clientFor(server);
    addTearDown(() async {
      await client.close();
      await server.close();
    });
    await client.create(
        name: 'Kapz', difficulty: 'easy', category: 'R&B · 90s');
    expect(client.token, 'token-1');
  });

  test('unreachable server fails clearly and leaves the client retryable',
      () async {
    final client = PartyClient(
      api: 'http://127.0.0.1:1',
      socketFactory: (uri) => IOWebSocketChannel.connect(uri),
      healthCheck: (_) async => throw const SocketException('offline'),
      wakeTimeout: const Duration(milliseconds: 250),
      connectAttemptTimeout: const Duration(milliseconds: 80),
      healthAttemptTimeout: const Duration(milliseconds: 80),
      replyTimeout: const Duration(milliseconds: 80),
      retryDelay: const Duration(milliseconds: 30),
    );
    addTearDown(client.close);
    await expectLater(
      client.create(name: 'Kapz', difficulty: 'easy', category: 'R&B'),
      throwsA(predicate(
          (error) => friendlyPartyError(error!) == partyUnreachableMessage)),
    );

    final server = await PartyTestServer.start();
    final recovered = clientFor(server);
    addTearDown(() async {
      await recovered.close();
      await server.close();
    });
    await recovered.create(name: 'Kapz', difficulty: 'easy', category: 'All');
    expect(recovered.code, 'WXYZ');
  });

  test('join surfaces a missing-room error without retrying forever', () async {
    final server = await PartyTestServer.start();
    server.joinError = 'Room not found';
    final client = clientFor(server);
    addTearDown(() async {
      await client.close();
      await server.close();
    });
    await expectLater(
      client.join(name: 'Bea', code: 'WXYZ'),
      throwsA(predicate((error) => '$error'.contains('Room not found'))),
    );
    expect(server.createHits, 1);
  });
}
