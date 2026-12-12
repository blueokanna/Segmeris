import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:segmeris/src/app/app_symbols.dart';
import 'package:segmeris/src/app/app_localizations.dart';
import 'package:segmeris/src/app/app_theme.dart';
import 'package:segmeris/src/home/home_widgets.dart';
import 'package:segmeris/src/home/home_download_tuning.dart';
import 'package:segmeris/src/home/source_input.dart';

class HomeInputCard extends StatelessWidget {
  const HomeInputCard({
    super.key,
    required this.formKey,
    required this.urlController,
    required this.fileNameController,
    required this.concurrencyController,
    required this.retriesController,
    required this.videoBitrateController,
    required this.audioBitrateController,
    required this.running,
    required this.analyzing,
    required this.keepTemp,
    required this.chosenDir,
    required this.onPickDir,
    required this.onResetDir,
    required this.onAnalyze,
    required this.onDownload,
    required this.onKeepTempChanged,
  });

  final GlobalKey<FormState> formKey;
  final TextEditingController urlController;
  final TextEditingController fileNameController;
  final TextEditingController concurrencyController;
  final TextEditingController retriesController;
  final TextEditingController videoBitrateController;
  final TextEditingController audioBitrateController;
  final bool running;
  final bool analyzing;
  final bool keepTemp;
  final String? chosenDir;
  final VoidCallback? onPickDir;
  final VoidCallback onResetDir;
  final VoidCallback onAnalyze;
  final VoidCallback onDownload;
  final ValueChanged<bool> onKeepTempChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final cs = t.colorScheme;

