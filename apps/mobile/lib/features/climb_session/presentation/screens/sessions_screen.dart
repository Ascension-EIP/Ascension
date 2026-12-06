// @date 2026-11-13
// @file sessions_screen.dart
// @brief Main sessions screen with active session banner, history, and analysis entry.
// @project Ascension
// @author Nicolas TORO <nicolas.toro@epitech.eu>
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
import 'package:mobile/features/climb_session/presentation/widgets/no_session_dialog.dart';
import 'package:mobile/features/climb_session/presentation/widgets/session_summary_card.dart';
import 'package:mobile/routing/routes.dart';
import 'package:skeletonizer/skeletonizer.dart';

enum _SessionFilter { all, friends, public, private }

class SessionsScreen extends ConsumerStatefulWidget {
  const SessionsScreen({super.key});

  @override
  ConsumerState<SessionsScreen> createState() => _SessionsScreenState();
}

class _SessionsScreenState extends ConsumerState<SessionsScreen> {
  static const int _previewThreshold = 3;
  static const int _previewLimit = 2;

  _SessionFilter _selectedFilter = _SessionFilter.all;

  void _triggerSilentRefresh() {
    if (!mounted) return;
    unawaited(
      ref.read(climbSessionControllerProvider.notifier).refreshSilently(),
    );
  }

  Future<void> _pushAndRefresh(
    String routeName, {
    Map<String, String> pathParameters = const {},
    Object? extra,
  }) async {
    await context.pushNamed(
      routeName,
      pathParameters: pathParameters,
      extra: extra,
    );
    _triggerSilentRefresh();
  }

