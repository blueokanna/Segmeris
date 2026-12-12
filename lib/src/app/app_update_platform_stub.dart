import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:web/web.dart' as web;

import 'update_delivery.dart';

String updateOperatingSystem() => 'web';
String updateArchitecture() => 'unknown';

Future<void> cleanOldUpdates() async {}

Future<UpdateDelivery> installUpdate(
  UpdatePackage package,
  Completer<void> cancel,
  void Function(double) onProgress,
) async {
  final base = Uri.parse(web.document.baseURI);
  final uri = base
      .resolve('version.json')
      .replace(
        queryParameters: {
          'check': DateTime.now().millisecondsSinceEpoch.toString(),
        },
      );
  if (uri.origin != Uri.base.origin) return UpdateDelivery.deploymentPending;
  final client = http.Client();
  try {
    final request = http.AbortableRequest(
      'GET',
      uri,
      abortTrigger: cancel.future,
    )..followRedirects = false;
    final response = await client
        .send(request)
        .timeout(const Duration(seconds: 10));
    if (response.statusCode != 200) return UpdateDelivery.deploymentPending;
    final data = <int>[];
    await for (final chunk in response.stream.timeout(
      const Duration(seconds: 10),
    )) {
      if (data.length + chunk.length > 4096) {
        return UpdateDelivery.deploymentPending;
      }
      data.addAll(chunk);
    }
    final version = jsonDecode(utf8.decode(data));
    if (version is! Map ||
        version['app_name'] != 'segmeris' ||
        version['version'] != package.version ||
        (package.build != null &&
            '${version['build_number']}' != '${package.build}')) {
      return UpdateDelivery.deploymentPending;
    }
    if (cancel.isCompleted) throw http.RequestAbortedException();
    web.window.location.reload();
    return UpdateDelivery.reloading;
  } finally {
    client.close();
  }
}
