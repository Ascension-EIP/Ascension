// @date 2026-12-07
// @file session_detail_screen.dart
// @brief Screen displaying a completed climbing session with its metadata and clickable analyses list.
// @project Ascension
// @copyright (c) 2026 Ascension
// @status done
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:mobile/core/l10n/app_localizations.dart';
import 'package:mobile/core/l10n/locale_provider.dart';
import 'package:mobile/core/utils/result.dart';
import 'package:mobile/features/climb_session/data/repositories/climb_session_repository_impl.dart';
import 'package:mobile/features/climb_session/domain/entities/climb_session.dart';
import 'package:mobile/features/climb_session/presentation/controllers/climb_session_controller.dart';
import 'package:mobile/features/climb_session/presentation/widgets/analysis_summary_card.dart';
import 'package:mobile/features/climb_session/presentation/widgets/history_action_sheets.dart';
import 'package:mobile/routing/routes.dart';
import 'package:skeletonizer/skeletonizer.dart';

class SessionDetailScreen extends ConsumerStatefulWidget {
  const SessionDetailScreen({
    super.key,
    required this.sessionId,
    this.initialSession,
  });

  final String sessionId;
  final ClimbSession? initialSession;

  @override
  ConsumerState<SessionDetailScreen> createState() =>
      _SessionDetailScreenState();
}

