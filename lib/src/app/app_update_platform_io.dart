import 'dart:async';
import 'dart:ffi';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

import 'update_delivery.dart';
import 'update_download.dart';

String updateOperatingSystem() => Platform.operatingSystem;

/// Process ABI is the architecture that can run this app and its replacement.
/// Never infer it from the OS name (Windows and macOS can also be ARM hosts).
String updateArchitecture() => switch (Abi.current()) {
  Abi.androidArm64 ||
  Abi.linuxArm64 ||
  Abi.macosArm64 ||
  Abi.windowsArm64 => 'arm64',
  Abi.androidArm || Abi.linuxArm => 'arm',
  Abi.androidX64 || Abi.linuxX64 || Abi.macosX64 || Abi.windowsX64 => 'x64',
  _ => 'unknown',
};

const _installer = MethodChannel('com.blue.segmeris/update');

Future<Directory> _updateCache() async {
  final root = await getApplicationCacheDirectory();
  return Directory('${root.path}/segmeris-updates');
}

/// Installers may outlive the app. Do not remove their files on disposal.
Future<void> cleanOldUpdates() async {
  if (Platform.isIOS) return;
  try {
    final cache = await _updateCache();
    final cutoff = DateTime.now().subtract(const Duration(days: 1));
    if (!await cache.exists()) return;
    await for (final item in cache.list(followLinks: false)) {
      if (item is Directory &&
          item.path.startsWith(
            '${cache.path}${Platform.pathSeparator}release-',
          ) &&
          (await item.stat()).modified.isBefore(cutoff)) {
        await item.delete(recursive: true);
      }
    }
  } on FileSystemException {
    // A running installer can lock the file until a later launch.
  } on PlatformException {
    // Cache availability must not prevent release checks.
  }
}

Future<UpdateDelivery> installUpdate(
  UpdatePackage package,
  Completer<void> cancel,
  void Function(double) onProgress,
) async {
  if (Platform.isAndroid &&
      await _installer.invokeMethod<bool>('requestInstallAccess') != true) {
    return UpdateDelivery.permissionRequired;
  }
  final client = http.Client();
  final File file;
  try {
    file = await UpdateDownload(client).fetch(
      cache: await _updateCache(),
      tag: package.tag,
      name: package.name,
      size: package.size,
      digest: package.digest,
      cancel: cancel,
      onProgress: onProgress,
    );
  } finally {
    client.close();
  }
  if (cancel.isCompleted) throw http.RequestAbortedException();
  if (Platform.isAndroid && file.path.endsWith('.apk')) {
    try {
      await _installer.invokeMethod<void>('install', {
        'path': file.path,
        'version': package.version,
        'build': package.build,
      });
    } on PlatformException catch (error) {
      if (error.code != 'UPDATE_INVALID') rethrow;
      throw const FormatException('Android package identity check failed');
    }
    return UpdateDelivery.installerOpened;
  }
  if (Platform.isWindows && file.path.endsWith('-windows-x64-setup.exe')) {
    await Process.start(
      file.path,
      const [],
      workingDirectory: file.parent.path,
      mode: ProcessStartMode.detached,
    );
    return UpdateDelivery.installerOpened;
  }
  final result = await (Platform.isMacOS
      ? Process.run('/usr/bin/open', ['-R', file.path])
      : Platform.isWindows
      ? Process.run('explorer.exe', [file.parent.path])
      : Process.run('xdg-open', [file.parent.path]));
  if (!Platform.isWindows && result.exitCode != 0) {
    throw const ProcessException('file manager', []);
  }
  return UpdateDelivery.archiveReady;
}
