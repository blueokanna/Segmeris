import 'package:segmeris/src/app/app_symbols.dart';
import 'package:material_ui/material_ui.dart';

import 'app_motion.dart';
import 'app_update.dart';

/// Settings and the home notification share one check and one active transfer.
class AppUpdateCard extends StatelessWidget {
  const AppUpdateCard({
    super.key,
    required this.controller,
    this.alwaysVisible = false,
  });

  final AppUpdateController controller;
  final bool alwaysVisible;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: controller,
    builder: (context, _) {
      if (!alwaysVisible && !controller.hasUpdate) {
        return const SizedBox.shrink();
      }
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      final zh = Localizations.localeOf(context).languageCode == 'zh';
      final release = controller.release;
      final installed = controller.service.currentVersion.label;
      final updating = controller.installing;
      final checked = controller.result?.checkedAt.toLocal();
      final time = checked == null
          ? null
          : MaterialLocalizations.of(context).formatTimeOfDay(
              TimeOfDay.fromDateTime(checked),
              alwaysUse24HourFormat: true,
            );
      final failed = controller.error != null || controller.installFailed;
      return Card.filled(
        color: colors.surfaceContainerLow,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: ShapeDecoration(
                      color: colors.secondaryContainer,
                      shape: MaterialShapeBorder(
                        shape: MaterialShapes.cookie7Sided,
                      ),
                    ),
                    child: Icon(
                      AppSymbols.systemUpdateAlt,
                      color: colors.onSecondaryContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          release != null
                              ? '${zh ? '发现新版本' : 'Update available'} ${release.tag}'
                              : (zh ? '应用更新' : 'App updates'),
                          style: theme.textTheme.titleMedium,
                        ),
                        Text(
                          'Segmeris $installed${time == null ? '' : '  ·  ${zh ? '上次检查' : 'Last checked'} $time'}',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (controller.checking && SegmerisMotion.enabled(context))
                    const SizedBox.square(
                      dimension: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Semantics(
                liveRegion: true,
                child: Text(
                  _status(zh),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: failed ? colors.error : colors.onSurface,
                  ),
                ),
              ),
              if (updating && !controller.isWeb) ...[
                const SizedBox(height: 12),
                LinearProgressIndicator(value: controller.progress),
              ],
              if (release != null && release.notes.isNotEmpty && !updating) ...[
                const SizedBox(height: 8),
                Text(
                  release.notes,
                  maxLines: 5,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (updating)
                    OutlinedButton.icon(
                      onPressed: controller.cancelUpdate,
                      icon: const Icon(AppSymbols.close),
                      label: Text(zh ? '取消更新' : 'Cancel update'),
                    )
                  else ...[
                    if (release != null) ...[
                      if (controller.canInstall)
                        FilledButton.icon(
                          onPressed: controller.checking
                              ? null
                              : controller.install,
                          icon: const Icon(AppSymbols.downloading),
                          label: Text(
                            controller.opensInstaller || controller.isWeb
                                ? (zh ? '立即更新' : 'Update now')
                                : (zh ? '下载更新包' : 'Download update'),
                          ),
                        ),
                      FilledButton.tonalIcon(
                        onPressed: controller.opening
                            ? null
                            : controller.openRelease,
                        icon: const Icon(AppSymbols.openInNew),
                        label: Text(zh ? '发行说明' : 'View update'),
                      ),
                      if (!alwaysVisible)
                        TextButton(
                          onPressed: controller.dismiss,
                          child: Text(zh ? '稍后' : 'Later'),
                        ),
                    ],
                    if (alwaysVisible || controller.error != null)
                      FilledButton.tonalIcon(
                        onPressed: controller.checking
                            ? null
                            : () => controller.check(manual: true),
                        icon: const Icon(AppSymbols.refresh),
                        label: Text(
                          controller.checking
                              ? (zh ? '正在检查' : 'Checking…')
                              : controller.error != null
                              ? (zh ? '重试' : 'Retry')
                              : (zh ? '检查更新' : 'Check for updates'),
                        ),
                      ),
                  ],
                ],
              ),
            ],
          ),
        ),
      );
    },
  );

  String _status(bool zh) {
    if (controller.installing) {
      if (controller.isWeb) {
        return zh ? '正在检查当前站点的部署版本…' : 'Checking the deployed version…';
      }
      if (controller.progress == 1) {
        return zh ? '正在校验 SHA-256…' : 'Verifying SHA-256…';
      }
      return '${zh ? '正在下载' : 'Downloading'} ${(controller.progress * 100).floor()}%';
    }
    if (controller.verificationFailed) {
      return zh
          ? '更新包校验失败，已停止安装。'
          : 'Package verification failed. Installation stopped.';
    }
    if (controller.installFailed) {
      return zh
          ? '更新失败，请重试或查看发行说明。'
          : 'Update failed. Retry or open the release page.';
    }
    if (controller.error case final message?) {
      if (!zh) return message;
      if (message.contains('rate limit')) {
        return 'GitHub 已限流，请在 ${controller.service.retryAt?.toLocal()} 后重试。';
      }
      return message.contains('browser') ? '无法打开浏览器。' : '无法检查更新，请检查网络后重试。';
    }
    final asset = controller.release?.asset;
    return switch (controller.delivery) {
      UpdateDelivery.permissionRequired =>
        zh
            ? '允许此应用安装更新后，请再次点击“立即更新”。'
            : 'Allow installs from this app, then select Update now again.',
      UpdateDelivery.installerOpened =>
        zh
            ? '校验通过，请在系统安装器中完成更新。'
            : 'Package verified. Complete the update in the system installer.',
      UpdateDelivery.archiveReady =>
        zh
            ? '已打开校验通过的更新包所在目录。'
            : 'The folder containing the verified archive is open.',
      UpdateDelivery.deploymentPending =>
        zh ? '当前站点尚未部署该版本。' : 'This site has not deployed the release yet.',
      UpdateDelivery.reloading => zh ? '正在加载新版本…' : 'Loading the new version…',
      null when controller.isWeb && controller.release != null =>
        zh
            ? '站点部署完成后可刷新至新版本。'
            : 'Reload once this site deploys the new release.',
      null when asset != null =>
        '${asset.name}  ·  ${(asset.size / (1024 * 1024)).toStringAsFixed(1)} MiB',
      null when controller.release != null =>
        zh
            ? '请查看适用于当前平台的发行说明。'
            : 'See the release notes for installation options.',
      null when controller.result == null =>
        zh
            ? '从 GitHub Releases 检查稳定版本。'
            : 'Check GitHub Releases for stable versions.',
      null => zh ? '未发现更新的稳定版本。' : 'No newer stable release found.',
    };
  }
}
