// @date 2026-12-07
// @file analysis_summary_card.dart
// @brief Reusable clickable card displaying a climbing analysis summary and status.
// @project Ascension
// @copyright (c) 2026 Ascension
// @status done
import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:intl/intl.dart';
import 'package:mobile/core/l10n/app_localizations.dart';
import 'package:mobile/features/climb_session/domain/entities/climb_session.dart';

/// Clickable summary card for a climbing analysis run.
class AnalysisSummaryCard extends StatelessWidget {
  const AnalysisSummaryCard({
    super.key,
    required this.analysis,
    this.onTap,
    this.onLongPress,
    this.timeOnly = false,
    this.showProgressBar = true,
  });

  final ClimbAnalysisSummary analysis;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;
  final bool timeOnly;
  final bool showProgressBar;

  FBadgeVariant _badgeVariant(AnalysisStatus status) {
    switch (status) {
      case AnalysisStatus.completed:
        return FBadgeVariant.secondary;
      case AnalysisStatus.inProgress:
        return FBadgeVariant.primary;
      case AnalysisStatus.failed:
        return FBadgeVariant.destructive;
    }
  }

  IconData _statusIcon(AnalysisStatus status) {
    switch (status) {
      case AnalysisStatus.completed:
        return FLucideIcons.checkCircle2;
      case AnalysisStatus.inProgress:
        return FLucideIcons.loader2;
      case AnalysisStatus.failed:
        return FLucideIcons.alertTriangle;
    }
  }

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toString();
    final localDate = analysis.createdAt.toLocal();
    final dateStr = timeOnly
        ? DateFormat('HH:mm', locale).format(localDate)
        : DateFormat('d MMMM, HH:mm', locale).format(localDate);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: FCard(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          context.tr(analysis.title),
                          style: context.theme.typography.body.sm.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          dateStr,
                          style: context.theme.typography.body.xs.copyWith(
                            color: context.theme.colors.mutedForeground,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  FBadge(
                    variant: _badgeVariant(analysis.status),
                    child: Builder(
                      builder: (badgeContext) {
                        final fgColor = DefaultTextStyle.of(badgeContext)
                            .style
                            .color;
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (analysis.status == AnalysisStatus.inProgress)
                              _SpinningLoaderIcon(size: 12, color: fgColor)
                            else
                              Icon(
                                _statusIcon(analysis.status),
                                size: 12,
                                color: fgColor,
                              ),
                            const SizedBox(width: 4),
                            Text(context.tr(analysis.status.translationKey)),
                          ],
                        );
                      },
                    ),
                  ),
                  if (onTap != null) ...[
                    const SizedBox(width: 6),
                    Icon(
                      FLucideIcons.chevronRight,
                      size: 16,
                      color: context.theme.colors.mutedForeground,
                    ),
                  ],
                ],
              ),
              if (showProgressBar && analysis.isInProgress) ...[
                const SizedBox(height: 10),
                if (analysis.remainingSeconds != null)
                  Text(
                    context.tr('sessions.inProgressDetail', {
                      'progress': '${analysis.progressPercentage ?? 0}',
                      'seconds': '${analysis.remainingSeconds ?? 0}',
                    }),
                    style: context.theme.typography.body.xs.copyWith(
                      color: context.theme.colors.mutedForeground,
                    ),
                  )
                else
                  Text(
                    '${analysis.progressPercentage ?? 0}%',
                    style: context.theme.typography.body.xs.copyWith(
                      color: context.theme.colors.mutedForeground,
                    ),
                  ),
                const SizedBox(height: 6),
                FDeterminateProgress(
                  value: ((analysis.progressPercentage ?? 0) / 100.0).clamp(
                    0.0,
                    1.0,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _SpinningLoaderIcon extends StatefulWidget {
  const _SpinningLoaderIcon({required this.size, this.color});

  final double size;
  final Color? color;

  @override
  State<_SpinningLoaderIcon> createState() => _SpinningLoaderIconState();
}

class _SpinningLoaderIconState extends State<_SpinningLoaderIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RotationTransition(
      turns: _controller,
      child: Icon(FLucideIcons.loader2, size: widget.size, color: widget.color),
    );
  }
}
