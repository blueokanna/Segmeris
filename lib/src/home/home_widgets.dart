import 'package:material_ui/material_ui.dart';
import 'package:segmeris/src/app/app_symbols.dart';
import 'package:segmeris/src/app/app_localizations.dart';
import 'package:segmeris/src/app/app_motion.dart';
import 'package:segmeris/src/app/app_theme.dart';
import 'package:segmeris/src/app/runtime_capabilities.dart';
import 'package:segmeris/src/rust/api/downloader.dart';

export 'package:segmeris/src/app/app_motion.dart';

/// Keep the output folder and filename visible on compact cards. The original
/// path is used for the tooltip and all file operations, including UNC paths.
String compactOutputPath(String path) {
  if (path.startsWith('content://')) return path;
  final separator = path.contains('\\') ? '\\' : '/';
  final parts = path.split(separator);
  if (parts.length < 4 || path.length < 42) return path;
  return ['…', ...parts.skip(parts.length - 2)].join(separator);
}

Widget segmerisFadeScaleTransition(Widget child, Animation<double> animation) {
  return FadeTransition(
    opacity: animation.drive(CurveTween(curve: SegmerisMotion.effects)),
    child: ScaleTransition(
      scale: Tween<double>(
        begin: 0.96,
        end: 1,
      ).chain(CurveTween(curve: SegmerisMotion.spatial)).animate(animation),
      child: child,
    ),
  );
}

Widget segmerisSharedAxisTransition(Widget child, Animation<double> animation) {
  final slide = Tween<Offset>(
    begin: const Offset(0, 0.045),
    end: Offset.zero,
  ).chain(CurveTween(curve: SegmerisMotion.spatial)).animate(animation);
  return FadeTransition(
    opacity: animation.drive(CurveTween(curve: SegmerisMotion.effects)),
    child: SlideTransition(position: slide, child: child),
  );
}

class SectionCard extends StatelessWidget {
  const SectionCard({
    super.key,
    required this.title,
    this.subtitle,
    required this.icon,
    required this.iconShape,
    required this.child,
    this.trailing,
  });

  final String title;
  final String? subtitle;
  final IconData icon;
  final RoundedPolygon iconShape;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cs = t.colorScheme;
    final shapes = SegmerisShapes.of(context);
    final spacing = SegmerisSpacing.of(context);
    return Material(
      color: cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: shapes.card,
        side: BorderSide(color: cs.outlineVariant.withValues(alpha: 0.55)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          spacing.lg,
          spacing.lg,
          spacing.lg,
          spacing.xl,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: ShapeDecoration(
                    shape: MaterialShapeBorder(shape: iconShape),
                    color: cs.primaryContainer,
                  ),
                  child: Icon(icon, color: cs.onPrimaryContainer),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: t.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (subtitle case final text?) ...[
                        const SizedBox(height: 2),
                        Text(
                          text,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: t.textTheme.bodySmall?.copyWith(
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (trailing != null) ...[const SizedBox(width: 8), trailing!],
              ],
            ),
            SizedBox(height: spacing.lg),
            child,
          ],
        ),
      ),
    );
  }
}

class CandidateTile extends StatelessWidget {
  const CandidateTile({
    super.key,
    required this.candidate,
    required this.selected,
    required this.onTap,
  });

