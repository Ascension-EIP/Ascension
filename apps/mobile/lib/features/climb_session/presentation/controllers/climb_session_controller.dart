// @date 2026-11-13
// @file climb_session_controller.dart
// @brief Riverpod controller managing climbing sessions and live timer.
// @project Ascension
// @author Nicolas TORO <nicolas.toro@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:mobile/core/l10n/locale_provider.dart';
import 'package:mobile/core/utils/result.dart';
import 'package:mobile/features/analysis/data/repositories/analysis_repository_impl.dart';
import 'package:mobile/features/climb_session/data/repositories/climb_session_repository_impl.dart';
import 'package:mobile/features/climb_session/domain/entities/climb_session.dart';
import 'package:mobile/features/climb_session/presentation/controllers/climb_session_state.dart';

class ClimbSessionController extends Notifier<ClimbSessionState> {
  static const String pendingUploadIdPrefix = 'pending-upload-';
  static const Duration _silentRefreshCooldown = Duration(seconds: 8);
  static const Duration _inProgressPollInterval = Duration(seconds: 12);

  static bool isPendingUploadId(String id) =>
      id.startsWith(pendingUploadIdPrefix);

  Timer? _ticker;
  Timer? _inProgressPoller;
  Future<void>? _inFlightLoad;
  DateTime? _lastSyncedAt;
  bool _isDisposed = false;

  @override
  ClimbSessionState build() {
    _isDisposed = false;
    _inFlightLoad = null;
    _lastSyncedAt = null;
    ref.onDispose(() {
      _isDisposed = true;
      _ticker?.cancel();
      _inProgressPoller?.cancel();
    });

    // Asynchronously load initial sessions
    Future.microtask(loadSessions);

    return const ClimbSessionState(isLoading: true);
  }

