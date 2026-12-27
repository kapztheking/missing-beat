import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:missing_beat/party.dart';
import 'package:missing_beat/party_client.dart';
import 'package:missing_beat/party_protocol.dart';
import 'package:missing_beat/profile_store.dart';
import 'package:shared_preferences/shared_preferences.dart';

class FakePartyClient extends PartyClient {
  FakePartyClient() : super(api: 'http://party.test');

  final sent = <Map<String, dynamic>>[];

  @override
  Future<void> connect() async {}

  @override
  void send(Map<String, dynamic> message) {
    sent.add(message);
  }

  @override
  Future<void> create({
    required String name,
    required String difficulty,
    required String category,
  }) async {
    send({
      'type': 'create',
      'name': name,
      'difficulty': difficulty,
      'category': category,
    });
  }

  @override
  Future<void> join({required String name, required String code}) async {
    send({'type': 'join', 'name': name, 'code': code});
  }

  @override
  Future<void> leave() async {}

  @override
  Future<void> close() async {}
}

Map<String, dynamic> lobbyState({
  required bool host,
  String phase = 'lobby',
}) {
  return {
    'type': host ? 'welcome' : 'state',
    'token': 'token-1',
    'code': 'WXYZ',
    'qr': 'MBPARTY:WXYZ',
    'phase': phase,
    'hostId': 'p1',
    'difficulty': 'easy',
    'category': 'All',
    'you': {
      'id': host ? 'p1' : 'p2',
      'name': host ? 'Ada' : 'Bea',
      'host': host,
      'lives': 3,
      'score': 0,
      'answered': false,
      'eliminated': false,
    },
    'players': [
      {
        'id': 'p1',
        'name': 'Ada',
        'host': true,
        'lives': 3,
        'score': 0,
        'connected': true,
        'answered': false,
        'eliminated': false,
      },
      {
        'id': 'p2',
        'name': 'Bea',
        'host': false,
        'lives': 3,
        'score': 0,
        'connected': true,
        'answered': false,
        'eliminated': false,
      },
    ],
  };
}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await ProfileStore.resetForTests();
    await ProfileStore.ensureLoaded();
  });

  test('party codes and socket URLs normalize cleanly', () {
    expect(normalizePartyCode('mbparty:wxyz'), 'WXYZ');
    expect(isPartyCode('WXYZ'), isTrue);
    expect(isPartyCode('WIXY'), isFalse);
    expect(partySocketUrl('https://example.test'), 'wss://example.test/party');
    expect(partySocketUrl('http://127.0.0.1:8080'), 'ws://127.0.0.1:8080/party');
  });

  test('speed ranks award a decreasing point scale', () {
    expect(partySpeedPoints, [100, 80, 60, 50, 40, 30, 20, 10]);
    expect(partySpeedPointsForRank(1), 100);
    expect(partySpeedPointsForRank(2), 80);
    expect(partySpeedPointsForRank(3), 60);
    expect(partyPlaceLabel(1), '1st');
    expect(partyPlaceLabel(2), '2nd');
    expect(partyPlaceLabel(3), '3rd');
    expect(
      partyCorrectHeadline(correct: true, rank: 1, points: 100),
      'Correct! 1st (+100 pts)',
    );
    expect(
      partyCorrectHeadline(correct: true, rank: 2, points: 80),
      'Correct! 2nd (+80 pts)',
    );
    expect(partyCorrectHeadline(correct: false), 'Wrong');
  });

  test('legacy party snapshots still parse without speed fields', () {
    final snapshot = PartySnapshot.fromJson(lobbyState(host: true, phase: 'reveal')
      ..['you'] = {
        'id': 'p1',
        'name': 'Ada',
        'host': true,
        'lives': 3,
        'score': 100,
        'answered': true,
        'lastCorrect': true,
        'eliminated': false,
      });
    expect(snapshot.protocol, 1);
    expect(snapshot.youLastCorrect, isTrue);
    expect(snapshot.youLastRank, isNull);
    expect(snapshot.players.first.score, 0);
  });

  testWidgets('host and join entry points are reachable', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final client = FakePartyClient();
    await tester.pumpWidget(MaterialApp(home: PartyRoomPage(client: client)));
    expect(find.byKey(const ValueKey('party-host')), findsOneWidget);
    expect(find.byKey(const ValueKey('party-join')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('party-host')));
    await tester.pump();
    expect(find.text('Host a room'), findsOneWidget);
    expect(find.byKey(const ValueKey('party-create')), findsOneWidget);
    await tester.tap(find.text('Back'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('party-join')));
    await tester.pump();
    expect(find.byKey(const ValueKey('party-code')), findsOneWidget);
    expect(find.byKey(const ValueKey('party-scan')), findsOneWidget);
  });

  testWidgets('host lobby shows the room code and QR', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final client = FakePartyClient();
    await tester.pumpWidget(MaterialApp(home: PartyRoomPage(client: client)));
    await tester.tap(find.byKey(const ValueKey('party-host')));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('party-name')), 'Ada');
    await tester.tap(find.byKey(const ValueKey('party-create')));
    await tester.pump();
    expect(client.sent.single['type'], 'create');
    client.inject(lobbyState(host: true));
    await tester.pump();
    expect(find.byKey(const ValueKey('party-room-code')), findsOneWidget);
    expect(find.text('WXYZ'), findsOneWidget);
    expect(find.byKey(const ValueKey('party-qr')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('party-start')),
      80,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('party-start')), findsOneWidget);
    expect(find.text('Ada'), findsWidgets);
    expect(find.text('Bea'), findsOneWidget);
    final qr = tester.getRect(find.byKey(const ValueKey('party-qr')));
    expect(qr.left, greaterThanOrEqualTo(0));
    expect(qr.right, lessThanOrEqualTo(320));
  });

  testWidgets('join can type a code or use a scanned QR', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final client = FakePartyClient();
    await tester.pumpWidget(MaterialApp(
      home: PartyRoomPage(
        client: client,
        scanQr: (_) async => 'MBPARTY:WXYZ',
      ),
    ));
    await tester.tap(find.byKey(const ValueKey('party-join')));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('party-name')), 'Bea');
    await tester.tap(find.byKey(const ValueKey('party-scan')));
    await tester.pump();
    expect(client.sent.last['type'], 'join');
    expect(client.sent.last['code'], 'WXYZ');
    client.inject(lobbyState(host: false));
    await tester.pump();
    expect(find.text('Waiting for the host'), findsOneWidget);
    expect(find.byKey(const ValueKey('party-start')), findsNothing);
  });

  testWidgets('synced question, lives, and results fit a compact phone',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final client = FakePartyClient();
    await tester.pumpWidget(MaterialApp(home: PartyRoomPage(client: client)));
    client.inject({
      ...lobbyState(host: true, phase: 'question'),
      'question': {
        'index': 0,
        'clue': 'Sweet ___',
        'artist': 'Neil Diamond',
        'category': 'Classics',
        'mask': '_ _ _ _ _ _ _ _',
        'choices': ['Caroline', 'American', 'Michelle', 'Yesterday'],
        'deadline': DateTime.now().millisecondsSinceEpoch + 45000,
        'remainingMs': 45000,
      },
    });
    await tester.pump();
    expect(find.byKey(const ValueKey('party-question')), findsOneWidget);
    expect(find.text('Sweet ___'), findsOneWidget);
    expect(find.byKey(const ValueKey('party-choice-Caroline')), findsOneWidget);
    expect(find.text('♥♥♥'), findsNWidgets(2));
    await tester.tap(find.byKey(const ValueKey('party-choice-Caroline')));
    await tester.pump();
    expect(client.sent.last, {'type': 'answer', 'value': 'Caroline'});

    client.inject({
      ...lobbyState(host: true, phase: 'question'),
      'protocol': 2,
      'scoring': 'speed',
      'leaderIds': ['p1'],
      'you': {
        'id': 'p1',
        'name': 'Ada',
        'host': true,
        'lives': 3,
        'score': 100,
        'answered': true,
        'lastCorrect': true,
        'lastRank': 1,
        'lastPoints': 100,
        'eliminated': false,
      },
      'players': [
        {
          'id': 'p1',
          'name': 'Ada',
          'host': true,
          'lives': 3,
          'score': 100,
          'connected': true,
          'answered': true,
          'lastRank': 1,
          'lastPoints': 100,
          'leading': true,
          'eliminated': false,
        },
        {
          'id': 'p2',
          'name': 'Bea',
          'host': false,
          'lives': 3,
          'score': 0,
          'connected': true,
          'answered': false,
          'eliminated': false,
        },
      ],
      'question': {
        'index': 0,
        'clue': 'Sweet ___',
        'artist': 'Neil Diamond',
        'category': 'Classics',
        'mask': '_ _ _ _ _ _ _ _',
        'choices': ['Caroline', 'American', 'Michelle', 'Yesterday'],
        'deadline': DateTime.now().millisecondsSinceEpoch + 45000,
        'remainingMs': 45000,
      },
    });
    await tester.pump();
    expect(find.byKey(const ValueKey('party-locked-in')), findsOneWidget);
    expect(find.text('Correct! 1st (+100 pts). Waiting for the others…'),
        findsOneWidget);
    expect(find.byKey(const ValueKey('party-leader')), findsOneWidget);
    expect(find.text('Ada leads · 100 pts'), findsOneWidget);
    expect(find.byKey(const ValueKey('party-lead-p1')), findsOneWidget);

    client.inject({
      ...lobbyState(host: true, phase: 'reveal'),
      'protocol': 2,
      'scoring': 'speed',
      'leaderIds': ['p1'],
      'you': {
        'id': 'p1',
        'name': 'Ada',
        'host': true,
        'lives': 3,
        'score': 100,
        'answered': true,
        'lastCorrect': true,
        'lastRank': 1,
        'lastPoints': 100,
        'eliminated': false,
      },
      'players': [
        {
          'id': 'p1',
          'name': 'Ada',
          'host': true,
          'lives': 3,
          'score': 100,
          'connected': true,
          'answered': true,
          'lastRank': 1,
          'lastPoints': 100,
          'leading': true,
          'eliminated': false,
        },
        {
          'id': 'p2',
          'name': 'Bea',
          'host': false,
          'lives': 3,
          'score': 80,
          'connected': true,
          'answered': true,
          'lastRank': 2,
          'lastPoints': 80,
          'leading': false,
          'eliminated': false,
        },
      ],
      'question': {
        'index': 0,
        'clue': 'Sweet ___',
        'artist': 'Neil Diamond',
        'category': 'Classics',
        'mask': '_ _ _ _ _ _ _ _',
        'choices': ['Caroline', 'American', 'Michelle', 'Yesterday'],
        'deadline': DateTime.now().millisecondsSinceEpoch,
        'remainingMs': 0,
        'answer': 'Caroline',
        'title': 'Sweet Caroline',
      },
      'reveal': {
        'answer': 'Caroline',
        'title': 'Sweet Caroline',
        'artist': 'Neil Diamond',
        'placements': [
          {
            'id': 'p1',
            'name': 'Ada',
            'correct': true,
            'timedOut': false,
            'rank': 1,
            'points': 100,
            'score': 100,
            'lives': 3,
            'eliminated': false,
          },
          {
            'id': 'p2',
            'name': 'Bea',
            'correct': true,
            'timedOut': false,
            'rank': 2,
            'points': 80,
            'score': 80,
            'lives': 3,
            'eliminated': false,
          },
        ],
      },
    });
    await tester.pump();
    expect(find.byKey(const ValueKey('party-feedback')), findsOneWidget);
    expect(find.text('Correct! 1st (+100 pts)'), findsOneWidget);
    expect(find.byKey(const ValueKey('party-feedback-correct')), findsOneWidget);
    expect(find.text('Ada'), findsWidgets);
    expect(find.text('Sweet Caroline — Neil Diamond'), findsOneWidget);
    expect(find.text('1st  Ada  +100 pts'), findsOneWidget);
    expect(find.text('2nd  Bea  +80 pts'), findsOneWidget);
    expect(find.byKey(const ValueKey('party-result')), findsNothing);

    client.inject({
      ...lobbyState(host: true, phase: 'results'),
      'result': 'Ada wins',
      'winner': 'Ada',
      'standings': [
        {
          'id': 'p1',
          'name': 'Ada',
          'score': 300,
          'lives': 2,
          'place': 1,
          'eliminated': false,
        },
        {
          'id': 'p2',
          'name': 'Bea',
          'score': 0,
          'lives': 0,
          'place': 2,
          'eliminated': true,
        },
      ],
    });
    await tester.pump();
    expect(find.byKey(const ValueKey('party-result')), findsOneWidget);
    expect(find.text('Ada wins'), findsOneWidget);
    expect(find.byKey(const ValueKey('party-play-again')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('party-play-again')));
    await tester.pump();
    expect(client.sent.last['type'], 'playAgain');
  });
}
