// @date 2026-12-07
// @file all_sessions_screen.dart
// @brief Full history screen of previous climbing sessions with sorting (default: date) and visibility filtering.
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
import 'package:mobile/features/climb_session/presentation/widgets/history_action_sheets.dart';
import 'package:mobile/features/climb_session/presentation/widgets/session_summary_card.dart';
import 'package:mobile/routing/routes.dart';
import 'package:skeletonizer/skeletonizer.dart';

/// Available sorting modes for previous climbing sessions.
enum SessionSortOption {
  dateDesc,
  dateAsc,
  durationDesc,
  analysesCountDesc,
  nameAsc,
}

enum _SessionVisibilityFilter { all, friends, public, private }

class AllSessionsScreen extends ConsumerStatefulWidget {
  const AllSessionsScreen({super.key});

  @override
  ConsumerState<AllSessionsScreen> createState() => _AllSessionsScreenState();
}

class _AllSessionsScreenState extends ConsumerState<AllSessionsScreen> {
  SessionSortOption _sortOption = SessionSortOption.dateDesc;
  _SessionVisibilityFilter _visibilityFilter = _SessionVisibilityFilter.all;

  @override
  void initState() {
    super.initState();
    Future.microtask(
      () => ref.read(climbSessionControllerProvider.notifier).refreshSilently(),
    );
  }

  List<ClimbSession> _filterAndSort(
    BuildContext context,
    List<ClimbSession> sessions,
  ) {
    final filtered = sessions.where((s) {
      switch (_visibilityFilter) {
        case _SessionVisibilityFilter.all:
          return true;
        case _SessionVisibilityFilter.friends:
          return s.visibility == ClimbSessionVisibility.friends;
        case _SessionVisibilityFilter.public:
          return s.visibility == ClimbSessionVisibility.public;
        case _SessionVisibilityFilter.private:
          return s.visibility == ClimbSessionVisibility.private;
      }
    }).toList();

    switch (_sortOption) {
      case SessionSortOption.dateDesc:
        filtered.sort((a, b) => b.startedAt.compareTo(a.startedAt));
      case SessionSortOption.dateAsc:
        filtered.sort((a, b) => a.startedAt.compareTo(b.startedAt));
      case SessionSortOption.durationDesc:
        filtered.sort((a, b) {
          final cmp = b.duration.compareTo(a.duration);
          return cmp != 0 ? cmp : b.startedAt.compareTo(a.startedAt);
        });
      case SessionSortOption.analysesCountDesc:
        filtered.sort((a, b) {
          final cmp = b.analyses.length.compareTo(a.analyses.length);
          return cmp != 0 ? cmp : b.startedAt.compareTo(a.startedAt);
        });
      case SessionSortOption.nameAsc:
        filtered.sort((a, b) {
          final nameA = context.tr(a.name).toLowerCase();
          final nameB = context.tr(b.name).toLowerCase();
          final cmp = nameA.compareTo(nameB);
          return cmp != 0 ? cmp : b.startedAt.compareTo(a.startedAt);
        });
    }

    return filtered;
  }

  String _sortLabel(BuildContext context, SessionSortOption option) {
    switch (option) {
      case SessionSortOption.dateDesc:
        return context.tr('sessions.sortOrder.newest');
      case SessionSortOption.dateAsc:
        return context.tr('sessions.sortOrder.oldest');
      case SessionSortOption.durationDesc:
        return context.tr('sessions.sortOrder.duration');
      case SessionSortOption.analysesCountDesc:
        return context.tr('sessions.sortOrder.analysesCount');
      case SessionSortOption.nameAsc:
        return context.tr('sessions.sortOrder.name');
    }
  }

  IconData _sortIcon(SessionSortOption option) {
    switch (option) {
      case SessionSortOption.dateDesc:
      case SessionSortOption.dateAsc:
        return FLucideIcons.calendar;
      case SessionSortOption.durationDesc:
        return FLucideIcons.clock;
      case SessionSortOption.analysesCountDesc:
        return FLucideIcons.scan;
      case SessionSortOption.nameAsc:
        return FLucideIcons.type;
    }
  }

  String _filterLabel(BuildContext context, _SessionVisibilityFilter filter) {
    switch (filter) {
      case _SessionVisibilityFilter.all:
        return context.tr('sessions.sort.all');
      case _SessionVisibilityFilter.friends:
        return context.tr('sessions.sort.friends');
      case _SessionVisibilityFilter.public:
        return context.tr('sessions.sort.public');
      case _SessionVisibilityFilter.private:
        return context.tr('sessions.sort.private');
    }
  }

  IconData _filterIcon(_SessionVisibilityFilter filter) {
    switch (filter) {
      case _SessionVisibilityFilter.all:
        return FLucideIcons.layers;
      case _SessionVisibilityFilter.public:
        return FLucideIcons.globe;
      case _SessionVisibilityFilter.friends:
        return FLucideIcons.users;
      case _SessionVisibilityFilter.private:
        return FLucideIcons.lock;
    }
  }

  Future<void> _openSession(ClimbSession session) async {
    await context.pushNamed(
      AppRoute.sessionDetail.name,
      pathParameters: {'id': session.id},
      extra: session,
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
    final sessions = _filterAndSort(context, state.previousSessions);

    return FScaffold(
      header: FHeader.nested(
        title: Text(context.tr('sessions.allSessionsTitle')),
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
                      // Sort & visibility filter controls
                      Skeleton.ignore(
                        child: Wrap(
                          alignment: WrapAlignment.spaceBetween,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            // Visibility filter menu
                            FPopoverMenu.tiles(
                              menuAnchor: Alignment.topLeft,
                              childAnchor: Alignment.bottomLeft,
                              menuBuilder: (context, controller, _) => [
                                FTileGroup(
                                  children: [
                                    for (final filter
                                        in _SessionVisibilityFilter.values)
                                      FTile(
                                        prefix: Icon(
                                          _filterIcon(filter),
                                          size: 16,
                                        ),
                                        title: Text(
                                          _filterLabel(context, filter),
                                        ),
                                        suffix: _visibilityFilter == filter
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
                                            () => _visibilityFilter = filter,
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
                                  _filterLabel(context, _visibilityFilter),
                                ),
                              ),
                            ),

                            // Sort menu
                            FPopoverMenu.tiles(
                              menuAnchor: Alignment.topRight,
                              childAnchor: Alignment.bottomRight,
                              menuBuilder: (context, controller, _) => [
                                FTileGroup(
                                  children: [
                                    for (final option
                                        in SessionSortOption.values)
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

                      if (sessions.isEmpty)
                        FCard(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 16,
                              vertical: 28,
                            ),
                            child: Center(
                              child: Text(
                                state.previousSessions.isEmpty
                                    ? context.tr('sessions.empty')
                                    : context.tr('sessions.noMatchingSessions'),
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
                            for (int i = 0; i < sessions.length; i++) ...[
                              SessionSummaryCard(
                                    session: sessions[i],
                                    onTap: () =>
                                        unawaited(_openSession(sessions[i])),
                                    onLongPress: () => unawaited(
                                      showSessionActionsSheet(
                                        context: context,
                                        ref: ref,
                                        session: sessions[i],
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
                              if (i < sessions.length - 1)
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