  void _startTicker() {
    _ticker?.cancel();
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (_isDisposed) return;
      final active = state.activeSession;
      if (active != null) {
        state = state.copyWith(activeDuration: active.duration);
      }
    });
  }

  void _stopTicker() {
    _ticker?.cancel();
    _ticker = null;
  }

  void _syncInProgressPoller() {
    final hasServerInProgress =
        state.previousAnalyses.any(
          (a) => a.isInProgress && !isPendingUploadId(a.id),
        ) ||
        (state.activeSession?.analyses.any(
              (a) => a.isInProgress && !isPendingUploadId(a.id),
            ) ??
            false);

    if (hasServerInProgress) {
      if (_inProgressPoller == null || !_inProgressPoller!.isActive) {
        _inProgressPoller = Timer.periodic(_inProgressPollInterval, (_) {
          if (_isDisposed) return;
          unawaited(refreshAnalysesOnly());
        });
      }
    } else {
      _inProgressPoller?.cancel();
      _inProgressPoller = null;
    }
  }

  List<ClimbAnalysisSummary> _sortAnalysesNewestFirst(
    List<ClimbAnalysisSummary> analyses,
  ) {
    final sorted = List<ClimbAnalysisSummary>.from(analyses)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return sorted;
  }

  List<ClimbAnalysisSummary> _mergeWithPendingUploads(
    List<ClimbAnalysisSummary> remoteAnalyses,
  ) {
    final pendingLocal = state.previousAnalyses
        .where((a) => isPendingUploadId(a.id))
        .toList();
    if (pendingLocal.isEmpty) {
      return _sortAnalysesNewestFirst(remoteAnalyses);
    }
    final mergedMap = <String, ClimbAnalysisSummary>{
      for (final a in remoteAnalyses) a.id: a,
      for (final p in pendingLocal) p.id: p,
    };
    return _sortAnalysesNewestFirst(mergedMap.values.toList());
  }

  List<ClimbSession> _hydrateAndSortPreviousSessions({
    required List<ClimbSession> sessions,
    required List<ClimbAnalysisSummary> analyses,
    required ClimbSession? activeSession,
  }) {
    final analysesBySession = <String, List<ClimbAnalysisSummary>>{};
    for (final analysis in analyses) {
      final sid = analysis.climbingSessionId;
      if (sid != null && sid.isNotEmpty) {
        analysesBySession.putIfAbsent(sid, () => []).add(analysis);
      }
    }

    final filtered =
        sessions.where((s) => !s.isActive && s.id != activeSession?.id).map((
          s,
        ) {
          final linked = analysesBySession[s.id];
          if (linked != null && linked.isNotEmpty) {
            final mergedMap = <String, ClimbAnalysisSummary>{
              for (final existing in s.analyses) existing.id: existing,
              for (final a in linked) a.id: a,
            };
            return s.copyWith(
              analyses: _sortAnalysesNewestFirst(mergedMap.values.toList()),
            );
          }
          return s;
        }).toList()..sort((a, b) => b.startedAt.compareTo(a.startedAt));

    return filtered;
  }

  ClimbSession? _hydrateActiveSession({
    required ClimbSession? activeSession,
    required List<ClimbAnalysisSummary> analyses,
  }) {
    if (activeSession == null) return null;
    final linked = analyses
        .where((a) => a.climbingSessionId == activeSession.id)
        .toList();
    if (linked.isEmpty) return activeSession;

    final mergedMap = <String, ClimbAnalysisSummary>{
      for (final existing in activeSession.analyses) existing.id: existing,
      for (final a in linked) a.id: a,
    };
    return activeSession.copyWith(
      analyses: _sortAnalysesNewestFirst(mergedMap.values.toList()),
    );
  }

  /// Loads active session, previous sessions, and previous analyses from the repository.
  /// Deduplicates concurrent requests so rapid callers share a single network round-trip.
  Future<void> loadSessions({bool silent = false}) {
    if (_isDisposed) return Future.value();
    if (_inFlightLoad != null) return _inFlightLoad!;

    final future = _performLoadSessions();
    _inFlightLoad = future;
    future.whenComplete(() {
      if (_inFlightLoad == future) {
        _inFlightLoad = null;
      }
    });
    return future;
  }

  Future<void> _performLoadSessions() async {
    if (_isDisposed) return;
    final repo = ref.read(climbSessionRepositoryProvider);

    final results = await Future.wait<Object?>([
      repo.getActiveSession(),
      repo.getPreviousSessions(),
      repo.getPreviousAnalyses(),
    ]);

    if (_isDisposed) return;

    final activeResult = results[0]! as Result<ClimbSession?>;
    final prevSessionsResult = results[1]! as Result<List<ClimbSession>>;
    final prevAnalysesResult =
        results[2]! as Result<List<ClimbAnalysisSummary>>;

    final rawActiveSession = switch (activeResult) {
      Success(:final data) => data,
      Error() => state.activeSession,
    };

    final rawPrevAnalyses = switch (prevAnalysesResult) {
      Success(:final data) => _mergeWithPendingUploads(data),
      Error() => state.previousAnalyses,
    };

    final rawPrevSessions = switch (prevSessionsResult) {
      Success(:final data) => data,
      Error() => state.previousSessions,
    };

    final activeSession = _hydrateActiveSession(
      activeSession: rawActiveSession,
      analyses: rawPrevAnalyses,
    );

    final prevSessions = _hydrateAndSortPreviousSessions(
      sessions: rawPrevSessions,
      analyses: rawPrevAnalyses,
      activeSession: activeSession,
    );

    final duration = activeSession?.duration ?? Duration.zero;
    _lastSyncedAt = DateTime.now();

    state = state.copyWith(
      activeSession: activeSession,
      clearActiveSession: activeSession == null,
      previousSessions: prevSessions,
      previousAnalyses: rawPrevAnalyses,
      activeDuration: duration,
      isLoading: false,
      clearError: true,
    );

    if (activeSession != null) {
      _startTicker();
    } else {
      _stopTicker();
    }
    _syncInProgressPoller();
  }

  /// Refreshes session and analysis data silently (without triggering skeletons).
  /// Respects a short cooldown unless [force] is true to avoid hitting API rate limits.
  Future<void> refreshSilently({bool force = false}) async {
    if (_isDisposed) return;
    if (!force &&
        _lastSyncedAt != null &&
        DateTime.now().difference(_lastSyncedAt!) < _silentRefreshCooldown) {
      return;
    }
    await loadSessions(silent: true);
  }

  /// Lightweight refresh that fetches only `/v1/analysis` and updates both
  /// `previousAnalyses` and linked session analysis lists.
  Future<void> refreshAnalysesOnly() async {
    if (_isDisposed || _inFlightLoad != null) return;
    final repo = ref.read(climbSessionRepositoryProvider);
    final result = await repo.getPreviousAnalyses();
    if (_isDisposed) return;

    if (result is Success<List<ClimbAnalysisSummary>>) {
      final sortedAnalyses = _mergeWithPendingUploads(result.data);
      final updatedActive = _hydrateActiveSession(
        activeSession: state.activeSession,
        analyses: sortedAnalyses,
      );
      final updatedSessions = _hydrateAndSortPreviousSessions(
        sessions: state.previousSessions,
        analyses: sortedAnalyses,
        activeSession: updatedActive,
      );

      state = state.copyWith(
        activeSession: updatedActive,
        clearActiveSession: updatedActive == null,
        previousSessions: updatedSessions,
        previousAnalyses: sortedAnalyses,
      );
      _syncInProgressPoller();
    }
  }

  /// Optimistically inserts or updates an analysis across `previousAnalyses`,
  /// `activeSession`, and `previousSessions`, and persists the local cache.
  void upsertAnalysis(ClimbAnalysisSummary analysis) {
    if (_isDisposed) return;

    final updatedAnalyses = _sortAnalysesNewestFirst([
      analysis,
      ...state.previousAnalyses.where((a) => a.id != analysis.id),
    ]);

    ClimbSession? updatedActive = state.activeSession;
    var activeChanged = false;
    if (updatedActive != null &&
        analysis.climbingSessionId == updatedActive.id) {
      updatedActive = updatedActive.copyWith(
        analyses: _sortAnalysesNewestFirst([
          analysis,
          ...updatedActive.analyses.where((a) => a.id != analysis.id),
        ]),
      );
      activeChanged = true;
    }

    var sessionsChanged = false;
    final updatedSessions = state.previousSessions.map((s) {
      if (analysis.climbingSessionId == s.id) {
        sessionsChanged = true;
        return s.copyWith(
          analyses: _sortAnalysesNewestFirst([
            analysis,
            ...s.analyses.where((a) => a.id != analysis.id),
          ]),
        );
      }
      return s;
    }).toList();

    state = state.copyWith(
      activeSession: updatedActive,
      clearActiveSession: updatedActive == null,
      previousSessions: updatedSessions,
      previousAnalyses: updatedAnalyses,
    );

    _syncInProgressPoller();

    final repo = ref.read(climbSessionRepositoryProvider);
    unawaited(
      repo.syncLocalCache(
        activeSession: updatedActive,
        updateActiveSession: activeChanged,
        previousSessions: sessionsChanged ? updatedSessions : null,
        previousAnalyses: updatedAnalyses,
      ),
    );
  }

  /// Updates a single session in memory and cache (e.g. after viewing its details).
  void updateSessionLocally(ClimbSession session) {
    if (_isDisposed) return;

    final repo = ref.read(climbSessionRepositoryProvider);
    if (state.activeSession?.id == session.id) {
      state = state.copyWith(activeSession: session);
      unawaited(
        repo.syncLocalCache(activeSession: session, updateActiveSession: true),
      );
      _syncInProgressPoller();
      return;
    }

    final exists = state.previousSessions.any((s) => s.id == session.id);
    if (!exists) return;

    final updated = state.previousSessions
        .map((s) => s.id == session.id ? session : s)
        .toList();
    state = state.copyWith(previousSessions: updated);
    unawaited(repo.syncLocalCache(previousSessions: updated));
    _syncInProgressPoller();
  }

  /// Clears in-memory session data and local cache (e.g. on user logout).
  Future<void> clearSessionData() async {
    _stopTicker();
    _inProgressPoller?.cancel();
    _inProgressPoller = null;
    _lastSyncedAt = null;
    final repo = ref.read(climbSessionRepositoryProvider);
    await repo.clearLocalCache();
    if (!_isDisposed) {
      state = const ClimbSessionState();
    }
  }

  Future<bool> startSession({
    required String name,
    String? location,
    String? notes,
    String? gymId,
    required ClimbSessionVisibility visibility,
    DateTime? startedAt,
  }) async {
    state = state.copyWith(isLoading: true);
    final repo = ref.read(climbSessionRepositoryProvider);

    final result = await repo.startSession(
      name: name,
      location: location,
      notes: notes,
      gymId: gymId,
      visibility: visibility,
      startedAt: startedAt,
    );

    if (_isDisposed) return false;

    switch (result) {
      case Success(:final data):
        state = state.copyWith(
          activeSession: data,
          activeDuration: Duration.zero,
          isLoading: false,
          clearError: true,
        );
        _startTicker();
        return true;
      case Error(:final failure):
        final l10n = ref.read(appLocalizationsProvider);
        state = state.copyWith(
          isLoading: false,
          errorMessage: failure.localizedMessage(l10n),
        );
        return false;
    }
  }

  Future<bool> endSession() async {
    final current = state.activeSession;
    if (current == null) return false;

    state = state.copyWith(isLoading: true);
    final repo = ref.read(climbSessionRepositoryProvider);

    final result = await repo.endSession(current.id);

    if (_isDisposed) return false;

    switch (result) {
      case Success(:final data):
        _stopTicker();
        final endedWithAnalyses =
            data.analyses.isEmpty && current.analyses.isNotEmpty
            ? data.copyWith(analyses: current.analyses)
            : data;
        final previous = [
          endedWithAnalyses,
          ...state.previousSessions.where((s) => s.id != endedWithAnalyses.id),
        ]..sort((a, b) => b.startedAt.compareTo(a.startedAt));

        state = state.copyWith(
          clearActiveSession: true,
          previousSessions: previous,
          activeDuration: Duration.zero,
          isLoading: false,
          clearError: true,
        );
        unawaited(
          repo.syncLocalCache(
            activeSession: null,
            updateActiveSession: true,
            previousSessions: previous,
          ),
        );
        return true;
      case Error(:final failure):
        final l10n = ref.read(appLocalizationsProvider);
        state = state.copyWith(
          isLoading: false,
          errorMessage: failure.localizedMessage(l10n),
        );
        return false;
    }
  }

  /// Atomically replaces a temporary pending-upload analysis ID with the real server analysis.
  void replaceAnalysisId({
    required String oldId,
    required ClimbAnalysisSummary updated,
  }) {
    if (_isDisposed) return;

    final updatedAnalyses = _sortAnalysesNewestFirst([
      updated,
      ...state.previousAnalyses.where(
        (a) => a.id != oldId && a.id != updated.id,
      ),
    ]);

    ClimbSession? updatedActive = state.activeSession;
    var activeChanged = false;
    if (updatedActive != null &&
        (updatedActive.analyses.any((a) => a.id == oldId) ||
            updated.climbingSessionId == updatedActive.id)) {
      updatedActive = updatedActive.copyWith(
        analyses: _sortAnalysesNewestFirst([
          if (updated.climbingSessionId == updatedActive.id) updated,
          ...updatedActive.analyses.where(
            (a) => a.id != oldId && a.id != updated.id,
          ),
        ]),
      );
      activeChanged = true;
    }

    var sessionsChanged = false;
    final updatedSessions = state.previousSessions.map((s) {
      final hasOld = s.analyses.any((a) => a.id == oldId);
      final matchesNew = updated.climbingSessionId == s.id;
      if (hasOld || matchesNew) {
        sessionsChanged = true;
        return s.copyWith(
          analyses: _sortAnalysesNewestFirst([
            if (matchesNew) updated,
            ...s.analyses.where((a) => a.id != oldId && a.id != updated.id),
          ]),
        );
      }
      return s;
    }).toList();

    state = state.copyWith(
      activeSession: updatedActive,
      clearActiveSession: updatedActive == null,
      previousSessions: updatedSessions,
      previousAnalyses: updatedAnalyses,
    );

    _syncInProgressPoller();

    final repo = ref.read(climbSessionRepositoryProvider);
    unawaited(
      repo.syncLocalCache(
        activeSession: updatedActive,
        updateActiveSession: activeChanged,
        previousSessions: sessionsChanged ? updatedSessions : null,
        previousAnalyses: updatedAnalyses,
      ),
    );
  }

  /// Removes an analysis locally across history and sessions and persists cache.
  void removeAnalysisLocally(String analysisId) {
    if (_isDisposed) return;

    final updatedAnalyses = state.previousAnalyses
        .where((a) => a.id != analysisId)
        .toList();

    ClimbSession? updatedActive = state.activeSession;
    var activeChanged = false;
    if (updatedActive != null &&
        updatedActive.analyses.any((a) => a.id == analysisId)) {
      updatedActive = updatedActive.copyWith(
        analyses: updatedActive.analyses
            .where((a) => a.id != analysisId)
            .toList(),
      );
      activeChanged = true;
    }

    var sessionsChanged = false;
    final updatedSessions = state.previousSessions.map((s) {
      if (s.analyses.any((a) => a.id == analysisId)) {
        sessionsChanged = true;
        return s.copyWith(
          analyses: s.analyses.where((a) => a.id != analysisId).toList(),
        );
      }
      return s;
    }).toList();

    state = state.copyWith(
      activeSession: updatedActive,
      clearActiveSession: updatedActive == null,
      previousSessions: updatedSessions,
      previousAnalyses: updatedAnalyses,
    );

    _syncInProgressPoller();

    final repo = ref.read(climbSessionRepositoryProvider);
    unawaited(
      repo.syncLocalCache(
        activeSession: updatedActive,
        updateActiveSession: activeChanged,
        previousSessions: sessionsChanged ? updatedSessions : null,
        previousAnalyses: updatedAnalyses,
      ),
    );
  }

  /// Deletes an analysis on the backend and removes it immediately from local state & cache.
  Future<bool> deleteAnalysis(String analysisId) async {
    if (isPendingUploadId(analysisId)) {
      removeAnalysisLocally(analysisId);
      return true;
    }

    final analysisRepo = ref.read(analysisRepositoryProvider);
    final result = await analysisRepo.deleteAnalysis(analysisId);
    if (_isDisposed) return false;

    final isNotFound =
        result is Error &&
        (result.failure.params['status'] == '404' ||
            result.failure.message.contains('404') ||
            result.failure.message.toLowerCase().contains('not found'));

    if (result is Success || isNotFound) {
      removeAnalysisLocally(analysisId);
      return true;
    }

    if (result case Error(:final failure)) {
      final l10n = ref.read(appLocalizationsProvider);
      state = state.copyWith(errorMessage: failure.localizedMessage(l10n));
    }
    return false;
  }

  /// Updates session metadata (name/title, notes, visibility) and syncs local state & cache.
  Future<ClimbSession?> updateSession({
    required String sessionId,
    String? title,
    String? notes,
    ClimbSessionVisibility? visibility,
  }) async {
    final repo = ref.read(climbSessionRepositoryProvider);
    final result = await repo.updateSession(
      sessionId,
      title: title,
      notes: notes,
      visibility: visibility,
    );
    if (_isDisposed) return null;

    switch (result) {
      case Success(:final data):
        final existing = state.activeSession?.id == sessionId
            ? state.activeSession
            : state.previousSessions
                  .where((s) => s.id == sessionId)
                  .firstOrNull;
        final merged = data.analyses.isEmpty && existing != null
            ? data.copyWith(analyses: existing.analyses)
            : data;
        updateSessionLocally(merged);
        return merged;
      case Error(:final failure):
        final l10n = ref.read(appLocalizationsProvider);
        state = state.copyWith(errorMessage: failure.localizedMessage(l10n));
        return null;
    }
  }

  Future<bool> deleteSession(
    String sessionId, {
    bool deleteAnalyses = false,
  }) async {
    state = state.copyWith(isLoading: true);
    final repo = ref.read(climbSessionRepositoryProvider);

    final result = await repo.deleteSession(
      sessionId,
      deleteAnalyses: deleteAnalyses,
    );

    if (_isDisposed) return false;

    switch (result) {
      case Success():
        final updatedPrev = state.previousSessions
            .where((s) => s.id != sessionId)
            .toList();
        final updatedAnalyses = deleteAnalyses
            ? state.previousAnalyses
                  .where((a) => a.climbingSessionId != sessionId)
                  .toList()
            : state.previousAnalyses;
        final wasActive = state.activeSession?.id == sessionId;
        if (wasActive) {
          _stopTicker();
        }
        state = state.copyWith(
          clearActiveSession: wasActive,
          previousSessions: updatedPrev,
          previousAnalyses: updatedAnalyses,
          isLoading: false,
          clearError: true,
        );
        _syncInProgressPoller();
        unawaited(
          repo.syncLocalCache(
            activeSession: wasActive ? null : state.activeSession,
            updateActiveSession: wasActive,
            previousSessions: updatedPrev,
            previousAnalyses: deleteAnalyses ? updatedAnalyses : null,
          ),
        );
        return true;
      case Error(:final failure):
        final l10n = ref.read(appLocalizationsProvider);
        state = state.copyWith(
          isLoading: false,
          errorMessage: failure.localizedMessage(l10n),
        );
        return false;
    }
  }

  Future<void> addAnalysis(ClimbAnalysisSummary analysis) async {
    final repo = ref.read(climbSessionRepositoryProvider);
    final activeId = state.activeSession?.id;
    final linkedAnalysis =
        activeId != null && analysis.climbingSessionId == null
        ? analysis.copyWith(climbingSessionId: activeId)
        : analysis;

    // Immediately update UI state & cache so the user never has to force refresh
    upsertAnalysis(linkedAnalysis);

    // Link on backend if an active session is present
    if (activeId != null) {
      await repo.addAnalysisToActiveSession(linkedAnalysis);
      if (_isDisposed) return;

      final activeResult = await repo.getActiveSession();
      if (_isDisposed) return;

      if (activeResult is Success<ClimbSession?> && activeResult.data != null) {
        final hydrated = _hydrateActiveSession(
          activeSession: activeResult.data,
          analyses: state.previousAnalyses,
        );
        state = state.copyWith(activeSession: hydrated);
      }
    }
  }
}

final climbSessionControllerProvider =
    NotifierProvider<ClimbSessionController, ClimbSessionState>(
      ClimbSessionController.new,
    );
