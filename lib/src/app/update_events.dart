import 'dart:async';

import 'package:http/http.dart' as http;

/// Optional foreground SSE subscription. An event is only a cache invalidation.
/// All version, download and integrity data still comes from GitHub.
class UpdateEvents {
  UpdateEvents(this._endpoint, {http.Client Function()? client})
    : _client = client ?? http.Client.new;

  static UpdateEvents? configured() {
    const value = String.fromEnvironment('SEGMERIS_RELEASE_EVENTS');
    final uri = Uri.tryParse(value);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        uri.hasQuery) {
      return null;
    }
    return UpdateEvents(uri);
  }

  final Uri _endpoint;
  final http.Client Function() _client;
  Completer<void>? _abort;
  Timer? _retry;
  int _failures = 0;
  String? _lastId;

  void stop() {
    _retry?.cancel();
    _abort?.complete();
    _abort = null;
  }

  void start(void Function() onRelease) {
    stop();
    _failures = 0;
    unawaited(_connect(onRelease));
  }

  Future<void> _connect(void Function() onRelease) async {
    final abort = _abort = Completer<void>();
    final client = _client();
    try {
      final request =
          http.AbortableRequest('GET', _endpoint, abortTrigger: abort.future)
            ..followRedirects = false
            ..headers['Accept'] = 'text/event-stream';
      final response = await client
          .send(request)
          .timeout(const Duration(seconds: 12));
      if (response.statusCode != 200 ||
          response.headers['content-type']?.split(';').first.trim() !=
              'text/event-stream') {
        await response.stream.listen((_) {}).cancel();
        return;
      }
      // The relay emits exactly one ASCII data line per event, plus heartbeats.
      // Bound partial lines even when a proxy never terminates a response.
      final line = <int>[];
      final event = RegExp(r'^data: ([0-9]{1,20})$');
      await for (final chunk in response.stream.timeout(
        const Duration(seconds: 55),
      )) {
        if (abort.isCompleted) return;
        for (final byte in chunk) {
          if (byte == 13) continue;
          if (byte != 10) {
            if (line.length >= 80) return;
            line.add(byte);
            continue;
          }
          final text = String.fromCharCodes(line);
          line.clear();
          if (text.startsWith(':')) _failures = 0;
          final id = event.firstMatch(text)?[1];
          if (id != null && _lastId != id && !abort.isCompleted) {
            _lastId = id;
            onRelease();
          }
        }
      }
    } catch (_) {
      // Polling is independent and continues during relay outages.
    } finally {
      if (!abort.isCompleted) abort.complete();
      client.close();
      if (identical(_abort, abort)) {
        _abort = null;
        final delay = Duration(seconds: 5 << _failures.clamp(0, 5));
        _failures++;
        _retry = Timer(delay, () => unawaited(_connect(onRelease)));
      }
    }
  }
}
