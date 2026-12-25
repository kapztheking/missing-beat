import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'config.dart';
import 'party_protocol.dart';

typedef PartySocketFactory = WebSocketChannel Function(Uri uri);

class PartyClient {
  PartyClient({
    String? api,
    PartySocketFactory? socketFactory,
  })  : api = api ?? gameApi,
        socketFactory = socketFactory ?? WebSocketChannel.connect;

  final String api;
  final PartySocketFactory socketFactory;
  final _messages = StreamController<Map<String, dynamic>>.broadcast();
  WebSocketChannel? _channel;
  StreamSubscription? _subscription;
  Timer? _reconnectTimer;
  Timer? _pingTimer;
  String? code;
  String? token;
  bool _closed = false;
  bool connecting = false;

  Stream<Map<String, dynamic>> get messages => _messages.stream;

  Future<void> connect() async {
    if (_closed) return;
    connecting = true;
    await _subscription?.cancel();
    try {
      await _channel?.sink.close();
    } catch (_) {}
    final channel = socketFactory(Uri.parse(partySocketUrl(api)));
    _channel = channel;
    _subscription = channel.stream.listen(
      (event) {
        try {
          final data = jsonDecode(event is String ? event : utf8.decode(event as List<int>));
          if (data is Map<String, dynamic>) {
            if (data['type'] == 'welcome') {
              code = '${data['code'] ?? code ?? ''}';
              token = '${data['token'] ?? token ?? ''}';
            }
            _messages.add(data);
          } else if (data is Map) {
            _messages.add(Map<String, dynamic>.from(data));
          }
        } catch (_) {}
      },
      onDone: _scheduleReconnect,
      onError: (_) => _scheduleReconnect(),
    );
    connecting = false;
    _pingTimer?.cancel();
    _pingTimer = Timer.periodic(const Duration(seconds: 15), (_) {
      send({'type': 'ping'});
    });
    if (code != null && token != null) {
      send({'type': 'reconnect', 'code': code, 'token': token});
    }
  }

  void send(Map<String, dynamic> message) {
    try {
      _channel?.sink.add(jsonEncode(message));
    } catch (_) {}
  }

  @visibleForTesting
  void inject(Map<String, dynamic> message) {
    if (message['type'] == 'welcome') {
      code = '${message['code'] ?? code ?? ''}';
      token = '${message['token'] ?? token ?? ''}';
    }
    _messages.add(message);
  }

  Future<void> create({
    required String name,
    required String difficulty,
    required String category,
  }) async {
    await connect();
    send({
      'type': 'create',
      'name': name,
      'difficulty': difficulty,
      'category': category,
    });
  }

  Future<void> join({required String name, required String code}) async {
    await connect();
    send({'type': 'join', 'name': name, 'code': normalizePartyCode(code)});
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
    await _subscription?.cancel();
    try {
      await _channel?.sink.close();
    } catch (_) {}
    await _messages.close();
  }

  void _scheduleReconnect() {
    if (_closed || code == null || token == null) return;
    _reconnectTimer?.cancel();
    _reconnectTimer = Timer(const Duration(milliseconds: 700), () {
      if (!_closed) connect();
    });
  }
}
