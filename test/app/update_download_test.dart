import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:segmeris/src/app/update_download.dart';

void main() {
  const name = 'Segmeris-android-arm64-v8a.apk';
  const cdn =
      'https://release-assets.githubusercontent.com/github-production-release-asset/123/asset';
  final bytes = utf8.encode('binary fixture');
  final checksum = sha256.convert(bytes);
  late Directory cache;
  late Completer<void> cancel;
  late List<Uri> requests;

  setUp(() async {
    cache = await Directory.systemTemp.createTemp('segmeris-update-test-');
    cancel = Completer<void>();
    requests = [];
  });
  tearDown(() => cache.delete(recursive: true));

  Future<File> fetch({
    String? sums,
    String? digest,
    String redirect = cdn,
    List<int>? payload,
    bool cancelOnProgress = false,
  }) {
    final client = MockClient((request) async {
      requests.add(request.url);
      expect(request.followRedirects, isFalse);
      expect(request.headers.containsKey('authorization'), isFalse);
      expect(request.headers.containsKey('cookie'), isFalse);
      if (request.url.path.endsWith('/SHA256SUMS')) {
        return http.Response(sums ?? '$checksum  $name\n', 200);
      }
      if (request.url.host == 'github.com') {
        return http.Response('', 302, headers: {'location': redirect});
      }
      return http.Response.bytes(payload ?? bytes, 200);
    });
    addTearDown(client.close);
    return UpdateDownload(client).fetch(
      cache: cache,
      tag: 'v1.2.0',
      name: name,
      size: bytes.length,
      digest: digest ?? 'sha256:$checksum',
      cancel: cancel,
      onProgress: (_) {
        if (cancelOnProgress) cancel.complete();
      },
    );
  }

  test('only a complete, verified asset is promoted from staging', () async {
    final result = await fetch();
    expect(await result.readAsBytes(), bytes);
    expect(result.uri.pathSegments.last, name);
    expect(await result.parent.list().length, 1);
    expect(
      requests.first.toString(),
      'https://github.com/blueokanna/Segmeris/releases/download/v1.2.0/SHA256SUMS',
    );
    expect(requests.last.toString(), cdn);
  });

  test('redirects cannot switch host, protocol, credentials or port', () async {
    for (final redirect in [
      cdn.replaceFirst('https://', 'http://'),
      cdn.replaceFirst('.com/', '.com.example.com/'),
      cdn.replaceFirst('://', '://secret@'),
      cdn.replaceFirst('.com/', '.com:8443/'),
      'file:///setup.exe',
    ]) {
      await expectLater(
        fetch(redirect: redirect),
        throwsA(isA<HttpException>()),
      );
      expect(requests.every((uri) => uri.host == 'github.com'), isTrue);
      expect(await cache.list().isEmpty, isTrue);
    }
  });

  test('ambiguous, oversized or inconsistent checksum lists cannot start a transfer', () async {
    for (final sums in [
      '$checksum  other.apk',
      '$checksum  $name\n$checksum  $name',
      'invalid  $name',
      'x' * 65537,
    ]) {
      await expectLater(fetch(sums: sums), throwsFormatException);
    }
    await expectLater(
      fetch(digest: 'sha256:${'0' * 64}'),
      throwsFormatException,
    );
    expect(requests.every((uri) => uri.path.endsWith('/SHA256SUMS')), isTrue);
    expect(await cache.list().isEmpty, isTrue);
  });

  test('truncated, modified and cancelled transfers leave no package or partial file', () async {
    for (final payload in [
      bytes.sublist(1),
      [...bytes, 0],
      List.filled(bytes.length, 0),
    ]) {
      await expectLater(fetch(payload: payload), throwsFormatException);
      expect(await cache.list().isEmpty, isTrue);
    }
    await expectLater(
      fetch(cancelOnProgress: true),
      throwsA(isA<http.RequestAbortedException>()),
    );
    expect(await cache.list().isEmpty, isTrue);
  });
}