  Future<void> _handleStartAnalysis() async {
    final state = ref.read(climbSessionControllerProvider);
    if (state.hasActiveSession) {
      await _pushAndRefresh(AppRoute.analysisSelection.name);
      return;
    }

    final wantCreateSession = await showNoSessionDialog(context);
    if (!mounted) return;

    if (wantCreateSession == true) {
      await _pushAndRefresh(AppRoute.newSession.name);
    } else if (wantCreateSession == false) {
      await _pushAndRefresh(AppRoute.analysisSelection.name);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(climbSessionControllerProvider);
    final hasActive = state.hasActiveSession;
    final activeSession = state.activeSession;

    final filteredSessions = state.previousSessions.where((s) {
      switch (_selectedFilter) {
        case _SessionFilter.all:
          return true;
        case _SessionFilter.friends:
          return s.visibility == ClimbSessionVisibility.friends;
        case _SessionFilter.public:
          return s.visibility == ClimbSessionVisibility.public;
        case _SessionFilter.private:
          return s.visibility == ClimbSessionVisibility.private;
      }
    }).toList()..sort((a, b) => b.startedAt.compareTo(a.startedAt));

    final showAllSessionsButton = filteredSessions.length >= _previewThreshold;
    final visibleSessions = showAllSessionsButton
        ? filteredSessions.take(_previewLimit).toList()
        : filteredSessions;

    final sortedAnalyses = List<ClimbAnalysisSummary>.from(
      state.previousAnalyses,
    )..sort((a, b) => b.createdAt.compareTo(a.createdAt));

    final showAllAnalysesButton = sortedAnalyses.length >= _previewThreshold;
    final visibleAnalyses = showAllAnalysesButton
        ? sortedAnalyses.take(_previewLimit).toList()
        : sortedAnalyses;

    return FScaffold(
      header: FHeader(title: Text(context.tr('sessions.title'))),
      child: RefreshIndicator(
        onRefresh: () => ref
            .read(climbSessionControllerProvider.notifier)
            .loadSessions(silent: true),
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540),
            child: Skeletonizer(
              enabled: state.isLoading,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Main Action: Start new session OR Resume active session
                  if (hasActive && activeSession != null)
                    _ActiveSessionCard(
                      session: activeSession,
                      formattedDuration: state.formattedActiveDuration,
                      onPress: () => unawaited(
                        _pushAndRefresh(AppRoute.activeSession.name),
                      ),
                    ).animate().fadeIn(duration: 250.ms).slideY(begin: 0.04)
                  else
                    FButton(
                      onPress: () =>
                          unawaited(_pushAndRefresh(AppRoute.newSession.name)),
                      prefix: const Padding(
                        padding: EdgeInsets.only(right: 8),
                        child: Icon(FLucideIcons.play, size: 16),
                      ),
                      child: Text(context.tr('sessions.startNew')),
                    ).animate().fadeIn(duration: 250.ms).slideY(begin: 0.04),

                  const SizedBox(height: 28),

                  // Section 1: Sessions précédentes with visibility filter
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Text(
                        context.tr('sessions.previous'),
                        style: context.theme.typography.body.md.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Skeleton.ignore(
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              context.tr('sessions.sortBy'),
                              style: context.theme.typography.body.xs.copyWith(
                                color: context.theme.colors.mutedForeground,
                              ),
                            ),
                            const SizedBox(width: 6),
                            PopupMenuButton<_SessionFilter>(
                              initialValue: _selectedFilter,
                              onSelected: (filter) =>
                                  setState(() => _selectedFilter = filter),
                              color: context.theme.colors.background,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(10),
                                side: BorderSide(
                                  color: context.theme.colors.border,
                                ),
                              ),
                              itemBuilder: (context) => [
                                PopupMenuItem(
                                  value: _SessionFilter.all,
                                  child: Text(
                                    context.tr('sessions.sort.all'),
                                    style: context.theme.typography.body.sm
                                        .copyWith(
                                          fontWeight:
                                              _selectedFilter ==
                                                  _SessionFilter.all
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                        ),
                                  ),
                                ),
                                PopupMenuItem(
                                  value: _SessionFilter.friends,
                                  child: Text(
                                    context.tr('sessions.sort.friends'),
                                    style: context.theme.typography.body.sm
                                        .copyWith(
                                          fontWeight:
                                              _selectedFilter ==
                                                  _SessionFilter.friends
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                        ),
                                  ),
                                ),
                                PopupMenuItem(
                                  value: _SessionFilter.public,
                                  child: Text(
                                    context.tr('sessions.sort.public'),
                                    style: context.theme.typography.body.sm
                                        .copyWith(
                                          fontWeight:
                                              _selectedFilter ==
                                                  _SessionFilter.public
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                        ),
                                  ),
                                ),
                                PopupMenuItem(
                                  value: _SessionFilter.private,
                                  child: Text(
                                    context.tr('sessions.sort.private'),
                                    style: context.theme.typography.body.sm
                                        .copyWith(
                                          fontWeight:
                                              _selectedFilter ==
                                                  _SessionFilter.private
                                              ? FontWeight.bold
                                              : FontWeight.normal,
                                        ),
                                  ),
                                ),
                              ],
                              child: _FilterChip(
                                label: _filterLabel(context, _selectedFilter),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),

                  const SizedBox(height: 12),

                  if (visibleSessions.isEmpty)
                    FCard(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 24,
                        ),
                        child: Center(
                          child: Text(
                            context.tr('sessions.empty'),
                            style: context.theme.typography.body.sm.copyWith(
                              color: context.theme.colors.mutedForeground,
                            ),
                          ),
                        ),
                      ),
                    )
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (int i = 0; i < visibleSessions.length; i++) ...[
                          SessionSummaryCard(
                                session: visibleSessions[i],
                                onTap: () => unawaited(
                                  _pushAndRefresh(
                                    AppRoute.sessionDetail.name,
                                    pathParameters: {
                                      'id': visibleSessions[i].id,
                                    },
                                    extra: visibleSessions[i],
                                  ),
                                ),
                              )
                              .animate()
                              .fadeIn(
                                duration: 250.ms,
                                delay: (30 * i).ms,
                                curve: Curves.easeOut,
                              )
                              .slideY(begin: 0.03, end: 0),
                          if (i < visibleSessions.length - 1)
                            const SizedBox(height: 10),
                        ],
                        if (showAllSessionsButton) ...[
                          const SizedBox(height: 12),
                          FButton(
                            variant: FButtonVariant.outline,
                            size: FButtonSizeVariant.sm,
                            onPress: () => unawaited(
                              _pushAndRefresh(AppRoute.allSessions.name),
                            ),
                            suffix: const Icon(
                              FLucideIcons.arrowRight,
                              size: 15,
                            ),
                            child: Text(context.tr('sessions.seeAllSessions')),
                          ),
                        ],
                      ],
                    ),

                  const SizedBox(height: 28),
                  const Divider(),
                  const SizedBox(height: 20),

                  // Section 2: Démarrer une analyse Button
                  FButton(
                    variant: FButtonVariant.outline,
                    onPress: _handleStartAnalysis,
                    prefix: const Padding(
                      padding: EdgeInsets.only(right: 8),
                      child: Icon(FLucideIcons.scan, size: 16),
                    ),
                    child: Text(context.tr('sessions.startAnalysisButton')),
                  ),

                  const SizedBox(height: 24),

                  // Section 2.b: Analyses précédentes
                  Text(
                    context.tr('sessions.previousAnalysesTitle'),
                    style: context.theme.typography.body.md.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),

                  const SizedBox(height: 12),

                  if (visibleAnalyses.isEmpty)
                    FCard(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 20,
                        ),
                        child: Center(
                          child: Text(
                            context.tr('sessions.noPreviousAnalyses'),
                            style: context.theme.typography.body.sm.copyWith(
                              color: context.theme.colors.mutedForeground,
                            ),
                          ),
                        ),
                      ),
                    )
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (int i = 0; i < visibleAnalyses.length; i++) ...[
                          AnalysisSummaryCard(
                                analysis: visibleAnalyses[i],
                                onTap: () => unawaited(
                                  _pushAndRefresh(
                                    AppRoute.analysisDetail.name,
                                    pathParameters: {
                                      'id': visibleAnalyses[i].id,
                                    },
                                    extra: visibleAnalyses[i],
                                  ),
                                ),
                              )
                              .animate()
                              .fadeIn(
                                duration: 250.ms,
                                delay: (30 * i).ms,
                                curve: Curves.easeOut,
                              )
                              .slideY(begin: 0.03, end: 0),
                          if (i < visibleAnalyses.length - 1)
                            const SizedBox(height: 10),
                        ],
                        if (showAllAnalysesButton) ...[
                          const SizedBox(height: 12),
                          FButton(
                            variant: FButtonVariant.outline,
                            size: FButtonSizeVariant.sm,
                            onPress: () => unawaited(
                              _pushAndRefresh(AppRoute.allAnalyses.name),
                            ),
                            suffix: const Icon(
                              FLucideIcons.arrowRight,
                              size: 15,
                            ),
                            child: Text(context.tr('sessions.seeAllAnalyses')),
                          ),
                        ],
                      ],
                    ),

                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String _filterLabel(BuildContext context, _SessionFilter filter) {
    switch (filter) {
      case _SessionFilter.all:
        return context.tr('sessions.sort.all');
      case _SessionFilter.friends:
        return context.tr('sessions.sort.friends');
      case _SessionFilter.public:
        return context.tr('sessions.sort.public');
      case _SessionFilter.private:
        return context.tr('sessions.sort.private');
    }
  }
}

