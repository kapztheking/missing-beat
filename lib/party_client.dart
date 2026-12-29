import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:web_socket_channel/web_socket_channel.dart';

import 'config.dart';
import 'party_protocol.dart';

typedef PartySocketFactory = WebSocketChannel Function(Uri uri);
typedef PartyHealthCheck = Future<int> Function(Uri uri);

class PartyClient {
  PartyClient({
    String? api,
    PartySocketFactory? socketFactory,
    PartyHealthCheck? healthCheck,
    this.wakeTimeout = const Duration(seconds: 90),
    this.connectAttemptTimeout = const Duration(seconds: 15),
    this.healthAttemptTimeout = const Duration(seconds: 25),
    this.replyTimeout = const Duration(seconds: 15),
    this.retryDelay = const Duration(milliseconds: 700),
  })  : api = api ?? gameApi,
        socketFactory = socketFactory ?? WebSocketChannel.connect,
        healthCheck = healthCheck ?? _defaultHealthCheck;

  final String api;
  final PartySocketFactory socketFactory;
  final PartyHealthCheck healthCheck;
  final Duration wakeTimeout;
  final Duration connectAttemptTimeout;
  final Duration healthAttemptTimeout;
  final Duration replyTimeout;
  final Duration retryDelay;
  final _messages = StreamController<Map<String, dynamic>>.broadcast();
  WebSocketChannel? _channel;
  StreamSubscription? _subscription;
  Timer? _reconnectTimer;
  Timer? _pingTimer;
  Future<void> _queue = Future.value();
  String? code;
  String? token;
  bool _closed = false;
  bool connecting = false;
  bool _socketReady = false;

  Stream<Map<String, dynamic>> get messages => _messages.stream;

  Future<void> warmUp() async {
    if (_closed || api.trim().isEmpty) return;
    try {
      await _wake(wakeTimeout);
    } catch (_) {}
  }

  Future<void> connect() {
    return _enqueue(() async {
      if (_closed) return;
      await _wake(_remaining(DateTime.now().add(wakeTimeout)));
      await _openWithRetry(DateTime.now().add(wakeTimeout));
    });
  }

  void send(Map<String, dynamic> message) {
    try {
      _sendNow(message);
    } catch (_) {}
  }

  @visibleForTesting
  void inject(Map<String, dynamic> message) {
    _rememberWelcome(message);
    if (!_messages.isClosed) _messages.add(message);
  }

  Future<void> create({
    required String name,
    required String difficulty,
    required String category,
  }) {
    return _enterRoom({
      'type': 'create',
      'name': name,
      'difficulty': difficulty,
      'category': category,
      'countdown': true,
    });
  }

  Future<void> join({required String name, required String code}) {
    return _enterRoom({
      'type': 'join',
      'name': name,
      'code': normalizePartyCode(code),
      'countdown': true,
    });
  }

  void configure({String? difficulty, String? category}) {
    send({
      'type': 'configure',
      if (difficulty != null) 'difficulty': difficulty,
      if (category != null) 'category': category,
    });
  }

  void start() => send({'type': 'start'});
  void answer(String value) => send({'type': 'answer', 'value': value});
  void playAgain() => send({'type': 'playAgain'});

  Future<void> leave() async {
    send({'type': 'leave'});
    await close();
  }

  Future<void> close() async {
    _closed = true;
    _reconnectTimer?.cancel();
    _pingTimer?.cancel();
    await _dropSocket();
    if (!_messages.isClosed) await _messages.close();
  }

  Future<void> _enterRoom(Map<String, dynamic> payload) {
    return _enqueue(() async {
      if (_closed) {
        throw Exception(partyUnreachableMessage);
      }
      code = null;
      token = null;
      final deadline = DateTime.now().add(wakeTimeout);
      Object? lastError;
      while (!_closed && DateTime.now().isBefore(deadline)) {
        var delivered = false;
        try {
          await _wake(_remaining(deadline));
          await _openSocket(_attemptTimeout(deadline));
          final welcome = _waitForWelcome(_attemptTimeout(deadline, replyTimeout));
          _sendNow(payload);
          delivered = true;
          await welcome;
          return;
        } catch (error) {
          lastError = error;
          await _dropSocket();
          final joinAlreadySent = delivered && payload['type'] == 'join';
          if (joinAlreadySent || !isRetryablePartyError(error) || _closed) {
            throw Exception(friendlyPartyError(error));
          }
          final wait = retryDelay < _remaining(deadline)
              ? retryDelay
              : _remaining(deadline);
          if (wait > Duration.zero) await Future<void>.delayed(wait);
        }
      }
      throw Exception(friendlyPartyError(lastError ?? partyUnreachableMessage));
    });
  }

  Future<void> _openWithRetry(DateTime deadline) async {
    Object? lastError;
    while (!_closed && DateTime.now().isBefore(deadline)) {
      try {
        await _openSocket(_attemptTimeout(deadline));
        return;
      } catch (error) {
        lastError = error;
        await _dropSocket();
        final wait =
            retryDelay < _remaining(deadline) ? retryDelay : _remaining(deadline);
        if (wait > Duration.zero) await Future<void>.delayed(wait);
      }
    }
    throw Exception(friendlyPartyError(lastError ?? partyUnreachableMessage));
  }