  final MediaCandidate candidate;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final cs = t.colorScheme;
    final shapes = SegmerisShapes.of(context);
    final direct = candidate.extractor == 'direct';
    final quality = direct
        ? l.text('direct_media')
        : candidate.qualityLabel.trim();
    final badge = candidate.qualityBadge.trim();
    final codec = candidate.codec.trim();
    final title = candidate.title.trim();
    return AnimatedSlide(
      duration: SegmerisMotion.duration(context, SegmerisMotion.medium),
      curve: SegmerisMotion.spatial,
      offset: selected ? Offset.zero : const Offset(0, 0.018),
      child: AnimatedScale(
        duration: SegmerisMotion.duration(context, SegmerisMotion.medium),
        curve: SegmerisMotion.spatial,
        scale: selected ? 1 : 0.986,
        child: Material(
          color: Colors.transparent,
          borderRadius: shapes.md,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: AnimatedContainer(
              duration: SegmerisMotion.duration(context, SegmerisMotion.medium),
              curve: SegmerisMotion.effects,
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 16),
              decoration: BoxDecoration(
                borderRadius: shapes.md,
                border: Border.all(
                  color: selected
                      ? cs.primary
                      : cs.outlineVariant.withValues(alpha: 0.62),
                  width: selected ? 2 : 1,
                ),
                color: selected
                    ? cs.secondaryContainer
                    : cs.surfaceContainerHigh,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              quality.isEmpty ? 'Auto' : quality,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: t.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                letterSpacing: 0.1,
                              ),
                            ),
                            if (badge.isNotEmpty)
                              QualityBadgePill(label: badge),
                          ],
                        ),
                      ),
                      AnimatedSwitcher(
                        duration: SegmerisMotion.duration(
                          context,
                          SegmerisMotion.fast,
                        ),
                        transitionBuilder: segmerisFadeScaleTransition,
                        child: selected
                            ? Icon(
                                AppSymbols.checkCircle,
                                key: const ValueKey('selected-check'),
                                color: cs.primary,
                              )
                            : const SizedBox(
                                key: ValueKey('selected-empty'),
                                width: 24,
                              ),
                      ),
                    ],
                  ),
                  if (title.isNotEmpty && title != quality) ...[
                    const SizedBox(height: 6),
                    Text(
                      title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.textTheme.bodyMedium?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      MiniChip(label: candidate.protocol.toUpperCase()),
                      if (candidate.primary) MiniChip(label: l.text('core')),
                      if (codec.isNotEmpty) MiniChip(label: codec),
                      MiniChip(label: candidate.container.toUpperCase()),
                      if (candidate.width > 0 && candidate.height > 0)
                        MiniChip(
                          label: '${candidate.width}x${candidate.height}',
                        ),
                      if (candidate.durationSeconds > 0)
                        MiniChip(
                          label: '${candidate.durationSeconds.round()}s',
                        ),
                      if (candidate.segmentCount > 0)
                        MiniChip(
                          label:
                              '${candidate.segmentCount} ${l.text('segments')}',
                        ),
                      if (candidate.audioUrl != null)
                        const MiniChip(label: 'AV'),
                      if (candidate.requiresFfmpeg)
                        const MiniChip(label: 'FFmpeg'),
                    ],
                  ),
                  const SizedBox(height: 10),
                  if (candidate.reason.isNotEmpty && !direct) ...[
                    Text(
                      candidate.reason,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: t.textTheme.bodySmall?.copyWith(
                        color: cs.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 8),
                  ],
                  Text(
                    candidate.mediaUrl,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: t.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class QualityBadgePill extends StatelessWidget {
  const QualityBadgePill({super.key, required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cs = t.colorScheme;
    final premium = label.contains('会员');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        borderRadius: SegmerisShapes.of(context).pill,
        color: cs.tertiaryContainer,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (premium) ...[
            Icon(
              AppSymbols.workspacePremium,
              size: 13,
              color: cs.onTertiaryContainer,
            ),
            const SizedBox(width: 4),
          ],
          Text(
            label,
            style: t.textTheme.labelSmall?.copyWith(
              color: cs.onTertiaryContainer,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.2,
            ),
          ),
        ],
      ),
    );
  }
}

class RevealMotion extends StatefulWidget {
  const RevealMotion({
    super.key,
    required this.child,
    this.delay = Duration.zero,
    this.offset = const Offset(0, 0.04),
  });

  final Widget child;
  final Duration delay;
  final Offset offset;

  @override
  State<RevealMotion> createState() => _RevealMotionState();
}

