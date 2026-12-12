import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:http/http.dart' as http;

/// Streams a GitHub release asset into a private directory. Only a verified
/// file receives its final extension. No media client or credentials are used.
class UpdateDownload {
  UpdateDownload(this._client, {this.timeout = const Duration(seconds: 30)});

  final http.Client _client;
  final Duration timeout;
  static const _maxSize = 512 * 1024 * 1024;
  static const _maxSums = 64 * 1024;
  static final _entry = RegExp(r'^([a-fA-F0-9]{64}) [ *]([^/\\\r\n]+)$');

  Future<http.StreamedResponse> _get(Uri url, Completer<void> cancel) async {
    var uri = url;
    for (var redirects = 0; redirects <= 2; redirects++) {
      if (cancel.isCompleted) throw http.RequestAbortedException();
      final request =
          http.AbortableRequest('GET', uri, abortTrigger: cancel.future)
            ..followRedirects = false
            ..headers['Accept'] = 'application/octet-stream'
            ..headers['User-Agent'] = 'Segmeris-updater';
      final response = await _client.send(request).timeout(timeout);
      if (response.statusCode == 200) return response;
      unawaited(response.stream.listen((_) {}).cancel());
      final location = Uri.tryParse(response.headers['location'] ?? '');
      if (!const {301, 302, 303, 307, 308}.contains(response.statusCode) ||
          location == null ||
          location.scheme != 'https' ||
          location.port != 443 ||
          location.host != 'release-assets.githubusercontent.com' ||
          location.userInfo.isNotEmpty ||
          location.hasFragment ||
          !location.path.startsWith('/github-production-release-asset/')) {
        throw const HttpException('GitHub release asset unavailable');
      }
      uri = location;
    }
    throw const HttpException('Too many release redirects');
  }

  Future<String> _checksum(Uri url, String name, Completer<void> cancel) async {
    final response = await _get(url, cancel);
    final bytes = BytesBuilder(copy: false);
    await for (final chunk in response.stream.timeout(timeout)) {
      if (bytes.length + chunk.length > _maxSums) {
        throw const FormatException('Oversized checksum list');
      }
      bytes.add(chunk);
    }
    final lines = const LineSplitter().convert(utf8.decode(bytes.takeBytes()));
    String? expected;
    for (final line in lines) {
      if (line.isEmpty) continue;
      final match = _entry.firstMatch(line);
      if (match == null) throw const FormatException('Invalid checksum list');
      if (match[2] != name) continue;
      if (expected != null) throw const FormatException('Ambiguous checksum');
      expected = match[1]!.toLowerCase();
    }
    if (expected == null) throw const FormatException('Missing checksum');
    return expected;
  }

  Future<File> fetch({
    required Directory cache,
    required String tag,
    required String name,
    required int size,
    required String? digest,
    required Completer<void> cancel,
    required void Function(double) onProgress,
  }) async {
    if (size <= 0 ||
        size > _maxSize ||
        !RegExp(r'^v?\d+\.\d+\.\d+(?:\+[0-9a-zA-Z.-]+)?$').hasMatch(tag) ||
        !RegExp(r'^Segmeris-[a-zA-Z0-9.+_-]+$').hasMatch(name)) {
      throw const FormatException('Invalid release asset');
    }
    final root = Uri.https(
      'github.com',
      '/blueokanna/Segmeris/releases/download/$tag/',
    );
    Directory? temp;
    try {
      final checksum = await _checksum(
        root.resolve('SHA256SUMS'),
        name,
        cancel,
      );
      if (digest != null && digest != 'sha256:$checksum') {
        throw const FormatException('GitHub and release checksums disagree');
      }
      if (cancel.isCompleted) throw http.RequestAbortedException();
      await cache.create(recursive: true);
      temp = await cache.createTemp('release-');
      final part = File('${temp.path}/download.part');
      final response = await _get(root.resolve(name), cancel);
      if (response.contentLength != null && response.contentLength != size) {
        unawaited(response.stream.listen((_) {}).cancel());
        throw const FormatException('Invalid release size');
      }
      var received = 0;
      var lastPercent = -1;
      final file = await part.open(mode: FileMode.writeOnly);
      try {
        await for (final chunk in response.stream.timeout(timeout)) {
          if (cancel.isCompleted) throw http.RequestAbortedException();
          received += chunk.length;
          if (received > size) throw const FormatException('Oversized update');
          await file.writeFrom(chunk);
          final percent = received * 100 ~/ size;
          if (lastPercent != percent) {
            lastPercent = percent;
            onProgress(received / size);
          }
        }
        await file.flush();
      } finally {
        await file.close();
      }
      if (received != size) throw const FormatException('Incomplete update');
      final actual = await Isolate.run(() => _hashFile(part.path));
      if (actual != checksum) {
        throw const FormatException('Invalid update hash');
      }
      if (cancel.isCompleted) throw http.RequestAbortedException();
      return await part.rename('${temp.path}/$name');
    } catch (_) {
      if (temp != null) {
        try {
          await temp.delete(recursive: true);
        } on FileSystemException {
          // A later cleanup can collect a locked staging directory.
        }
      }
      rethrow;
    }
  }

  static Future<String> _hashFile(String path) async =>
      (await sha256.bind(File(path).openRead()).single).toString();
}