  Future<void> _wake(Duration timeout) async {
    if (api.trim().isEmpty) {
      throw Exception(partyUnreachableMessage);
    }
    final deadline = DateTime.now().add(timeout);
    var delay = retryDelay;
    Object? lastError;
    final healthUri = Uri.parse(partyHealthUrl(api));
    while (!_closed && DateTime.now().isBefore(deadline)) {
      try {
        final status = await healthCheck(healthUri).timeout(
          _attemptTimeout(deadline, healthAttemptTimeout),
        );
        if (status >= 200 && status < 300) return;
        lastError = Exception('Server returned $status');
      } catch (error) {
        lastError = error;
      }
      final wait = delay < _remaining(deadline) ? delay : _remaining(deadline);
      if (wait > Duration.zero) await Future<void>.delayed(wait);
      final nextMs = (delay.inMilliseconds * 1.5).round().clamp(400, 3000);
      delay = Duration(milliseconds: nextMs);
    }
    throw Exception(friendlyPartyError(lastError ?? partyUnreachableMessage));
  }

  Future<void> _openSocket(Duration timeout) async {
    connecting = true;
    _socketReady = false;
    await _subscription?.cancel();
    _subscription = null;
    try {
      await _channel?.sink.close();
    } catch (_) {}
    _channel = null;
    _pingTimer?.cancel();

    final channel = socketFactory(Uri.parse(partySocketUrl(api)));
    _channel = channel;
    _subscription = channel.stream.listen(
      _onSocketEvent,
      onDone: _scheduleReconnect,
      onError: (_) => _scheduleReconnect(),
    );
    try {
      await channel.ready.timeout(timeout);
    } catch (error) {
      connecting = false;
      _socketReady = false;
      throw Exception(friendlyPartyError(error));
    }
    if (_closed) {
      connecting = false;
      throw Exception(partyUnreachableMessage);
    }
    connecting = false;
    _socketReady = true;
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      send({'type': 'ping'});
    });
    if (code != null && token != null) {
      _sendNow({
        'type': 'reconnect',
        'code': code,
        'token': token,
        'countdown': true,
      });
    }
  }

  void _onSocketEvent(dynamic event) {
    try {
      final data = jsonDecode(
          event is String ? event : utf8.decode(event as List<int>));
      if (data is Map<String, dynamic>) {
        _rememberWelcome(data);
        if (!_messages.isClosed) _messages.add(data);
      } else if (data is Map) {
        final mapped = Map<String, dynamic>.from(data);
        _rememberWelcome(mapped);
        if (!_messages.isClosed) _messages.add(mapped);
      }
    } catch (_) {}
  }

  Future<Map<String, dynamic>> _waitForWelcome(Duration timeout) {
    final completer = Completer<Map<String, dynamic>>();
    late final StreamSubscription<Map<String, dynamic>> sub;
    sub = messages.listen((message) {
      if (completer.isCompleted) return;
      if (message['type'] == 'error') {
        completer.completeError(
            Exception('${message['error'] ?? 'Something went wrong'}'));
        return;
      }
      if (message['type'] == 'welcome' && message['code'] != null) {
        completer.complete(message);
      }
    });
    return completer.future.timeout(timeout).whenComplete(sub.cancel);
  }

  void _sendNow(Map<String, dynamic> message) {
    final channel = _channel;
    if (channel == null || !_socketReady) {
      throw Exception(partyUnreachableMessage);
    }
    channel.sink.add(jsonEncode(message));
  }

  void _rememberWelcome(Map<String, dynamic> message) {
    if (message['type'] == 'welcome') {
      code = '${message['code'] ?? code ?? ''}';
      token = '${message['token'] ?? token ?? ''}';
    }
  }

  Future<void> _dropSocket() async {
    _socketReady = false;
    connecting = false;
    _pingTimer?.cancel();
    _pingTimer = null;
    await _subscription?.cancel();
    _subscription = null;
    try {
      await _channel?.sink.close();
    } catch (_) {}
    _channel = null;
  }

  void _scheduleReconnect() {
    _socketReady = false;
    if (_closed || code == null || token == null) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(retryDelay, () {
      if (!_closed) connect();
    });
  }

  Future<T> _enqueue<T>(Future<T> Function() action) {
    final previous = _queue;
    final gate = Completer<void>();
    _queue = gate.future;
    return previous.catchError((_) {}).then((_) => action()).whenComplete(() {
      if (!gate.isCompleted) gate.complete();
    });
  }

  Duration _remaining(DateTime deadline) {
    final left = deadline.difference(DateTime.now());
    return left.isNegative ? Duration.zero : left;
  }

  Duration _attemptTimeout(DateTime deadline, [Duration? cap]) {
    final left = _remaining(deadline);
    final limit = cap ?? connectAttemptTimeout;
    if (left == Duration.zero) return const Duration(milliseconds: 1);
    return left < limit ? left : limit;
  }
}

Future<int> _defaultHealthCheck(Uri uri) async {
  final response = await http.get(uri);
  return response.statusCode;
}