class _SessionDetailScreenState extends ConsumerState<SessionDetailScreen> {
  ClimbSession? _session;
  bool _isLoading = true;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _session = widget.initialSession;
    _isLoading = widget.initialSession == null;
    Future.microtask(_loadSessionDetails);
  }

  Future<void> _loadSessionDetails() async {
    final repo = ref.read(climbSessionRepositoryProvider);
    final result = await repo.getSessionDetails(widget.sessionId);
    if (!mounted) return;

    switch (result) {
      case Success(:final data):
        setState(() {
          _session = data;
          _isLoading = false;
          _errorMessage = null;
        });
        ref
            .read(climbSessionControllerProvider.notifier)
            .updateSessionLocally(data);
      case Error(:final failure):
        final l10n = ref.read(appLocalizationsProvider);
        setState(() {
          _isLoading = false;
          if (_session == null) {
            _errorMessage = failure.localizedMessage(l10n);
          }
        });
    }
  }

  String _formatDuration(Duration duration) {
    final safeDuration = duration.isNegative ? Duration.zero : duration;
    final hours = safeDuration.inHours;
    final minutes = safeDuration.inMinutes.remainder(60);
    if (hours > 0) {
      return '${hours}h ${minutes}min';
    }
    return '${minutes}min';
  }

  Future<void> _openAnalysis(ClimbAnalysisSummary analysis) async {
    await context.pushNamed(
      AppRoute.analysisDetail.name,
      pathParameters: {'id': analysis.id},
      extra: analysis,
    );
    if (mounted) {
      unawaited(_loadSessionDetails());
    }
  }

  Future<void> _editSession(ClimbSession session) async {
    final updated = await context.pushNamed<ClimbSession>(
      AppRoute.editSession.name,
      pathParameters: {'id': session.id},
      extra: session,
    );
    if (updated != null && mounted) {
      setState(() => _session = updated);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Merge with latest controller state so metadata edits and analysis updates appear immediately
    final controllerState = ref.watch(climbSessionControllerProvider);
    ClimbSession? session = _session;
    if (session != null) {
      final controllerSession = controllerState.activeSession?.id == session.id
          ? controllerState.activeSession
          : controllerState.previousSessions
                .where((s) => s.id == session!.id)
                .firstOrNull;
      if (controllerSession != null) {
        session = session.copyWith(
          name: controllerSession.name,
          visibility: controllerSession.visibility,
          location: controllerSession.location,
          notes: controllerSession.notes,
        );
      }

      final analysesById = <String, ClimbAnalysisSummary>{
        for (final a in session.analyses) a.id: a,
      };
      for (final a in controllerState.previousAnalyses) {
        if (a.climbingSessionId == session.id) {
          analysesById[a.id] = a;
        }
      }
      final mergedAnalyses = analysesById.values.toList()
        ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
      session = session.copyWith(analyses: mergedAnalyses);
    }

    final currentSession = session;

    return FScaffold(
      header: FHeader.nested(
        title: Text(context.tr('sessions.sessionDetailsTitle')),
        prefixes: [FHeaderAction.back(onPress: () => context.pop())],
        suffixes: [
          if (currentSession != null)
            FHeaderAction(
              icon: const Icon(FLucideIcons.pencil, size: 18),
              onPress: () => unawaited(_editSession(currentSession)),
            ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: _errorMessage != null && session == null
            ? _buildErrorView(context)
            : RefreshIndicator(
                onRefresh: _loadSessionDetails,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 540),
                      child: Skeletonizer(
                        enabled: _isLoading,
                        child: _buildContent(
                          context,
                          session ?? _placeholderSession(),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
      ),
    );
  }

  ClimbSession _placeholderSession() {
    final now = DateTime.now();
    return ClimbSession(
      id: widget.sessionId,
      name: 'Session d\'escalade',
      visibility: ClimbSessionVisibility.private,
      startedAt: now.subtract(const Duration(hours: 1)),
      endedAt: now,
      analyses: [
        ClimbAnalysisSummary(
          id: 'placeholder-1',
          title: 'sessions.analysisPose2dTitle',
          type: AnalysisType.pose2d,
          status: AnalysisStatus.completed,
          createdAt: now,
        ),
      ],
    );
  }

  Widget _buildContent(BuildContext context, ClimbSession session) {
    final locale = Localizations.localeOf(context).toString();
    final dateStr = DateFormat(
      'EEEE d MMMM yyyy, HH:mm',
      locale,
    ).format(session.startedAt.toLocal());
    final capitalizedDate = dateStr.isNotEmpty
        ? dateStr[0].toUpperCase() + dateStr.substring(1)
        : '';
    final analyses = session.analyses;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Top metrics row (Duration + Analyses count)
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: FCard(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 18,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(FLucideIcons.clock, size: 24),
                        const SizedBox(height: 8),
                        Text(
                          context.tr('sessions.sessionDuration'),
                          style: context.theme.typography.body.xs.copyWith(
                            color: context.theme.colors.mutedForeground,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _formatDuration(session.duration),
                          style: context.theme.typography.body.sm.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: FCard(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 18,
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(FLucideIcons.chartColumn, size: 24),
                        const SizedBox(height: 8),
                        Text(
                          context.tr('sessions.sessionAnalyses'),
                          style: context.theme.typography.body.xs.copyWith(
                            color: context.theme.colors.mutedForeground,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${analyses.length} ${analyses.length > 1 ? context.tr('sessions.analysesPlural') : context.tr('sessions.analysisSingular')}',
                          style: context.theme.typography.body.sm.copyWith(
                            fontWeight: FontWeight.bold,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ).animate().fadeIn(duration: 250.ms).slideY(begin: 0.04),

        const SizedBox(height: 20),

        // Session info card (title, date, visibility, location/notes)
        FCard(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.tr(session.name),
                            style: context.theme.typography.body.md.copyWith(
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            capitalizedDate,
                            style: context.theme.typography.body.xs.copyWith(
                              color: context.theme.colors.mutedForeground,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    FBadge(
                      variant: FBadgeVariant.outline,
                      child: Text(
                        context.tr(session.visibility.translationKey),
                      ),
                    ),
                  ],
                ),
                if (session.location != null &&
                    session.location!.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Icon(
                        FLucideIcons.mapPin,
                        size: 14,
                        color: context.theme.colors.mutedForeground,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          session.location!,
                          style: context.theme.typography.body.xs.copyWith(
                            color: context.theme.colors.mutedForeground,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
                if (session.notes != null &&
                    session.notes!.isNotEmpty &&
                    session.notes != session.location) ...[
                  const SizedBox(height: 12),
                  Text(
                    session.notes!,
                    style: context.theme.typography.body.sm.copyWith(
                      color: context.theme.colors.mutedForeground,
                      height: 1.4,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ).animate().fadeIn(duration: 250.ms, delay: 40.ms).slideY(begin: 0.03),

        const SizedBox(height: 24),

        // Analyses list header
        Text(
          context.tr('sessions.sessionAnalyses'),
          style: context.theme.typography.body.md.copyWith(
            fontWeight: FontWeight.bold,
          ),
        ),
        const SizedBox(height: 12),

        if (analyses.isEmpty)
          FCard(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
              child: Column(
                children: [
                  Icon(
                    FLucideIcons.activity,
                    size: 32,
                    color: context.theme.colors.mutedForeground,
                  ),
                  const SizedBox(height: 12),
                  Text(
                    context.tr('sessions.noAnalysesInPastSession'),
                    style: context.theme.typography.body.sm.copyWith(
                      color: context.theme.colors.mutedForeground,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            ),
          ).animate().fadeIn(duration: 250.ms)
        else
          Column(
            children: [
              for (int i = 0; i < analyses.length; i++) ...[
                AnalysisSummaryCard(
                      analysis: analyses[i],
                      timeOnly: true,
                      onTap: () => unawaited(_openAnalysis(analyses[i])),
                      onLongPress: () => unawaited(
                        showAnalysisActionsSheet(
                          context: context,
                          ref: ref,
                          analysis: analyses[i],
                          onDeleted: () {
                            if (mounted && _session != null) {
                              final deletedId = analyses[i].id;
                              setState(() {
                                _session = _session!.copyWith(
                                  analyses: _session!.analyses
                                      .where((a) => a.id != deletedId)
                                      .toList(),
                                );
                              });
                            }
                            unawaited(_loadSessionDetails());
                          },
                        ),
                      ),
                    )
                    .animate()
                    .fadeIn(
                      duration: 250.ms,
                      delay: (40 * i).ms,
                      curve: Curves.easeOut,
                    )
                    .slideY(begin: 0.03, end: 0),
                if (i < analyses.length - 1) const SizedBox(height: 10),
              ],
            ],
          ),
      ],
    );
  }

  Widget _buildErrorView(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: context.theme.colors.destructive.withValues(alpha: 0.12),
                shape: BoxShape.circle,
              ),
              child: Icon(
                FLucideIcons.alertTriangle,
                size: 36,
                color: context.theme.colors.destructive,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              context.tr('sessions.sessionLoadError'),
              textAlign: TextAlign.center,
              style: context.theme.typography.body.md.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              _errorMessage ?? context.tr('errors.unexpected'),
              textAlign: TextAlign.center,
              style: context.theme.typography.body.sm.copyWith(
                color: context.theme.colors.mutedForeground,
              ),
            ),
            const SizedBox(height: 24),
            FButton(
              onPress: () {
                setState(() {
                  _isLoading = true;
                  _errorMessage = null;
                });
                unawaited(_loadSessionDetails());
              },
              child: Text(context.tr('common.retry')),
            ),
          ],
        ),
      ),
    );
  }
}
