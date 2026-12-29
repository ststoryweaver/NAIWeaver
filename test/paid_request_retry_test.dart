import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:naiweaver/core/services/nai_text_service.dart';
import 'package:naiweaver/core/services/novel_ai_service.dart';
import 'package:naiweaver/core/services/text_gen_service.dart';

/// Fails every request the way it is told to and counts them. Never uses the
/// network.
class _Adapter implements HttpClientAdapter {
  _Adapter(this.answer);

  final ResponseBody Function(RequestOptions options) answer;
  int sends = 0;

  @override
  Future<ResponseBody> fetch(RequestOptions options,
      Stream<Uint8List>? requestStream, Future<void>? cancelFuture) async {
    sends++;
    return answer(options);
  }

  @override
  void close({bool force = false}) {}
}

typedef _Failure = Object Function(RequestOptions options);

DioException _connection(RequestOptions o, Object? cause) =>
    DioException.connectionError(
        requestOptions: o, reason: 'connection', error: cause);

final _lookup = SocketException("Failed host lookup: 'image.novelai.net'",
    osError: const OSError('nodename nor servname provided', 8));
SocketException _refused(int code) => SocketException('Connection refused',
    osError: OSError('Connection refused', code));

/// The server certainly never saw these.
final Map<String, _Failure> _neverSent = {
  'connection timeout': (o) => DioException.connectionTimeout(
      timeout: const Duration(seconds: 60), requestOptions: o),
  'failed DNS lookup': (o) => _connection(o, _lookup),
  for (final code in [61, 111, 10061, 1225])
    'refused connection ($code)': (o) => _connection(o, _refused(code)),
};

/// A connection timeout took a minute already, so it is left to the user.
int _sends(String failure) => failure == 'connection timeout' ? 1 : 3;

/// The server may have run these.
final Map<String, _Failure> _unclear = {
  'receive timeout': (o) => DioException.receiveTimeout(
      timeout: const Duration(minutes: 5), requestOptions: o),
  'send timeout': (o) => DioException.sendTimeout(
      timeout: const Duration(minutes: 5), requestOptions: o),
  'connection reset': (o) => _connection(
      o,
      const SocketException('Connection reset by peer',
          osError: OSError('Connection reset by peer', 54))),
  'connection error without a cause': (o) => _connection(o, null),
  'dropped connection': (_) => const HttpException(
      'Connection closed before full header was received'),
};

void main() {
  final requests = <String, Future<Object?> Function(NovelAIService)>{
    'generate': (s) =>
        s.generateImage(prompt: 'x', width: 64, height: 64, seed: 1),
    'augment': (s) => s.augmentImage(
        imageBase64: 'S', width: 64, height: 64, reqType: 'lineart'),
    'upscale': (s) => s.upscaleImage(imageBase64: 'S', width: 64, height: 64),
    'encode-vibe': (s) => s.encodeVibeImage(imageBase64: 'S'),
  };

  /// How often [request] goes out, and what it ends with.
  Future<(int, Object?)> send(
    WidgetTester tester,
    _Failure failure,
    Future<Object?> Function(Dio dio) request,
  ) async {
    final adapter = _Adapter((o) => throw failure(o));
    Object? error;
    var done = false;
    request(Dio()..httpClientAdapter = adapter)
        .then<void>((_) {}, onError: (Object e) => error = e)
        .whenComplete(() => done = true);
    // Skips the pauses between attempts.
    for (var i = 0; i < 30 && !done; i++) {
      await tester.pump(const Duration(seconds: 1));
    }
    expect(done, isTrue);
    return (adapter.sends, error);
  }

  for (final MapEntry(key: name, value: request) in requests.entries) {
    testWidgets('$name is sent once when the server may have run it',
        (tester) async {
      for (final MapEntry(:key, :value) in _unclear.entries) {
        final (sends, error) = await send(
            tester, value, (dio) => request(NovelAIService('t', dio: dio)));
        expect(sends, 1, reason: key);
        expect(error, isA<DioException>(), reason: key);
      }
    });

    testWidgets('$name is sent again when it never left', (tester) async {
      for (final MapEntry(:key, :value) in _neverSent.entries) {
        final (sends, error) = await send(
            tester, value, (dio) => request(NovelAIService('t', dio: dio)));
        expect(sends, _sends(key), reason: key);
        expect(error, isA<DioException>(), reason: key);
      }
    });
  }

  testWidgets('the subscription is free to ask for again', (tester) async {
    final (sends, _) = await send(tester, _unclear['receive timeout']!,
        (dio) => NovelAIService('t', dio: dio).getSubscription());
    expect(sends, 6, reason: 'three times on each host');
  });

  group('text generation', () {
    Future<Object?> generate(Dio dio) => NaiTextService('t', dio: dio)
        .generate(TextGenRequest(input: 'x', params: const TextGenParams()));

    testWidgets('is sent once when the server may have run it',
        (tester) async {
      for (final MapEntry(:key, :value) in _unclear.entries) {
        final (sends, error) = await send(tester, value, generate);
        expect(sends, 1, reason: key);
        expect(error, isA<TextGenException>(), reason: key);
      }
    });

    testWidgets('is sent again when it never left', (tester) async {
      for (final MapEntry(:key, :value) in _neverSent.entries) {
        expect((await send(tester, value, generate)).$1, _sends(key),
            reason: key);
      }
    });
  });

  testWidgets('text: a passing server error is tried again',
      (tester) async {
    for (final (status, stream, sends) in [
      (500, false, 3),
      (504, false, 3),
      (429, false, 3),
      (502, true, 4),
      // The stream address fails: the plain one is asked as well.
      (404, true, 2),
    ]) {
      final adapter = _Adapter((_) => ResponseBody.fromBytes(
          utf8.encode('{"message":"no"}'), status,
          headers: {
            'content-type': ['application/json']
          }));
      final service =
          NaiTextService('t', dio: Dio()..httpClientAdapter = adapter);
      final request =
          TextGenRequest(input: 'x', params: const TextGenParams());
      Object? error;
      final job = stream
          ? service.generateStream(request).toList()
          : service.generate(request);
      job.then<void>((_) {}, onError: (Object e) => error = e);
      for (var i = 0; i < 30 && error == null; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(error, isA<TextGenException>(), reason: '$status');
      expect(adapter.sends, sends, reason: '$status stream=$stream');
    }
  });
}
