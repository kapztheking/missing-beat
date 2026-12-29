import 'dart:async';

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
  Future<void> warmUp() async {}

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

class SlowPartyClient extends FakePartyClient {
  final gate = Completer<void>();

  @override
  Future<void> create({
    required String name,
    required String difficulty,
    required String category,
  }) async {
    await gate.future;
    return super.create(
        name: name, difficulty: difficulty, category: category);
  }
}

class FailingPartyClient extends FakePartyClient {
  @override
  Future<void> create({
    required String name,
    required String difficulty,
    required String category,
  }) async {
    throw Exception(partyUnreachableMessage);
  }

  @override
  Future<void> join({required String name, required String code}) async {
    throw Exception(partyUnreachableMessage);
  }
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
    expect(partyHealthUrl('https://example.test/'), 'https://example.test/health');
    expect(partyHealthUrl('http://127.0.0.1:8080'), 'http://127.0.0.1:8080/health');
    expect(friendlyPartyError(Exception('Room not found')), 'Room not found');
    expect(
      friendlyPartyError(TimeoutException('late')),
      partyUnreachableMessage,
    );
  });

  test('speed ranks award a decreasing point scale', () {
    expect(partyMaxPlayers, 20);
    expect(partyMinPlayers, 2);
    expect(partySpeedPoints, [
      100, 95, 90, 85, 80, 75, 70, 65, 60, 55, 50, 45, 40, 35, 30, 25, 20, 15, 11,
      10,
    ]);
    expect(partySpeedPoints.length, 20);
    for (var rank = 1; rank < partySpeedPoints.length; rank++) {
      expect(partySpeedPoints[rank], lessThan(partySpeedPoints[rank - 1]));
      expect(partySpeedPoints[rank], greaterThanOrEqualTo(10));
    }
    expect(partySpeedPointsForRank(1), 100);
    expect(partySpeedPointsForRank(2), 95);
    expect(partySpeedPointsForRank(3), 90);
    expect(partySpeedPointsForRank(9), 60);
    expect(partySpeedPointsForRank(20), 10);
    expect(partyPlaceLabel(1), '1st');
    expect(partyPlaceLabel(2), '2nd');
    expect(partyPlaceLabel(3), '3rd');
    expect(partyPlaceLabel(20), '20th');
    expect(
      partyCorrectHeadline(correct: true, rank: 1, points: 100),
      'Correct! 1st (+100 pts)',
    );
    expect(
      partyCorrectHeadline(correct: true, rank: 2, points: 95),
      'Correct! 2nd (+95 pts)',
    );
    expect(
      partyCorrectHeadline(correct: true, rank: 20, points: 10),
      'Correct! 20th (+10 pts)',
    );
    expect(partyCorrectHeadline(correct: false), 'Wrong');
  });

  test('countdown rules and digits match party play', () {
    expect(partyCountdownMs, 3000);
    expect(partyCountdownDigit(3000), 3);
    expect(partyCountdownDigit(2001), 3);
    expect(partyCountdownDigit(2000), 2);
    expect(partyCountdownDigit(1000), 1);
    expect(partyCountdownDigit(1), 1);
    expect(partyCountdownRules('easy'), [
      partyRuleGuessWord,
      partyRuleArtistUnderneath,
      partyRuleTapWord,
      partyRuleFastestFinger,
    ]);
    expect(partyCountdownRules('hard'), [
      partyRuleGuessWord,
      partyRuleArtistUnderneath,
      partyRuleTypeWord,
      partyRuleFastestFinger,
    ]);
    expect(partyRuleGuessWord, 'Guess the missing word in the song title.');
    expect(partyRuleArtistUnderneath, 'The artist is shown underneath.');
    expect(partyRuleFastestFinger, 'Fastest finger gets the most points.');
  });

  test('countdown snapshots parse remaining time and keep legacy fields', () {
    final snapshot = PartySnapshot.fromJson({
      ...lobbyState(host: true, phase: 'countdown'),
      'countdownDeadline': 4000,
      'countdownRemainingMs': 1800,
      'speedPoints': partySpeedPoints,
      'question': null,
    });
    expect(snapshot.isCountdown, isTrue);
    expect(snapshot.question, isNull);
    expect(snapshot.countdownDeadline, 4000);
    expect(snapshot.countdownRemainingMs, 1800);
    expect(snapshot.speedPoints, partySpeedPoints);
    expect(snapshot.code, 'WXYZ');
    expect(snapshot.you?['lives'], 3);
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

  testWidgets('R&B decade chips show a clear selected default', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final client = FakePartyClient();
    await tester.pumpWidget(MaterialApp(home: PartyRoomPage(client: client)));
    await tester.tap(find.byKey(const ValueKey('party-host')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('party-category')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('R&B').last);
    await tester.pumpAndSettle();
    final allRnB = tester.widget<FilterChip>(
        find.byKey(const ValueKey('party-genre-all-R&B')));
    expect(allRnB.selected, isTrue);
    await tester.tap(find.byKey(const ValueKey('party-genre-decade-R&B-90s')));
    await tester.pump();
    expect(
      tester
          .widget<FilterChip>(
              find.byKey(const ValueKey('party-genre-decade-R&B-90s')))
          .selected,
      isTrue,
    );
    expect(
      tester
          .widget<FilterChip>(find.byKey(const ValueKey('party-genre-all-R&B')))
          .selected,
      isFalse,
    );
    await tester.tap(find.byKey(const ValueKey('party-create')));
    await tester.pump();
    expect(client.sent.single['category'], 'R&B · 90s');
  });

  testWidgets('creating a room shows connecting feedback until welcome',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final client = SlowPartyClient();
    await tester.pumpWidget(MaterialApp(home: PartyRoomPage(client: client)));
    await tester.tap(find.byKey(const ValueKey('party-host')));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('party-name')), 'Kapz');
    await tester.tap(find.byKey(const ValueKey('party-create')));
    await tester.pump();
    expect(find.byKey(const ValueKey('party-connecting')), findsOneWidget);
    expect(find.text(partyConnectingMessage), findsOneWidget);
    expect(find.text('Creating room…'), findsOneWidget);
    client.gate.complete();
    await tester.pump();
    client.inject(lobbyState(host: true));
    await tester.pump();
    expect(find.byKey(const ValueKey('party-room-code')), findsOneWidget);
    expect(find.byKey(const ValueKey('party-connecting')), findsNothing);
  });

  testWidgets('create and join failures reset the button and show an error',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final client = FailingPartyClient();
    await tester.pumpWidget(MaterialApp(home: PartyRoomPage(client: client)));
    await tester.tap(find.byKey(const ValueKey('party-host')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('party-create')));
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const ValueKey('party-error')), findsOneWidget);
    expect(find.text(partyUnreachableMessage), findsOneWidget);
    expect(find.text('Create room'), findsOneWidget);
    expect(find.byKey(const ValueKey('party-connecting')), findsNothing);
    await tester.tap(find.text('Back'));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('party-join')));
    await tester.pump();
    await tester.enterText(find.byKey(const ValueKey('party-code')), 'WXYZ');
    await tester.tap(find.byKey(const ValueKey('party-join-submit')));
    await tester.pump();
    await tester.pump();
    expect(find.text(partyUnreachableMessage), findsOneWidget);
    expect(find.text('Join room'), findsOneWidget);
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
    final qr = tester.getRect(find.byKey(const ValueKey('party-qr')));
    expect(qr.left, greaterThanOrEqualTo(0));
    expect(qr.right, lessThanOrEqualTo(320));
    await tester.scrollUntilVisible(
      find.text('Bea'),
      80,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.text('Ada'), findsWidgets);
    expect(find.text('Bea'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('party-start')),
      80,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('party-start')), findsOneWidget);
    expect(find.byKey(const ValueKey('party-points-breakdown')), findsOneWidget);
    expect(find.byKey(const ValueKey('party-points-rank-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('party-points-rank-20')), findsOneWidget);
    expect(find.text('1st  100'), findsOneWidget);
    expect(find.text('20th  10'), findsOneWidget);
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
          'score': 95,
          'connected': true,
          'answered': true,
          'lastRank': 2,
          'lastPoints': 95,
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
            'points': 95,
            'score': 95,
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
    expect(find.text('2nd  Bea  +95 pts'), findsOneWidget);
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

  testWidgets('countdown splash shows rules and compact points on a small phone',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final client = FakePartyClient();
    await tester.pumpWidget(MaterialApp(home: PartyRoomPage(client: client)));
    client.inject({
      ...lobbyState(host: true, phase: 'countdown'),
      'difficulty': 'easy',
      'countdownDeadline': DateTime.now().millisecondsSinceEpoch + 3000,
      'countdownRemainingMs': 3000,
      'speedPoints': partySpeedPoints,
    });
    await tester.pump();
    expect(find.byKey(const ValueKey('party-countdown')), findsOneWidget);
    expect(find.byKey(const ValueKey('party-countdown-digit')), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text(partyRuleGuessWord), findsOneWidget);
    expect(find.text(partyRuleArtistUnderneath), findsOneWidget);
    expect(find.text(partyRuleTapWord), findsOneWidget);
    expect(find.text(partyRuleFastestFinger), findsOneWidget);
    expect(find.text(partyPointsCompactSummary), findsOneWidget);
    expect(find.text(partyPointsCompactFloor), findsOneWidget);
    expect(find.byKey(const ValueKey('party-question')), findsNothing);
    expect(find.byKey(const ValueKey('party-choice-Caroline')), findsNothing);
    expect(find.byKey(const ValueKey('party-answer')), findsNothing);
    expect(tester.takeException(), isNull);
    final overlay = tester.getRect(find.byKey(const ValueKey('party-countdown')));
    expect(overlay.left, greaterThanOrEqualTo(0));
    expect(overlay.right, lessThanOrEqualTo(320));
    expect(overlay.top, greaterThanOrEqualTo(0));
    expect(overlay.bottom, lessThanOrEqualTo(568));

    client.inject({
      ...lobbyState(host: false, phase: 'countdown'),
      'difficulty': 'hard',
      'countdownDeadline': DateTime.now().millisecondsSinceEpoch + 1500,
      'countdownRemainingMs': 1500,
    });
    await tester.pump();
    expect(find.text('2'), findsOneWidget);
    expect(find.text(partyRuleTypeWord), findsOneWidget);
    expect(find.text(partyRuleTapWord), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lobby points breakdown fits a compact phone', (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final client = FakePartyClient();
    await tester.pumpWidget(MaterialApp(home: PartyRoomPage(client: client)));
    client.inject(lobbyState(host: true));
    await tester.pump();
    expect(find.byKey(const ValueKey('party-points-summary')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('party-points-breakdown')),
      80,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('party-points-rank-1')), findsOneWidget);
    expect(find.byKey(const ValueKey('party-points-rank-19')), findsOneWidget);
    expect(find.text('19th  11'), findsOneWidget);
    expect(find.text(partyPointsZeroNote), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('party entry copy advertises twenty phones', (tester) async {
    await tester.binding.setSurfaceSize(const Size(390, 844));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final client = FakePartyClient();
    await tester.pumpWidget(MaterialApp(home: PartyRoomPage(client: client)));
    expect(find.textContaining('Up to 20 phones'), findsOneWidget);
    expect(find.textContaining('Up to 8 phones'), findsNothing);
  });

  testWidgets('twenty-player lobby, scoreboard, placements, and standings fit a phone',
      (tester) async {
    await tester.binding.setSurfaceSize(const Size(320, 568));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final client = FakePartyClient();
    await tester.pumpWidget(MaterialApp(home: PartyRoomPage(client: client)));
    client.inject(twentyPlayerState(phase: 'lobby', host: true));
    await tester.pump();
    expect(find.text('20 / 20 players'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('party-lobby-p20')),
      80,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('party-lobby-p20')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('party-start')),
      80,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('party-start')), findsOneWidget);
    expect(tester.takeException(), isNull);

    client.inject(twentyPlayerState(phase: 'question', host: true, answered: true));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('party-leader')),
      -80,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('party-leader')), findsOneWidget);
    expect(find.byKey(const ValueKey('party-player-p1')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('party-player-p20')),
      80,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('party-player-p20')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('party-question')),
      80,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('party-question')), findsOneWidget);
    expect(tester.takeException(), isNull);

    client.inject(twentyPlayerState(phase: 'reveal', host: true, answered: true));
    await tester.pump();
    expect(find.byKey(const ValueKey('party-feedback')), findsOneWidget);
    expect(find.byKey(const ValueKey('party-round-p1')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('party-round-p20')),
      60,
      scrollable: find.descendant(
        of: find.byKey(const ValueKey('party-feedback')),
        matching: find.byType(Scrollable),
      ),
    );
    expect(find.text('20th  Player20  +10 pts'), findsOneWidget);
    expect(tester.takeException(), isNull);

    client.inject(twentyPlayerState(phase: 'results', host: true));
    await tester.pump();
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('party-result')),
      -80,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('party-result')), findsOneWidget);
    expect(find.byKey(const ValueKey('party-podium-p1')), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const ValueKey('party-podium-p20')),
      80,
      scrollable: find.byType(Scrollable).first,
    );
    expect(find.byKey(const ValueKey('party-podium-p20')), findsOneWidget);
    expect(find.byKey(const ValueKey('party-play-again')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

Map<String, dynamic> twentyPlayerState({
  required String phase,
  required bool host,
  bool answered = false,
}) {
  final players = [
    for (var i = 1; i <= 20; i++)
      {
        'id': 'p$i',
        'name': 'Player$i',
        'host': i == 1,
        'lives': 3,
        'score': answered ? partySpeedPointsForRank(i) : 0,
        'connected': true,
        'answered': answered,
        'lastRank': answered ? i : null,
        'lastPoints': answered ? partySpeedPointsForRank(i) : 0,
        'leading': answered && i == 1,
        'eliminated': false,
      },
  ];
  return {
    'type': host ? 'welcome' : 'state',
    'token': 'token-1',
    'code': 'WXYZ',
    'qr': 'MBPARTY:WXYZ',
    'phase': phase,
    'hostId': 'p1',
    'difficulty': 'easy',
    'category': 'All',
    'protocol': 2,
    'scoring': 'speed',
    'maxPlayers': 20,
    'minPlayers': 2,
    'leaderIds': answered ? ['p1'] : <String>[],
    'you': {
      'id': host ? 'p1' : 'p2',
      'name': host ? 'Player1' : 'Player2',
      'host': host,
      'lives': 3,
      'score': answered ? 100 : 0,
      'answered': answered,
      'lastCorrect': answered ? true : null,
      'lastRank': answered ? 1 : null,
      'lastPoints': answered ? 100 : 0,
      'eliminated': false,
    },
    'players': players,
    if (phase == 'question' || phase == 'reveal')
      'question': {
        'index': 0,
        'clue': 'Sweet ___',
        'artist': 'Neil Diamond',
        'category': 'Classics',
        'mask': '_ _ _ _ _ _ _ _',
        'choices': ['Caroline', 'American', 'Michelle', 'Yesterday'],
        'deadline': DateTime.now().millisecondsSinceEpoch + 45000,
        'remainingMs': 45000,
        if (phase == 'reveal') 'answer': 'Caroline',
        if (phase == 'reveal') 'title': 'Sweet Caroline',
      },
    if (phase == 'reveal')
      'reveal': {
        'answer': 'Caroline',
        'title': 'Sweet Caroline',
        'artist': 'Neil Diamond',
        'placements': [
          for (var i = 1; i <= 20; i++)
            {
              'id': 'p$i',
              'name': 'Player$i',
              'correct': true,
              'timedOut': false,
              'rank': i,
              'points': partySpeedPointsForRank(i),
              'score': partySpeedPointsForRank(i),
              'lives': 3,
              'eliminated': false,
            },
        ],
      },
    if (phase == 'results') 'result': 'Player1 wins',
    if (phase == 'results') 'winner': 'Player1',
    if (phase == 'results')
      'standings': [
        for (var i = 1; i <= 20; i++)
          {
            'id': 'p$i',
            'name': 'Player$i',
            'score': 200 - i,
            'lives': i == 1 ? 2 : 0,
            'place': i,
            'eliminated': i != 1,
          },
      ],
  };
}
