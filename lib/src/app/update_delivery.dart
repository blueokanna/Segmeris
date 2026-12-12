import 'dart:async';

enum UpdateDelivery {
  installerOpened,
  archiveReady,
  permissionRequired,
  deploymentPending,
  reloading,
}

typedef UpdatePackage = ({
  String tag,
  String version,
  int? build,
  String name,
  int size,
  String? digest,
});

typedef UpdateInstaller = Future<UpdateDelivery> Function(
  UpdatePackage package,
  Completer<void> cancel,
  void Function(double) onProgress,
);