class _ActiveSessionCard extends StatelessWidget {
  const _ActiveSessionCard({
    required this.session,
    required this.formattedDuration,
    required this.onPress,
  });

  final ClimbSession session;
  final String formattedDuration;
  final VoidCallback onPress;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onPress,
      child: FCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: context.theme.colors.primary,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        context.tr('sessions.resume'),
                        style: context.theme.typography.body.xs.copyWith(
                          fontWeight: FontWeight.bold,
                          color: context.theme.colors.primary,
                        ),
                      ),
                    ],
                  ),
                  Icon(
                    FLucideIcons.chevronRight,
                    size: 16,
                    color: context.theme.colors.mutedForeground,
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                context.tr(session.name),
                style: context.theme.typography.body.md.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${session.analyses.length} ${session.analyses.length > 1 ? context.tr('sessions.analysesPlural') : context.tr('sessions.analysisSingular')}',
                    style: context.theme.typography.body.xs.copyWith(
                      color: context.theme.colors.mutedForeground,
                    ),
                  ),
                  FBadge(
                    variant: FBadgeVariant.primary,
                    child: Text(
                      '${context.tr('sessions.since')} $formattedDuration',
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

class _FilterChip extends StatelessWidget {
  const _FilterChip({required this.label});

  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: context.theme.colors.muted,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            label,
            style: context.theme.typography.body.xs.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 4),
          const Icon(FLucideIcons.chevronDown, size: 14),
        ],
      ),
    );
  }
}
