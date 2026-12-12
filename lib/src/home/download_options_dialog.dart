import 'package:material_ui/material_ui.dart';

import 'package:segmeris/src/app/app_symbols.dart';
import 'package:segmeris/src/app/app_localizations.dart';
import 'package:segmeris/src/home/home_widgets.dart';
import 'package:segmeris/src/rust/api/downloader.dart';

const previewOnlyWarningCode = 'bilibili-preview-only';

bool inspectionOffersPreviewOnly(MediaInspectionResult inspection) => inspection
    .warnings
    .any((warning) => warning.contains(previewOnlyWarningCode));

Future<MediaCandidate?> showDownloadOptionsDialog(
  BuildContext context, {
  required MediaInspectionResult inspection,
  MediaCandidate? initial,
  String hintKey = 'quality_dialog_hint',
  VoidCallback? onOpenAuthBrowser,
  VoidCallback? onQrLogin,
}) {
  if (inspection.candidates.isEmpty) {
    return Future<MediaCandidate?>.value();
  }
  return showDialog<MediaCandidate>(
    animationStyle: SegmerisMotion.overlay(context),
    context: context,
    builder: (context) => _DownloadOptionsDialog(
      inspection: inspection,
      initial: initial,
      hintKey: hintKey,
      onOpenAuthBrowser: onOpenAuthBrowser,
      onQrLogin: onQrLogin,
    ),
  );
}

class _DownloadOptionsDialog extends StatefulWidget {
  const _DownloadOptionsDialog({
    required this.inspection,
    required this.initial,
    required this.hintKey,
    required this.onOpenAuthBrowser,
    required this.onQrLogin,
  });

  final MediaInspectionResult inspection;
  final MediaCandidate? initial;
  final String hintKey;
  final VoidCallback? onOpenAuthBrowser;
  final VoidCallback? onQrLogin;

  @override
  State<_DownloadOptionsDialog> createState() => _DownloadOptionsDialogState();
}

class _DownloadOptionsDialogState extends State<_DownloadOptionsDialog> {
  late MediaCandidate _selected;

  @override
  void initState() {
    super.initState();
    final candidates = widget.inspection.candidates;
    _selected = candidates.firstWhere(
      (candidate) => candidate.id == widget.initial?.id,
      orElse: () => candidates.first,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final cs = t.colorScheme;
    final pageTitle = widget.inspection.pageTitle.trim();
    final previewOnly = inspectionOffersPreviewOnly(widget.inspection);

    return AlertDialog(
      title: Text(l.text('quality_dialog_title')),
      content: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (pageTitle.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text(
                  pageTitle,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: t.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                l.text(widget.hintKey),
                style: t.textTheme.bodySmall?.copyWith(
                  color: cs.onSurfaceVariant,
                ),
              ),
            ),
            Flexible(
              child: SingleChildScrollView(
                child: Column(
                  children: [
                    for (final candidate in widget.inspection.candidates)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: CandidateTile(
                          candidate: candidate,
                          selected: candidate.id == _selected.id,
                          onTap: () => setState(() => _selected = candidate),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            if (previewOnly) ...[
              const SizedBox(height: 12),
              InspectionWarningTile(
                warning: widget.inspection.warnings.firstWhere(
                  (warning) => warning.contains(previewOnlyWarningCode),
                ),
              ),
              if (widget.onOpenAuthBrowser != null || widget.onQrLogin != null)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    // The QR route needs no embedded browser, so it is the
                    // one offered first; the browser stays for sites whose
                    // login is not Bilibili.
                    if (widget.onQrLogin != null)
                      FilledButton.icon(
                        onPressed: () {
                          Navigator.of(context).pop();
                          widget.onQrLogin!();
                        },
                        icon: const Icon(AppSymbols.qrCode2, size: 18),
                        label: Text(l.text('qr_login_title')),
                      ),
                    if (widget.onOpenAuthBrowser != null)
                      TextButton.icon(
                        onPressed: () {
                          Navigator.of(context).pop();
                          widget.onOpenAuthBrowser!();
                        },
                        icon: const Icon(AppSymbols.openInBrowser, size: 18),
                        label: Text(l.text('auth_browser_open')),
                      ),
                  ],
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: Text(l.text('cancel')),
        ),
        FilledButton.icon(
          onPressed: () => Navigator.of(context).pop(_selected),
          icon: const Icon(AppSymbols.download, size: 18),
          label: Text(l.text('start_download')),
        ),
      ],
    );
  }
}