class _RevealMotionState extends State<RevealMotion>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Animation<double> _opacity;
  late Animation<double> _scale;
  late Animation<Offset> _slide;
  bool? _reducedMotion;
  bool _started = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: SegmerisMotion.slow,
    );
    _configureAnimations();
  }

  void _configureAnimations() {
    final duration = widget.delay + SegmerisMotion.slow;
    final start = widget.delay.inMicroseconds / duration.inMicroseconds;
    _controller.duration = duration;
    final curve = CurveTween(
      curve: Interval(start, 1, curve: SegmerisMotion.slowSpatial),
    ).animate(_controller);
    _opacity = CurveTween(
      curve: Interval(
        start,
        start + (1 - start) * 0.72,
        curve: SegmerisMotion.effects,
      ),
    ).animate(_controller);
    _scale = Tween<double>(begin: 0.985, end: 1).animate(curve);
    _slide = Tween<Offset>(
      begin: widget.offset,
      end: Offset.zero,
    ).animate(curve);
  }

  void _play() {
    if (_reducedMotion == true) {
      _started = true;
      _controller.value = 1;
    } else if (!_started) {
      _started = true;
      _controller.forward();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reducedMotion = !SegmerisMotion.enabled(context);
    if (_reducedMotion != reducedMotion) {
      _reducedMotion = reducedMotion;
      _play();
    }
  }

  @override
  void didUpdateWidget(covariant RevealMotion oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.delay != widget.delay || oldWidget.offset != widget.offset) {
      _configureAnimations();
      _play();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!SegmerisMotion.enabled(context)) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: ScaleTransition(scale: _scale, child: widget.child),
      ),
    );
  }
}