    return SectionCard(
      title: l.text('input_source'),
      icon: AppSymbols.travelExplore,
      iconShape: MaterialShapes.sunny,
      child: Form(
        key: formKey,
        child: Column(
          children: [
            ValueListenableBuilder<TextEditingValue>(
              valueListenable: urlController,
              builder: (context, value, _) => TextFormField(
                controller: urlController,
                enabled: !analyzing,
                minLines: 1,
                maxLines: 2,
                keyboardType: TextInputType.url,
                textInputAction: TextInputAction.done,
                // Do NOT disable autocorrect/suggestions here: on many Android
                // IMEs (Gboard / Chinese keyboards) those flags switch the
                // field into a "privacy keyboard" mode that hides the normal
                // candidate bar and is unpleasant to type URLs in.
                decoration: InputDecoration(
                  labelText: l.text('input_source'),
                  hintText: l.text('source_hint'),
                  prefixIcon: const Icon(AppSymbols.link),
                  suffixIcon: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (value.text.isNotEmpty)
                        IconButton(
                          onPressed: analyzing ? null : urlController.clear,
                          icon: const Icon(AppSymbols.close),
                          tooltip: l.text('clear'),
                        ),
                      IconButton(
                        onPressed: analyzing
                            ? null
                            : () async {
                                final clipboard = await Clipboard.getData(
                                  Clipboard.kTextPlain,
                                );
                                if (!context.mounted) {
                                  return;
                                }
                                final text = clipboard?.text?.trim();
                                if (text == null || text.isEmpty) {
                                  return;
                                }
                                urlController.value = TextEditingValue(
                                  text: text,
                                  selection: TextSelection.collapsed(
                                    offset: text.length,
                                  ),
                                );
                              },
                        icon: const Icon(AppSymbols.contentPaste),
                        tooltip: l.text('paste'),
                      ),
                    ],
                  ),
                ),
                validator: (value) => extractSourceUrl(value ?? '') == null
                    ? l.text('source_invalid')
                    : null,
              ),
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: fileNameController,
              enabled: !analyzing,
              keyboardType: TextInputType.text,
              textInputAction: TextInputAction.done,
              // Same as the URL field: no autocorrect/suggestions flags so the
              // normal keyboard (not the IME "privacy keyboard") is shown.
              decoration: InputDecoration(
                labelText: l.text('file_name'),
                prefixIcon: const Icon(AppSymbols.videoFile),
              ),
              validator: (value) {
                if (value == null || value.trim().isEmpty) {
                  return l.text('file_name');
                }
                return null;
              },
            ),
            const SizedBox(height: 14),
            InkWell(
              borderRadius: SegmerisShapes.of(context).md,
              onTap: analyzing ? null : onPickDir,
              child: Ink(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                decoration: BoxDecoration(
                  borderRadius: SegmerisShapes.of(context).md,
                  color: cs.surfaceContainerHigh,
                  border: Border.all(color: cs.outlineVariant),
                ),
                child: Row(
                  children: [
                    AnimatedRotation(
                      duration: SegmerisMotion.duration(
                        context,
                        SegmerisMotion.medium,
                      ),
                      curve: SegmerisMotion.spatial,
                      turns: chosenDir == null ? 0 : 0.02,
                      child: Icon(AppSymbols.folderOpen, color: cs.primary),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        chosenDir ??
                            l.text(
                              onPickDir == null
                                  ? 'server_output_location'
                                  : 'default_location',
                            ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: t.textTheme.bodySmall?.copyWith(
                          color: chosenDir == null
                              ? cs.onSurfaceVariant
                              : cs.onSurface,
                        ),
                      ),
                    ),
                    AnimatedSwitcher(
                      duration: SegmerisMotion.duration(
                        context,
                        SegmerisMotion.fast,
                      ),
                      transitionBuilder: segmerisFadeScaleTransition,
                      child: chosenDir != null
                          ? IconButton(
                              key: const ValueKey('reset-directory'),
                              tooltip: l.text('reset_default'),
                              onPressed: onResetDir,
                              icon: const Icon(AppSymbols.restartAlt),
                            )
                          : const SizedBox(
                              key: ValueKey('directory-placeholder'),
                              width: 24,
                              height: 24,
                            ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
            LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 420;
                final analyzeButton = AnimatedScale(
                  duration: SegmerisMotion.duration(
                    context,
                    SegmerisMotion.medium,
                  ),
                  curve: SegmerisMotion.spatial,
                  scale: analyzing ? 0.98 : 1,
                  child: OutlinedButton.icon(
                    style: const ButtonStyle(
                      sizeVariant: ButtonSizeVariant.medium,
                    ),
                    onPressed: analyzing ? null : onAnalyze,
                    icon: analyzing
                        ? SizedBox(
                            width: 18,
                            height: 18,
                            child: TickerMode(
                              enabled: SegmerisMotion.enabled(context),
                              child: const CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
                            ),
                          )
                        : const Icon(AppSymbols.manageSearch),
                    label: Text(l.text('analyze')),
                  ),
                );
                final downloadButton = AnimatedScale(
                  duration: SegmerisMotion.duration(
                    context,
                    SegmerisMotion.medium,
                  ),
                  curve: SegmerisMotion.spatial,
                  scale: running ? 0.98 : 1,
                  child: FilledButton.icon(
                    style: const ButtonStyle(
                      sizeVariant: ButtonSizeVariant.medium,
                    ),
                    onPressed: analyzing ? null : onDownload,
                    icon: const Icon(AppSymbols.download),
                    label: Text(l.text('download')),
                  ),
                );

                if (compact) {
                  return Column(
                    children: [
                      SizedBox(width: double.infinity, child: analyzeButton),
                      const SizedBox(height: 12),
                      SizedBox(width: double.infinity, child: downloadButton),
                    ],
                  );
                }

                return Row(
                  children: [
                    Expanded(child: analyzeButton),
                    const SizedBox(width: 12),
                    Expanded(child: downloadButton),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(AppSymbols.info, size: 16, color: cs.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l.text('download_hint'),
                    style: t.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            HomeDownloadTuning(
              concurrencyController: concurrencyController,
              retriesController: retriesController,
              videoBitrateController: videoBitrateController,
              audioBitrateController: audioBitrateController,
              enabled: !analyzing,
              keepTemp: keepTemp,
              onKeepTempChanged: onKeepTempChanged,
            ),
          ],
        ),
      ),
    );
  }
}
