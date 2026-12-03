// @date 2026-11-21
// @file analysis_advice_tab.dart
// @brief Tab presenting AI coaching advice or deployment placeholder.
// @project Ascension
// @author Nicolas TORO <nicolas.toro@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
import 'package:diacritic/diacritic.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:forui/forui.dart';
import 'package:mobile/core/l10n/app_localizations.dart';
import 'package:mobile/features/analysis/domain/entities/pose_landmarks.dart';

/// Available sorting modes for coaching advice items.
enum AdviceSortOption { chronological, priority, category }

class AnalysisAdviceTab extends StatefulWidget {
  const AnalysisAdviceTab({
    super.key,
    this.advice,
    this.analysisResult,
    this.onTimecodeTap,
    this.adviceError,
    this.isRetrying = false,
    this.onRetry,
  });

  final AnalysisAdvice? advice;
  final PoseAnalysisResult? analysisResult;
  final ValueChanged<Duration>? onTimecodeTap;
  final String? adviceError;
  final bool isRetrying;
  final VoidCallback? onRetry;

  @override
  State<AnalysisAdviceTab> createState() => _AnalysisAdviceTabState();
}

class _AnalysisAdviceTabState extends State<AnalysisAdviceTab> {
  AdviceSortOption _sortOption = AdviceSortOption.chronological;

  List<AdviceItem> _sortedItems(BuildContext context, List<AdviceItem> items) {
    final sorted = List<AdviceItem>.from(items);
    const maxFrame = 1 << 30;

    switch (_sortOption) {
      case AdviceSortOption.chronological:
        sorted.sort((a, b) {
          final frameCmp = (a.frameStart ?? maxFrame).compareTo(
            b.frameStart ?? maxFrame,
          );
          if (frameCmp != 0) return frameCmp;
          return b.priority.compareTo(a.priority);
        });
      case AdviceSortOption.priority:
        sorted.sort((a, b) {
          final prioCmp = b.priority.compareTo(a.priority);
          if (prioCmp != 0) return prioCmp;
          return (a.frameStart ?? maxFrame).compareTo(b.frameStart ?? maxFrame);
        });
      case AdviceSortOption.category:
        sorted.sort((a, b) {
          final catA = _localizedCategory(context, a.category).toLowerCase();
          final catB = _localizedCategory(context, b.category).toLowerCase();
          final catCmp = catA.compareTo(catB);
          if (catCmp != 0) return catCmp;
          return b.priority.compareTo(a.priority);
        });
    }
    return sorted;
  }

  Duration _frameToDuration(int frame) {
    if (widget.analysisResult != null) {
      return widget.analysisResult!.getTimestampForFrame(frame);
    }
    final safeFrame = frame < 0 ? 0 : frame;
    return Duration(milliseconds: ((safeFrame / 30.0) * 1000).round());
  }

  String _formatTimecode(Duration d) {
    final totalSeconds = d.inSeconds < 0 ? 0 : d.inSeconds;
    final minutes = totalSeconds ~/ 60;
    final seconds = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  String _sortOptionLabel(BuildContext context, AdviceSortOption option) {
    switch (option) {
      case AdviceSortOption.chronological:
        return context.tr('analysis.sortChronological');
      case AdviceSortOption.priority:
        return context.tr('analysis.sortPriority');
      case AdviceSortOption.category:
        return context.tr('analysis.sortCategory');
    }
  }

  IconData _sortOptionIcon(AdviceSortOption option) {
    switch (option) {
      case AdviceSortOption.chronological:
        return FLucideIcons.clock;
      case AdviceSortOption.priority:
        return FLucideIcons.flag;
      case AdviceSortOption.category:
        return FLucideIcons.tag;
    }
  }

  String _localizedCategory(BuildContext context, String category) {
    switch (category.trim().toLowerCase()) {
      case 'technique':
        return context.tr('analysis.categoryTechnique');
      case 'strength':
      case 'force':
        return context.tr('analysis.categoryStrength');
      case 'flexibility':
      case 'souplesse':
        return context.tr('analysis.categoryFlexibility');
      case 'endurance':
        return context.tr('analysis.categoryEndurance');
      case 'mental':
        return context.tr('analysis.categoryMental');
      default:
        final trimmed = category.trim();
        if (trimmed.isEmpty) return trimmed;
        return '${trimmed[0].toUpperCase()}${trimmed.substring(1)}';
    }
  }

  String _priorityLabel(BuildContext context, int priority) {
    if (priority >= 5) return context.tr('analysis.priorityVeryHigh');
    if (priority == 4) return context.tr('analysis.priorityHigh');
    if (priority == 3) return context.tr('analysis.priorityMedium');
    if (priority == 2) return context.tr('analysis.priorityLow');
    return context.tr('analysis.priorityVeryLow');
  }

  Color _priorityColor(BuildContext context, int priority) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    if (priority >= 5) {
      return isDark ? const Color(0xFFF87171) : const Color(0xFFDC2626); // Red
    }
    if (priority == 4) {
      return isDark
          ? const Color(0xFFFB923C)
          : const Color(0xFFEA580C); // Orange
    }
    if (priority == 3) {
      return isDark
          ? const Color(0xFFFACC15)
          : const Color(0xFFCA8A04); // Amber
    }
    if (priority == 2) {
      return isDark ? const Color(0xFFA3E635) : const Color(0xFF65A30D); // Lime
    }
    return isDark ? const Color(0xFF4ADE80) : const Color(0xFF16A34A); // Green
  }

