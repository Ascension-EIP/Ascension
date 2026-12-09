// @date 2026-12-07
// @file all_analyses_screen.dart
// @brief Full history screen of previous analyses with sorting (default: date) and status filtering.
// @project Ascension
// @copyright (c) 2026 Ascension
// @status done
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/core/l10n/app_localizations.dart';
import 'package:mobile/features/climb_session/domain/entities/climb_session.dart';
import 'package:mobile/features/climb_session/presentation/controllers/climb_session_controller.dart';
import 'package:mobile/features/climb_session/presentation/widgets/analysis_summary_card.dart';
import 'package:mobile/features/climb_session/presentation/widgets/history_action_sheets.dart';
import 'package:mobile/routing/routes.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// Available sorting modes for previous climbing analyses.
enum AnalysisSortOption { dateDesc, dateAsc, status, type }

enum _AnalysisStatusFilter { all, completed, inProgress, failed }

class AllAnalysesScreen extends ConsumerStatefulWidget {
  const AllAnalysesScreen({super.key});

  @override
  ConsumerState<AllAnalysesScreen> createState() => _AllAnalysesScreenState();
}

class _AllAnalysesScreenState extends ConsumerState<AllAnalysesScreen> {
  AnalysisSortOption _sortOption = AnalysisSortOption.dateDesc;
  _AnalysisStatusFilter _statusFilter = _AnalysisStatusFilter.all;

  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(climbSessionControllerProvider.notifier).refreshSilently(),
    );
  }

  int _statusRank(AnalysisStatus status) {
    switch (status) {
      case AnalysisStatus.inProgress:
        return 0;
      case AnalysisStatus.completed:
        return 1;
      case AnalysisStatus.failed:
        return 2;
    }
  }

  List<ClimbAnalysisSummary> _filterAndSort(
    BuildContext context,
    List<ClimbAnalysisSummary> analyses,
  ) {
    final filtered = analyses.where((a) {
      switch (_statusFilter) {
        case _AnalysisStatusFilter.all:
          return true;
        case _AnalysisStatusFilter.completed:
          return a.status == AnalysisStatus.completed;
        case _AnalysisStatusFilter.inProgress:
          return a.status == AnalysisStatus.inProgress;
        case _AnalysisStatusFilter.failed:
          return a.status == AnalysisStatus.failed;
      }
    }).toList();

    switch (_sortOption) {
      case AnalysisSortOption.dateDesc:
        filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
      case AnalysisSortOption.dateAsc:
        filtered.sort((a, b) => a.createdAt.compareTo(b.createdAt));
      case AnalysisSortOption.status:
        filtered.sort((a, b) {
          final cmp = _statusRank(a.status).compareTo(_statusRank(b.status));
          return cmp != 0 ? cmp : b.createdAt.compareTo(a.createdAt);
        });
      case AnalysisSortOption.type:
        filtered.sort((a, b) {
          final titleA = context.tr(a.title).toLowerCase();
          final titleB = context.tr(b.title).toLowerCase();
          final cmp = titleA.compareTo(titleB);
          return cmp != 0 ? cmp : b.createdAt.compareTo(a.createdAt);
        });
    }

    return filtered;
  }

  String _sortLabel(BuildContext context, AnalysisSortOption option) {
    switch (option) {
      case AnalysisSortOption.dateDesc:
        return context.tr('sessions.sortOrder.newest');
      case AnalysisSortOption.dateAsc:
        return context.tr('sessions.sortOrder.oldest');
      case AnalysisSortOption.status:
        return context.tr('sessions.sortOrder.status');
      case AnalysisSortOption.type:
        return context.tr('sessions.sortOrder.type');
    }
  }

  IconData _sortIcon(AnalysisSortOption option) {
    switch (option) {
      case AnalysisSortOption.dateDesc:
      case AnalysisSortOption.dateAsc:
        return FLucideIcons.calendar;
      case AnalysisSortOption.status:
        return FLucideIcons.activity;
      case AnalysisSortOption.type:
        return FLucideIcons.tag;
    }
  }

  String _filterLabel(BuildContext context, _AnalysisStatusFilter filter) {
    switch (filter) {
      case _AnalysisStatusFilter.all:
        return context.tr('sessions.statusFilter.all');
      case _AnalysisStatusFilter.completed:
        return context.tr('sessions.status.completed');
      case _AnalysisStatusFilter.inProgress:
        return context.tr('sessions.status.inProgress');
      case _AnalysisStatusFilter.failed:
        return context.tr('sessions.status.failed');
    }
  }

  IconData _filterIcon(_AnalysisStatusFilter filter) {
    switch (filter) {
      case _AnalysisStatusFilter.all:
        return FLucideIcons.layers;
      case _AnalysisStatusFilter.completed:
        return FLucideIcons.checkCircle2;
      case _AnalysisStatusFilter.inProgress:
        return FLucideIcons.loader2;
      case _AnalysisStatusFilter.failed:
        return FLucideIcons.alertTriangle;
    }
  }

  Future<void> _openAnalysis(ClimbAnalysisSummary analysis) async {
    await context.pushNamed(
      AppRoute.analysisDetail.name,
      pathParameters: {'id': analysis.id},
      extra: analysis,
    );
    if (mounted) {
      unawaited(
        ref.read(climbSessionControllerProvider.notifier).refreshSilently(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(climbSessionControllerProvider);
    final analyses = _filterAndSort(context, state.previousAnalyses);

    return FScaffold(
      header: FHeader.nested(
        title: Text(context.tr('sessions.allAnalysesTitle')),
        prefixes: [FHeaderAction.back(onPress: () => context.pop())],
      ),
      child: SafeArea(
        top: false,
        child: RefreshIndicator(
          onRefresh: () => ref
              .read(climbSessionControllerProvider.notifier)
              .loadSessions(silent: true),
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 540),
                child: Skeletonizer(
                  enabled: state.isLoading,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Status filter & sort controls
                      Skeleton.ignore(
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            FPopoverMenu.tiles(
                              menuAnchor: Alignment.topLeft,
                              childAnchor: Alignment.bottomLeft,
                              menuBuilder: (context, controller, _) => [
                                FTileGroup(
                                  children: [
                                    for (final filter
                                        in _AnalysisStatusFilter.values)
                                      FTile(
                                        prefix: Icon(
                                          _filterIcon(filter),
                                          size: 16,
                                        ),
                                        title: Text(
                                          _filterLabel(context, filter),
                                        ),
                                        suffix: _statusFilter == filter
                                            ? Icon(
                                                FLucideIcons.check,
                                                size: 16,
                                                color: context
                                                    .theme
                                                    .colors
                                                    .primary,
                                              )
                                            : null,
                                        onPress: () {
                                          setState(
                                            () => _statusFilter = filter,
                                          );
                                          controller.hide();
                                        },
                                      ),
                                  ],
                                ),
                              ],
                              builder: (context, controller, _) => FButton(
                                variant: FButtonVariant.outline,
                                size: FButtonSizeVariant.sm,
                                prefix: const Icon(
                                  FLucideIcons.filter,
                                  size: 14,
                                ),
                                suffix: const Icon(
                                  FLucideIcons.chevronDown,
                                  size: 14,
                                ),
                                onPress: controller.toggle,
                                child: Text(
                                  _filterLabel(context, _statusFilter),
                                ),
                              ),
                            ),

                            FPopoverMenu.tiles(
                              menuAnchor: Alignment.topRight,
                              childAnchor: Alignment.bottomRight,
                              menuBuilder: (context, controller, _) => [
                                FTileGroup(
                                  children: [
                                    for (final option
                                        in AnalysisSortOption.values)
                                      FTile(
                                        prefix: Icon(
                                          _sortIcon(option),
                                          size: 16,
                                        ),
                                        title: Text(
                                          _sortLabel(context, option),
                                        ),
                                        suffix: _sortOption == option
                                            ? Icon(
                                                FLucideIcons.check,
                                                size: 16,
                                                color: context
                                                    .theme
                                                    .colors
                                                    .primary,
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
                              builder: (context, controller, _) => FButton(
                                variant: FButtonVariant.outline,
                                size: FButtonSizeVariant.sm,
                                prefix: const Icon(
                                  FLucideIcons.arrowUpDown,
                                  size: 14,
                                ),
                                suffix: const Icon(
                                  FLucideIcons.chevronDown,
                                  size: 14,
                                ),
                                onPress: controller.toggle,
                                child: Text(_sortLabel(context, _sortOption)),
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      if (analyses.isEmpty)
                        FCard(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 28,
                            ),
                            child: Center(
                              child: Text(
                                state.previousAnalyses.isEmpty
                                    ? context.tr('sessions.noPreviousAnalyses')
                                    : context.tr('sessions.noMatchingAnalyses'),
                                style: context.theme.typography.body.sm
                                    .copyWith(
                                      color:
                                          context.theme.colors.mutedForeground,
                                    ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                        )
                      else
                        Column(
                          children: [
                            for (int i = 0; i < analyses.length; i++) ...[
                              AnalysisSummaryCard(
                                    analysis: analyses[i],
                                    onTap: () =>
                                        unawaited(_openAnalysis(analyses[i])),
                                    onLongPress: () => unawaited(
                                      showAnalysisActionsSheet(
                                        context: context,
                                        ref: ref,
                                        analysis: analyses[i],
                                      ),
                                    ),
                                  )
                                  .animate()
                                  .fadeIn(
                                    duration: 250.ms,
                                    delay: (30 * i.clamp(0, 10)).ms,
                                    curve: Curves.easeOut,
                                  )
                                  .slideY(begin: 0.03, end: 0),
                              if (i < analyses.length - 1)
                                const SizedBox(height: 10),
                            ],
                          ],
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