class MiniChip extends StatelessWidget {
  const MiniChip({super.key, required this.label, this.icon});

  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cs = t.colorScheme;
    final shapes = SegmerisShapes.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        borderRadius: shapes.pill,
        color: cs.surfaceContainerHighest,
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.28)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: cs.onSurfaceVariant),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              softWrap: true,
              style: t.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class RuntimeCapabilitiesPanel extends StatelessWidget {
  const RuntimeCapabilitiesPanel({super.key, required this.capabilities});

  final Future<PlatformCapabilitySnapshot> capabilities;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final cs = t.colorScheme;

    final shapes = SegmerisShapes.of(context);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        borderRadius: shapes.md,
        color: cs.surfaceContainerHigh.withValues(alpha: 0.52),
        border: Border.all(color: cs.outlineVariant.withValues(alpha: 0.5)),
      ),
      child: FutureBuilder<PlatformCapabilitySnapshot>(
        future: capabilities,
        builder: (context, snapshot) {
          final report = snapshot.data;
          final content = AnimatedSwitcher(
            duration: SegmerisMotion.duration(context, SegmerisMotion.medium),
            transitionBuilder: segmerisSharedAxisTransition,
            child: snapshot.hasError
                ? Text(
                    l.text('not_available'),
                    key: const ValueKey('capabilities-error'),
                  )
                : report == null
                ? Row(
                    key: const ValueKey('capabilities-loading'),
                    children: [
                      SizedBox(
                        width: 20,
                        height: 20,
                        child: TickerMode(
                          enabled: SegmerisMotion.enabled(context),
                          child: CircularProgressIndicator(
                            strokeWidth: 2.4,
                            color: cs.primary,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          l.text('probing_capabilities'),
                          style: t.textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  )
                : _RuntimeCapabilityContent(
                    key: const ValueKey('capabilities-ready'),
                    report: report,
                  ),
          );
          if (!SegmerisMotion.enabled(context)) return content;
          return AnimatedSize(
            duration: SegmerisMotion.medium,
            curve: SegmerisMotion.effects,
            alignment: Alignment.topCenter,
            child: content,
          );
        },
      ),
    );
  }
}

class _RuntimeCapabilityContent extends StatelessWidget {
  const _RuntimeCapabilityContent({super.key, required this.report});

  final PlatformCapabilitySnapshot report;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final t = Theme.of(context);
    final cs = t.colorScheme;
    final encoders = report.videoEncoders;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(AppSymbols.memory, color: cs.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    l.text('runtime_capabilities'),
                    style: t.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    '${report.platform.toUpperCase()} · ${report.transcoderBackend}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: t.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _CapabilityIndicator(
              label: 'FFmpeg',
              available: report.ffmpegAvailable,
            ),
            _CapabilityIndicator(
              label: 'yt-dlp',
              available: report.ytdlpAvailable,
            ),
            _CapabilityIndicator(
              label: l.text('hardware_encoder'),
              available: report.hardwareAccelerated,
            ),
            const MiniChip(label: 'HLS · DASH'),
            const MiniChip(label: 'YouTube · Bilibili'),
          ],
        ),
        if (encoders.isNotEmpty) ...[
          const SizedBox(height: 14),
          Text(
            l.text('video_encoders'),
            style: t.textTheme.labelLarge?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 6),
          for (final encoder in encoders)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(AppSymbols.checkCircle, size: 16, color: cs.primary),
                  const SizedBox(width: 8),
                  Expanded(child: Text(encoder, style: t.textTheme.bodySmall)),
                ],
              ),
            ),
        ],
        if (report.unavailableVideoEncoders.isNotEmpty) ...[
          const SizedBox(height: 10),
          Material(
            type: MaterialType.transparency,
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 8),
              title: Text(
                l.text('unavailable_encoders'),
                style: t.textTheme.labelLarge,
              ),
              subtitle: Text(
                l.text('unavailable_encoders_hint'),
                style: t.textTheme.bodySmall,
              ),
              children: [
                for (final encoder in report.unavailableVideoEncoders)
                  ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(AppSymbols.info, size: 18),
                    title: Text(encoder, style: t.textTheme.bodySmall),
                    subtitle: switch (report.encoderDiagnostics[encoder]) {
                      final String reason => Text(
                        l.text(reason),
                        style: t.textTheme.bodySmall,
                      ),
                      _ => null,
                    },
                  ),
              ],
            ),
          ),
        ],
        if (report.videoDecoders.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(
            '${l.text('video_decoders')}: ${report.videoDecoders.length}',
            style: t.textTheme.bodySmall?.copyWith(
              color: cs.onSurfaceVariant,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
        for (final note in report.notes) ...[
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(AppSymbols.info, size: 16, color: cs.onSurfaceVariant),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l.text(note),
                  style: t.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _CapabilityIndicator extends StatelessWidget {
  const _CapabilityIndicator({required this.label, required this.available});

  final String label;
  final bool? available;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final cs = Theme.of(context).colorScheme;
    final background = switch (available) {
      true => cs.primaryContainer,
      false => cs.errorContainer,
      null => cs.surfaceContainerHighest,
    };
    final foreground = switch (available) {
      true => cs.onPrimaryContainer,
      false => cs.onErrorContainer,
      null => cs.onSurfaceVariant,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 7),
      decoration: BoxDecoration(
        color: background,
        borderRadius: SegmerisShapes.of(context).pill,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            switch (available) {
              true => AppSymbols.check,
              false => AppSymbols.close,
              null => AppSymbols.help,
            },
            size: 15,
            color: foreground,
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              '$label · ${l.text(switch (available) {
                true => 'available',
                false => 'not_available',
                null => 'unknown',
              })}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelSmall
                  ?.copyWith(color: foreground, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

class DisplayPreviewCard extends StatelessWidget {
  const DisplayPreviewCard({
    super.key,
    required this.profile,
    required this.localeLabel,
  });

  final AppThemeProfile profile;
  final String localeLabel;

  @override
  Widget build(BuildContext context) {
    // Reflect the active theme (including platform brightness, font and dynamic
    // color) without generating another scheme on every AnimatedTheme frame.
    final previewTheme = Theme.of(context);
    final cs = previewTheme.colorScheme;
    final isDark = previewTheme.brightness == Brightness.dark;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        borderRadius: SegmerisShapes.of(context).card,
        color: cs.surfaceContainer,
        border: Border.all(color: cs.outlineVariant),
      ),
      child: Row(
        children: [
          AnimatedSwitcher(
            duration: SegmerisMotion.duration(context, SegmerisMotion.medium),
            transitionBuilder: segmerisFadeScaleTransition,
            child: Container(
              key: ValueKey(isDark),
              width: 52,
              height: 52,
              decoration: ShapeDecoration(
                color: cs.primary,
                shape: MaterialShapeBorder(
                  shape: isDark
                      ? MaterialShapes.clover4Leaf
                      : MaterialShapes.sunny,
                ),
              ),
              child: Icon(
                isDark ? AppSymbols.darkMode : AppSymbols.lightMode,
                color: cs.onPrimary,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  profile.name,
                  style: previewTheme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  localeLabel,
                  style: previewTheme.textTheme.bodySmall?.copyWith(
                    color: cs.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (MediaQuery.sizeOf(context).width >= 400)
            for (final color in [cs.primary, cs.secondary, cs.tertiary])
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 8),
                child: ThemeDot(color: color),
              ),
        ],
      ),
    );
  }
}

class ThemePaletteCard extends StatelessWidget {
  const ThemePaletteCard({
    super.key,
    required this.profile,
    required this.selected,
    this.onTap,
  });

  final AppThemeProfile profile;
  final bool selected;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cs = t.colorScheme;
    final shapes = SegmerisShapes.of(context);
    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        borderRadius: shapes.md,
        onTap: onTap,
        child: AnimatedContainer(
          duration: SegmerisMotion.duration(context, SegmerisMotion.medium),
          curve: SegmerisMotion.effects,
          width: 172,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: selected ? shapes.xl : shapes.lg,
            color: selected ? cs.primaryContainer : cs.surfaceContainerHigh,
            border: Border.all(
              color: selected ? cs.primary : cs.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: 52,
                decoration: BoxDecoration(
                  borderRadius: shapes.md,
                  color: t.brightness == Brightness.light
                      ? profile.canvasLight
                      : profile.canvasDark,
                ),
                child: Row(
                  children: [
                    const SizedBox(width: 12),
                    ThemeDot(color: profile.seed),
                    const SizedBox(width: 8),
                    ThemeDot(color: profile.accent),
                    const Spacer(),
                    AnimatedSwitcher(
                      duration: SegmerisMotion.duration(
                        context,
                        SegmerisMotion.fast,
                      ),
                      transitionBuilder: segmerisFadeScaleTransition,
                      child: selected
                          ? Icon(
                              AppSymbols.checkCircle,
                              key: ValueKey(profile.id),
                              color: t.brightness == Brightness.light
                                  ? Colors.black87
                                  : Colors.white,
                            )
                          : const SizedBox(width: 24),
                    ),
                    const SizedBox(width: 10),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Text(
                profile.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: t.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class InspectionWarningTile extends StatelessWidget {
  const InspectionWarningTile({super.key, required this.warning});

  final String warning;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final parsed = InspectionWarningData.parse(warning, t.colorScheme);
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        borderRadius: SegmerisShapes.of(context).md,
        color: parsed.background,
        border: Border.all(color: parsed.border),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: parsed.accent.withValues(alpha: 0.14),
            ),
            child: Icon(parsed.icon, size: 18, color: parsed.accent),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    MiniChip(label: parsed.scopeLabel),
                    MiniChip(label: parsed.codeLabel),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  parsed.message,
                  style: t.textTheme.bodySmall?.copyWith(
                    color: parsed.foreground,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class InspectionWarningData {
  const InspectionWarningData({
    required this.scopeLabel,
    required this.codeLabel,
    required this.message,
    required this.icon,
    required this.background,
    required this.border,
    required this.accent,
    required this.foreground,
  });

  final String scopeLabel;
  final String codeLabel;
  final String message;
  final IconData icon;
  final Color background;
  final Color border;
  final Color accent;
  final Color foreground;

  static InspectionWarningData parse(String raw, ColorScheme cs) {
    final match = RegExp(r'^\[([^:\]]+):([^\]]+)\]\s*(.+)$').firstMatch(raw);
    final scope = match?.group(1)?.trim().toLowerCase() ?? 'notice';
    final code = match?.group(2)?.trim() ?? 'general';
    final message = match?.group(3)?.trim() ?? raw;

    switch (scope) {
      case 'auth':
        return InspectionWarningData(
          scopeLabel: 'AUTH',
          codeLabel: code.toUpperCase(),
          message: message,
          icon: AppSymbols.shield,
          background: cs.errorContainer.withValues(alpha: 0.72),
          border: cs.error.withValues(alpha: 0.24),
          accent: cs.error,
          foreground: cs.onErrorContainer,
        );
      case 'site':
        return InspectionWarningData(
          scopeLabel: 'SITE',
          codeLabel: code.toUpperCase(),
          message: message,
          icon: AppSymbols.language,
          background: cs.tertiaryContainer.withValues(alpha: 0.74),
          border: cs.tertiary.withValues(alpha: 0.24),
          accent: cs.tertiary,
          foreground: cs.onTertiaryContainer,
        );
      case 'media':
        return InspectionWarningData(
          scopeLabel: 'MEDIA',
          codeLabel: code.toUpperCase(),
          message: message,
          icon: AppSymbols.movieCreation,
          background: cs.primaryContainer.withValues(alpha: 0.7),
          border: cs.primary.withValues(alpha: 0.24),
          accent: cs.primary,
          foreground: cs.onPrimaryContainer,
        );
      default:
        return InspectionWarningData(
          scopeLabel: 'NOTICE',
          codeLabel: code.toUpperCase(),
          message: message,
          icon: AppSymbols.info,
          background: cs.surfaceContainerHigh.withValues(alpha: 0.74),
          border: cs.outlineVariant.withValues(alpha: 0.32),
          accent: cs.secondary,
          foreground: cs.onSurface,
        );
    }
  }
}

class ThemeDot extends StatelessWidget {
  const ThemeDot({super.key, required this.color});

  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 18,
      height: 18,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

class StatusBadge extends StatelessWidget {
  const StatusBadge({super.key, required this.label, required this.color});

  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final shapes = SegmerisShapes.of(context);
    final brightness = ThemeData.estimateBrightnessForColor(color);
    final foreground = brightness == Brightness.dark
        ? Colors.white
        : Colors.black87;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        borderRadius: shapes.pill,
        color: color,
        border: Border.all(color: foreground.withValues(alpha: 0.08)),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: Theme.of(context).textTheme.labelMedium
            ?.copyWith(color: foreground, fontWeight: FontWeight.w700),
      ),
    );
  }
}

/// A stable status marker. The adjacent progress indicator already conveys
/// activity, so task lists do not need one indefinitely repeating ticker each.
class StatusPulseDot extends StatelessWidget {
  const StatusPulseDot({
    super.key,
    required this.active,
    required this.color,
    this.size = 12,
  });

  final bool active;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: size * 2.4,
    height: size * 2.4,
    child: Center(
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: color,
          border: active
              ? Border.all(color: color.withValues(alpha: 0.3), width: 2)
              : null,
        ),
      ),
    ),
  );
}

class SmoothLinearProgressIndicator extends StatelessWidget {
  const SmoothLinearProgressIndicator({
    super.key,
    required this.value,
    this.color,
    this.backgroundColor,
    this.minHeight = 6,
  });

  final double? value;
  final Color? color;
  final Color? backgroundColor;
  final double minHeight;

  @override
  Widget build(BuildContext context) {
    final target = value?.clamp(0.0, 1.0);
    final radius = SegmerisShapes.of(context).xs;
    if (target == null) {
      return TickerMode(
        enabled: SegmerisMotion.enabled(context),
        child: ClipRRect(
          borderRadius: radius,
          child: LinearProgressIndicator(
            minHeight: minHeight,
            color: color,
            backgroundColor: backgroundColor,
          ),
        ),
      );
    }

    return TweenAnimationBuilder<double>(
      tween: Tween<double>(end: target),
      duration: SegmerisMotion.duration(context, SegmerisMotion.medium),
      curve: SegmerisMotion.effects,
      builder: (context, animatedValue, _) => ClipRRect(
        borderRadius: radius,
        child: LinearProgressIndicator(
          minHeight: minHeight,
          value: animatedValue,
          color: color,
          backgroundColor: backgroundColor,
        ),
      ),
    );
  }
}

class BatteryBanner extends StatelessWidget {
  const BatteryBanner({
    super.key,
    required this.title,
    required this.body,
    required this.buttonLabel,
    required this.onRequest,
  });

  final String title;
  final String body;
  final String buttonLabel;
  final VoidCallback onRequest;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    final cs = t.colorScheme;
    final shapes = SegmerisShapes.of(context);
    final spacing = SegmerisSpacing.of(context);
    return Container(
      decoration: BoxDecoration(
        borderRadius: shapes.md,
        color: cs.tertiaryContainer,
      ),
      child: Padding(
        padding: EdgeInsets.all(spacing.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(AppSymbols.batterySaver, color: cs.onTertiaryContainer),
                const SizedBox(width: 8),
                Text(
                  title,
                  style: t.textTheme.titleSmall?.copyWith(
                    color: cs.onTertiaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              body,
              style: t.textTheme.bodyMedium?.copyWith(
                color: cs.onTertiaryContainer,
              ),
            ),
            const SizedBox(height: 14),
            Align(
              alignment: Alignment.centerRight,
              child: FilledButton.tonal(
                onPressed: onRequest,
                child: Text(buttonLabel),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