  List<String> _resolveBodyZones(BuildContext context, List<String> rawZones) {
    final seen = <String>{};
    final resolved = <String>[];

    for (final raw in rawZones) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;

      final label =
          context.trByPrefix('bodyZone.', trimmed) ??
          _formatUnknownZone(trimmed);

      final dedupKey = removeDiacritics(label).toLowerCase();
      if (seen.add(dedupKey)) {
        resolved.add(label);
      }
    }

    return resolved;
  }

  String _formatUnknownZone(String raw) {
    final cleaned = raw.replaceAll('_', ' ').trim();
    if (cleaned.isEmpty) return cleaned;
    return '${cleaned[0].toUpperCase()}${cleaned.substring(1)}';
  }

  @override
  Widget build(BuildContext context) {
    final advice = widget.advice;
    if (advice == null || advice.items.isEmpty) {
      return _buildUnavailableState(context);
    }

    final sortedItems = _sortedItems(context, advice.items);
    final countLabel = advice.items.length == 1
        ? context.tr('analysis.adviceCountSingle')
        : context.tr('analysis.adviceCount', {
            'count': '${advice.items.length}',
          });

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Coach Summary Card
          FCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: context.theme.colors.primary.withValues(
                            alpha: 0.12,
                          ),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(
                          FLucideIcons.sparkles,
                          size: 20,
                          color: context.theme.colors.primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          context.tr('analysis.summaryTitle'),
                          style: context.theme.typography.body.md.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      FBadge(
                        variant: FBadgeVariant.secondary,
                        child: Text(countLabel),
                      ),
                    ],
                  ),
                  if (advice.summary.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      advice.summary,
                      style: context.theme.typography.body.sm.copyWith(
                        color: context.theme.colors.foreground,
                        height: 1.45,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ).animate().fadeIn(duration: 250.ms).slideY(begin: 0.05),

          const SizedBox(height: 14),

          // Sort bar
          Row(
            children: [
              Text(
                context.tr('analysis.sortBy'),
                style: context.theme.typography.body.xs.copyWith(
                  color: context.theme.colors.mutedForeground,
                  fontWeight: FontWeight.w500,
                ),
              ),
              const Spacer(),
              FPopoverMenu.tiles(
                menuAnchor: Alignment.topRight,
                childAnchor: Alignment.bottomRight,
                menuBuilder: (context, controller, _) => [
                  FTileGroup(
                    children: [
                      for (final option in AdviceSortOption.values)
                        FTile(
                          prefix: Icon(_sortOptionIcon(option), size: 16),
                          title: Text(_sortOptionLabel(context, option)),
                          suffix: _sortOption == option
                              ? Icon(
                                  FLucideIcons.check,
                                  size: 16,
                                  color: context.theme.colors.primary,
                                )
                              : null,
                          onPress: () {
                            setState(() => _sortOption = option);
                            controller.hide();
                          },
                        ),
                    ],
                  ),
                ],
                builder: (context, controller, child) => FButton(
                  variant: FButtonVariant.outline,
                  size: FButtonSizeVariant.sm,
                  prefix: const Icon(FLucideIcons.arrowUpDown, size: 14),
                  suffix: const Icon(FLucideIcons.chevronDown, size: 14),
                  onPress: controller.toggle,
                  child: Text(_sortOptionLabel(context, _sortOption)),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // Advice Items List
          for (int i = 0; i < sortedItems.length; i++) ...[
            _buildAdviceCard(context, sortedItems[i], i),
            if (i < sortedItems.length - 1) const SizedBox(height: 12),
          ],
        ],
      ),
    );
  }

  Widget _buildAdviceCard(BuildContext context, AdviceItem item, int index) {
    final resolvedZones = _resolveBodyZones(context, item.bodyZones);
    final timecodeChip = _buildTimecodeChip(context, item);

    return FCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          _buildCategoryBadge(context, item.category),
                          _buildPriorityBadge(context, item.priority),
                        ],
                      ),
                    ),
                    if (timecodeChip != null) ...[
                      const SizedBox(width: 8),
                      timecodeChip,
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  item.title,
                  style: context.theme.typography.body.md.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  item.description,
                  style: context.theme.typography.body.sm.copyWith(
                    color: context.theme.colors.mutedForeground,
                    height: 1.45,
                  ),
                ),
                if (resolvedZones.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final zone in resolvedZones)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: context.theme.colors.muted,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            zone,
                            style: context.theme.typography.body.xs.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        )
        .animate()
        .fadeIn(duration: 250.ms, delay: (50 * index).ms)
        .slideY(begin: 0.05);
  }

  Widget? _buildTimecodeChip(BuildContext context, AdviceItem item) {
    if (item.frameStart == null) return null;

    final startDuration = _frameToDuration(item.frameStart!);
    final startLabel = _formatTimecode(startDuration);
    final String label;
    if (item.frameEnd != null && item.frameEnd! > item.frameStart!) {
      final endLabel = _formatTimecode(_frameToDuration(item.frameEnd!));
      label = startLabel == endLabel ? startLabel : '$startLabel - $endLabel';
    } else {
      label = startLabel;
    }

    final primary = context.theme.colors.primary;
    return GestureDetector(
      onTap: widget.onTimecodeTap != null
          ? () => widget.onTimecodeTap!(startDuration)
          : null,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: primary.withValues(alpha: 0.12),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: primary.withValues(alpha: 0.3)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(FLucideIcons.play, size: 11, color: primary),
            const SizedBox(width: 4),
            Text(
              label,
              style: context.theme.typography.body.xs.copyWith(
                color: primary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryBadge(BuildContext context, String category) {
    return FBadge(
      variant: FBadgeVariant.secondary,
      child: Text(_localizedCategory(context, category)),
    );
  }

  Widget _buildPriorityBadge(BuildContext context, int priority) {
    final color = _priorityColor(context, priority);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        _priorityLabel(context, priority),
        style: context.theme.typography.body.xs.copyWith(
          color: color,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _buildUnavailableState(BuildContext context) {
    final accentColor = context.theme.colors.destructive;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 32),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: accentColor.withValues(alpha: 0.1),
                shape: BoxShape.circle,
              ),
              child: Icon(
                FLucideIcons.alertTriangle,
                size: 48,
                color: accentColor,
              ),
            ),
            const SizedBox(height: 20),
            Text(
              context.tr('analysis.adviceUnavailable'),
              textAlign: TextAlign.center,
              style: context.theme.typography.body.lg.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 10),
            Text(
              context.tr('analysis.adviceUnavailableDesc'),
              textAlign: TextAlign.center,
              style: context.theme.typography.body.sm.copyWith(
                color: context.theme.colors.mutedForeground,
                height: 1.5,
              ),
            ),
            if (widget.onRetry != null) ...[
              const SizedBox(height: 20),
              FButton(
                onPress: widget.isRetrying ? null : widget.onRetry,
                prefix: widget.isRetrying
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(FLucideIcons.rotateCcw, size: 16),
                child: Text(
                  context.tr(
                    widget.isRetrying
                        ? 'analysis.retryingAdvice'
                        : 'analysis.retryAdvice',
                  ),
                ),
              ),
            ],
            const SizedBox(height: 24),
            FCard(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Row(
                  children: [
                    Icon(
                      FLucideIcons.info,
                      size: 18,
                      color: context.theme.colors.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        context.tr('analysis.adviceBioReadyInfo'),
                        style: context.theme.typography.body.xs.copyWith(
                          color: context.theme.colors.mutedForeground,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ).animate().fadeIn(duration: 300.ms).slideY(begin: 0.05),
      ),
    );
  }
}
