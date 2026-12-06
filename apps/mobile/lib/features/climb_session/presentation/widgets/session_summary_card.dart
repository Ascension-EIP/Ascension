// @date 2026-12-07
// @file session_summary_card.dart
// @brief Reusable clickable card displaying a climbing session summary.
// @project Ascension
// @copyright (c) 2026 Ascension
// @status done
import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:intl/intl.dart';
import 'package:mobile/core/l10n/app_localizations.dart';
import 'package:mobile/features/climb_session/domain/entities/climb_session.dart';

/// Clickable summary card for a completed climbing session.
class SessionSummaryCard extends StatelessWidget {
  const SessionSummaryCard({
    super.key,
    required this.session,
    this.onTap,
    this.onLongPress,
  });

  final ClimbSession session;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  String _formatDuration(Duration duration) {
    final safeDuration = duration.isNegative ? Duration.zero : duration;
    final hours = safeDuration.inHours;
    final minutes = safeDuration.inMinutes.remainder(60);
    if (hours > 0) {
      return '${hours}h ${minutes}min';
    }
    return '${minutes}min';
  }

  @override
  Widget build(BuildContext context) {
    final locale = Localizations.localeOf(context).toString();
    final dateStr = DateFormat(
      'EEEE d MMMM, HH:mm',
      locale,
    ).format(session.startedAt.toLocal());
    final capitalizedDate = dateStr.isNotEmpty
        ? dateStr[0].toUpperCase() + dateStr.substring(1)
        : '';
    final durationStr = _formatDuration(session.duration);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onLongPress: onLongPress,
      child: FCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Text(
                      capitalizedDate,
                      style: context.theme.typography.body.xs.copyWith(
                        color: context.theme.colors.mutedForeground,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  FBadge(
                    variant: FBadgeVariant.outline,
                    child: Text(context.tr(session.visibility.translationKey)),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      context.tr(session.name),
                      style: context.theme.typography.body.md.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  if (onTap != null) ...[
                    const SizedBox(width: 8),
                    Icon(
                      FLucideIcons.chevronRight,
                      size: 16,
                      color: context.theme.colors.mutedForeground,
                    ),
                  ],
                ],
              ),
              if (session.location != null && session.location!.isNotEmpty) ...[
                const SizedBox(height: 6),
                Row(
                  children: [
                    Icon(
                      FLucideIcons.mapPin,
                      size: 14,
                      color: context.theme.colors.mutedForeground,
                    ),
                    const SizedBox(width: 4),
                    Expanded(
                      child: Text(
                        session.location!,
                        style: context.theme.typography.body.xs.copyWith(
                          color: context.theme.colors.mutedForeground,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(
                    FLucideIcons.scan,
                    size: 14,
                    color: context.theme.colors.mutedForeground,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '${session.analyses.length} ${session.analyses.length > 1 ? context.tr('sessions.analysesPlural') : context.tr('sessions.analysisSingular')}',
                    style: context.theme.typography.body.xs.copyWith(
                      color: context.theme.colors.mutedForeground,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Icon(
                    FLucideIcons.clock,
                    size: 14,
                    color: context.theme.colors.mutedForeground,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    durationStr,
                    style: context.theme.typography.body.xs.copyWith(
                      color: context.theme.colors.mutedForeground,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
