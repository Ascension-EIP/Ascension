// @date 2026-12-07
// @file analysis_detail_screen.dart
// @brief Screen displaying an existing analysis according to its state (completed, in-progress, failed).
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
import 'package:mobile/core/l10n/locale_provider.dart';
import 'package:mobile/core/utils/result.dart';
import 'package:mobile/features/analysis/data/models/analysis_model.dart';
import 'package:mobile/features/analysis/data/repositories/analysis_repository_impl.dart';
import 'package:mobile/features/analysis/domain/entities/pose_landmarks.dart';
import 'package:mobile/features/analysis/domain/repositories/analysis_repository.dart';
import 'package:mobile/features/analysis/presentation/controllers/pose_analysis_controller.dart';
import 'package:mobile/features/analysis/presentation/controllers/pose_analysis_state.dart';
import 'package:mobile/features/analysis/presentation/widgets/analysis_processing_view.dart';
import 'package:mobile/features/analysis/presentation/widgets/analysis_results_view.dart';
import 'package:mobile/features/climb_session/domain/entities/climb_session.dart';
import 'package:mobile/features/climb_session/presentation/controllers/climb_session_controller.dart';

enum _AnalysisDetailViewMode { loading, processing, completed, failed }

class AnalysisDetailScreen extends ConsumerStatefulWidget {
  const AnalysisDetailScreen({
    super.key,
    required this.analysisId,
    this.initialSummary,
  });

  final String analysisId;
  final ClimbAnalysisSummary? initialSummary;

  @override
  ConsumerState<AnalysisDetailScreen> createState() =>
      _AnalysisDetailScreenState();
}

class _AnalysisDetailScreenState extends ConsumerState<AnalysisDetailScreen> {
  static const int _skeletonEndProgress = 70;
  static const int _maxPollAttempts = 90;

  late String _activeAnalysisId;
  late _AnalysisDetailViewMode _mode;

  String? _videoId;
  String? _videoUrl;
  PoseAnalysisResult? _analysisResult;
  String? _errorMessage;
  String? _adviceError;
  bool _isRetryingAdvice = false;
  bool _isRetryingAnalysis = false;

  // Processing state
  AnalysisProcessingStage _processingStage =
      AnalysisProcessingStage.detectingPose;
  int _analysisProgress = 0;
  int _adviceProgress = 0;
  int? _estimatedRemainingSeconds;
  String _currentProcessingStep = 'analysis.statusExtractingSkeleton';

  int _runToken = 0;
  bool _isDisposed = false;
  bool _boundToLivePoseController = false;

  AnalysisRepository get _repo => ref.read(analysisRepositoryProvider);
  AppLocalizations get _l10n => ref.read(appLocalizationsProvider);

  bool _isActiveRun(int token) => !_isDisposed && mounted && _runToken == token;

  bool _matchesLivePoseState(PoseAnalysisState poseState) {
    final isRelevantStep =
        poseState.isProcessing || poseState.isCompleted || poseState.isError;
    if (!isRelevantStep) return false;
    return poseState.trackingAnalysisId == _activeAnalysisId ||
        poseState.analysisId == _activeAnalysisId;
  }

  @override
  void initState() {
    super.initState();
    _activeAnalysisId = widget.analysisId;
    _videoId = widget.initialSummary?.videoId;

    final poseState = ref.read(poseAnalysisControllerProvider);
    final isPendingUpload = ClimbSessionController.isPendingUploadId(
      _activeAnalysisId,
    );

    if (_matchesLivePoseState(poseState)) {
      _boundToLivePoseController = true;
      _activeAnalysisId =
          poseState.trackingAnalysisId ??
          poseState.analysisId ??
          _activeAnalysisId;
      _mode = _AnalysisDetailViewMode.processing;
      return;
    }

    if (isPendingUpload) {
      // Handle the brief window where the pending ID was swapped to a real server ID
      // right before this screen opened.
      if (poseState.trackingAnalysisId != null &&
          (poseState.isProcessing ||
              poseState.isCompleted ||
              poseState.isError)) {
        _boundToLivePoseController = true;
        _activeAnalysisId = poseState.trackingAnalysisId!;
        _mode = _AnalysisDetailViewMode.processing;
        return;
      }

      // Pending upload no longer exists in memory
      _mode = _AnalysisDetailViewMode.failed;
      _errorMessage = null;
      return;
    }

    final initialStatus = widget.initialSummary?.status;
    if (initialStatus == AnalysisStatus.inProgress) {
      _mode = _AnalysisDetailViewMode.processing;
      _analysisProgress = widget.initialSummary?.progressPercentage ?? 0;
      _processingStage = _analysisProgress >= _skeletonEndProgress
          ? AnalysisProcessingStage.computingMetrics
          : AnalysisProcessingStage.detectingPose;
      _currentProcessingStep = _analysisProgress >= _skeletonEndProgress
          ? 'analysis.statusComputingData'
          : 'analysis.statusExtractingSkeleton';
    } else {
      _mode = _AnalysisDetailViewMode.loading;
    }

    Future.microtask(_loadAnalysis);
  }

  @override
  void dispose() {
    _isDisposed = true;
    _runToken++;
    super.dispose();
  }

  void _syncSummaryToSessionController({
    required AnalysisStatus status,
    int? progress,
    String? videoId,
    DateTime? startedAt,
    DateTime? completedAt,
  }) {
    if (_isDisposed) return;
    try {
      final base = widget.initialSummary;
      final summary = ClimbAnalysisSummary(
        id: _activeAnalysisId,
        title: base?.title ?? AnalysisType.pose2d.translationKey,
        type: base?.type ?? AnalysisType.pose2d,
        status: status,
        createdAt: base?.createdAt ?? DateTime.now(),
        videoId: videoId ?? _videoId ?? base?.videoId,
        climbingSessionId: base?.climbingSessionId,
        progressPercentage: progress ?? base?.progressPercentage,
        startedAt: startedAt ?? base?.startedAt,
        completedAt: completedAt ?? base?.completedAt,
      );
      ref.read(climbSessionControllerProvider.notifier).upsertAnalysis(summary);
    } catch (_) {}
  }

  Future<void> _loadAnalysis() async {
    final token = ++_runToken;
    final analysisId = _activeAnalysisId;

    final analysisResult = await _repo.getAnalysis(analysisId);
    if (!_isActiveRun(token)) return;

    switch (analysisResult) {
      case Error(:final failure):
        setState(() {
          _mode = _AnalysisDetailViewMode.failed;
          _errorMessage = failure.localizedMessage(_l10n);
        });
        return;

      case Success(:final data):
        final videoId = data.videoId.isNotEmpty ? data.videoId : _videoId;
        _videoId = videoId;

        if (data.isFailed) {
          _syncSummaryToSessionController(
            status: AnalysisStatus.failed,
            videoId: videoId,
            startedAt: data.startedAt,
            completedAt: data.completedAt,
          );
          setState(() {
            _mode = _AnalysisDetailViewMode.failed;
            _errorMessage =
                data.error ?? _l10n.tr('analysis.errorGenericFailed');
          });
          return;
        }

        if (data.isInProgress) {
          final isMetrics = data.progress >= _skeletonEndProgress;
          setState(() {
            _mode = _AnalysisDetailViewMode.processing;
            _analysisProgress = data.progress;
            _processingStage = isMetrics
                ? AnalysisProcessingStage.computingMetrics
                : AnalysisProcessingStage.detectingPose;
            _currentProcessingStep = isMetrics
                ? 'analysis.statusComputingData'
                : 'analysis.statusExtractingSkeleton';
          });
          await _pollUntilComplete(analysisId, token);
          return;
        }

        // Completed analysis: load remote video download URL & coaching advice in parallel
        await _loadCompletedResources(data, token);
    }
  }

  Future<void> _loadCompletedResources(
    AnalysisResponseModel analysisData,
    int token,
  ) async {
    final baseResult = analysisData.result;
    if (baseResult == null) {
      if (!_isActiveRun(token)) return;
      setState(() {
        _mode = _AnalysisDetailViewMode.failed;
        _errorMessage = _l10n.tr('analysis.errorMissingResult');
      });
      return;
    }

    final videoId = analysisData.videoId.isNotEmpty
        ? analysisData.videoId
        : _videoId;
    _videoId = videoId;

    String? downloadUrl;
    AnalysisAdvice? advice;
    String? adviceError;

    if (videoId != null && videoId.isNotEmpty) {
      final results = await Future.wait<Object?>([
        _repo.getVideoDownloadUrl(videoId),
        _repo.getAdviceStatus(videoId),
      ]);
      if (!_isActiveRun(token)) return;

      final urlRes = results[0]! as Result<String>;
      if (urlRes is Success<String>) {
        downloadUrl = urlRes.data;
      }

      final adviceRes = results[1]! as Result<AdviceResponseModel>;
      if (adviceRes is Success<AdviceResponseModel>) {
        final adviceModel = adviceRes.data;
        if (adviceModel.isSuccess && adviceModel.advice != null) {
          advice = adviceModel.advice;
        } else if (adviceModel.isFailed) {
          adviceError =
              adviceModel.error ?? _l10n.tr('analysis.errorAdviceFailed');
        }
      }
    }

    final fullResult = advice != null
        ? PoseAnalysisResult(
            fps: baseResult.fps,
            width: baseResult.width,
            height: baseResult.height,
            frames: baseResult.frames,
            metrics: baseResult.metrics,
            movements: baseResult.movements,
            pauses: baseResult.pauses,
            advice: advice,
          )
        : baseResult;

    _syncSummaryToSessionController(
      status: AnalysisStatus.completed,
      progress: 100,
      videoId: videoId,
      startedAt: analysisData.startedAt,
      completedAt: analysisData.completedAt,
    );

    if (!_isActiveRun(token)) return;
    setState(() {
      _videoUrl = downloadUrl;
      _analysisResult = fullResult;
      _adviceError = adviceError;
      _mode = _AnalysisDetailViewMode.completed;
    });
  }

  Future<void> _pollUntilComplete(String analysisId, int token) async {
    final pollingStartTime = DateTime.now();
    int? baselineProgress;
    DateTime? baselineTime;

    for (int attempt = 0; attempt < _maxPollAttempts; attempt++) {
      if (!_isActiveRun(token)) return;
      await Future.delayed(const Duration(milliseconds: 2000));
      if (!_isActiveRun(token)) return;

      final checkResult = await _repo.getAnalysis(analysisId);
      if (!_isActiveRun(token)) return;

      if (checkResult is Success<AnalysisResponseModel>) {
        final resp = checkResult.data;
        final now = DateTime.now();
        if (resp.videoId.isNotEmpty) {
          _videoId = resp.videoId;
        }

        if (resp.progress > _analysisProgress) {
          int? extrapolatedEta = _estimatedRemainingSeconds;
          var shouldClearEta = false;

          if (resp.progress < _skeletonEndProgress) {
            if (baselineProgress == null) {
              baselineProgress = resp.progress;
              baselineTime = now;
              if (resp.progress >= 10) {
                final elapsedSec =
                    now.difference(pollingStartTime).inMilliseconds / 1000.0;
                if (elapsedSec >= 0.5) {
                  final rate = resp.progress / elapsedSec;
                  if (rate > 0) {
                    extrapolatedEta =
                        (((_skeletonEndProgress - resp.progress) / rate)
                                    .ceil() +
                                2)
                            .clamp(1, 300);
                  }
                }
              }
            } else if (resp.progress > baselineProgress) {
              final elapsedSec =
                  now.difference(baselineTime!).inMilliseconds / 1000.0;
              if (elapsedSec >= 0.5) {
                final rate = (resp.progress - baselineProgress) / elapsedSec;
                if (rate > 0) {
                  extrapolatedEta =
                      (((_skeletonEndProgress - resp.progress) / rate).ceil() +
                              2)
                          .clamp(1, 300);
                }
              }
            }
          } else {
            shouldClearEta = true;
          }

          final isMetricsStage = resp.progress >= _skeletonEndProgress;
          setState(() {
            _analysisProgress = resp.progress;
            _processingStage = isMetricsStage
                ? AnalysisProcessingStage.computingMetrics
                : AnalysisProcessingStage.detectingPose;
            _currentProcessingStep = isMetricsStage
                ? 'analysis.statusComputingData'
                : 'analysis.statusExtractingSkeleton';
            _estimatedRemainingSeconds = shouldClearEta
                ? null
                : extrapolatedEta;
          });
        }

        if (resp.isSuccess) {
          await _finishPolledAnalysis(resp, token);
          return;
        }

        if (resp.isFailed) {
          _syncSummaryToSessionController(
            status: AnalysisStatus.failed,
            videoId: _videoId,
            startedAt: resp.startedAt,
            completedAt: resp.completedAt,
          );
          setState(() {
            _mode = _AnalysisDetailViewMode.failed;
            _errorMessage =
                resp.error ?? _l10n.tr('analysis.errorGenericFailed');
          });
          return;
        }
      }
    }

    if (!_isActiveRun(token)) return;
    setState(() {
      _mode = _AnalysisDetailViewMode.failed;
      _errorMessage = _l10n.tr('analysis.errorTimedOut');
    });
  }

  Future<void> _finishPolledAnalysis(
    AnalysisResponseModel resp,
    int token,
  ) async {
    final baseResult = resp.result;
    if (baseResult == null) {
      if (!_isActiveRun(token)) return;
      setState(() {
        _mode = _AnalysisDetailViewMode.failed;
        _errorMessage = _l10n.tr('analysis.errorMissingResult');
      });
      return;
    }

    final videoId = resp.videoId.isNotEmpty ? resp.videoId : _videoId;
    _videoId = videoId;

    if (!_isActiveRun(token)) return;
    setState(() {
      _analysisProgress = 100;
      _processingStage = AnalysisProcessingStage.generatingAdvice;
      _adviceProgress = 15;
      _currentProcessingStep = 'analysis.statusGeneratingAdvice';
      _estimatedRemainingSeconds = null;
    });

    String? downloadUrl;
    AnalysisAdvice? advice;
    String? adviceError;

    if (videoId != null && videoId.isNotEmpty) {
      // Fetch presigned download URL and check/trigger advice
      final urlFuture = _repo.getVideoDownloadUrl(videoId);
      final advicePoll = await _fetchOrTriggerAdvice(videoId, token);
      final urlRes = await urlFuture;
      if (!_isActiveRun(token)) return;

      if (urlRes is Success<String>) {
        downloadUrl = urlRes.data;
      }
      advice = advicePoll.advice;
      adviceError = advicePoll.error;
    }

    final fullResult = advice != null
        ? PoseAnalysisResult(
            fps: baseResult.fps,
            width: baseResult.width,
            height: baseResult.height,
            frames: baseResult.frames,
            metrics: baseResult.metrics,
            movements: baseResult.movements,
            pauses: baseResult.pauses,
            advice: advice,
          )
        : baseResult;

    _syncSummaryToSessionController(
      status: AnalysisStatus.completed,
      progress: 100,
      videoId: videoId,
      startedAt: resp.startedAt,
      completedAt: resp.completedAt ?? DateTime.now(),
    );

    if (!_isActiveRun(token)) return;
    setState(() {
      _processingStage = AnalysisProcessingStage.finishing;
      _analysisProgress = 100;
      _adviceProgress = 100;
      _currentProcessingStep = 'analysis.statusCompleted';
    });

    await Future.delayed(const Duration(milliseconds: 550));
    if (!_isActiveRun(token)) return;

    setState(() {
      _videoUrl = downloadUrl;
      _analysisResult = fullResult;
      _adviceError = adviceError;
      _mode = _AnalysisDetailViewMode.completed;
    });
  }

  Future<({AnalysisAdvice? advice, String? error})> _fetchOrTriggerAdvice(
    String videoId,
    int token,
  ) async {
    final existing = await _repo.getAdviceStatus(videoId);
    if (!_isActiveRun(token)) return (advice: null, error: null);

    if (existing is Success<AdviceResponseModel>) {
      if (existing.data.isSuccess && existing.data.advice != null) {
        setState(() => _adviceProgress = 100);
        return (advice: existing.data.advice, error: null);
      }
      if (existing.data.isFailed) {
        return (
          advice: null,
          error: existing.data.error ?? _l10n.tr('analysis.errorAdviceFailed'),
        );
      }
      return _pollAdviceStatus(videoId, token, updateProgress: true);
    }

    // Advice not triggered yet — trigger it
    final triggered = await _repo.triggerAdvice(videoId);
    if (!_isActiveRun(token)) return (advice: null, error: null);

    if (triggered is Success<AdviceResponseModel>) {
      if (triggered.data.isSuccess && triggered.data.advice != null) {
        setState(() => _adviceProgress = 100);
        return (advice: triggered.data.advice, error: null);
      }
      if (triggered.data.isFailed) {
        return (
          advice: null,
          error: triggered.data.error ?? _l10n.tr('analysis.errorAdviceFailed'),
        );
      }
      return _pollAdviceStatus(videoId, token, updateProgress: true);
    }

    return (advice: null, error: _l10n.tr('analysis.errorAdviceUnavailable'));
  }

  Future<({AnalysisAdvice? advice, String? error})> _pollAdviceStatus(
    String videoId,
    int token, {
    bool updateProgress = false,
  }) async {
    const maxAttempts = 30;
    for (int attempt = 0; attempt < maxAttempts; attempt++) {
      if (!_isActiveRun(token)) return (advice: null, error: null);
      await Future.delayed(const Duration(milliseconds: 2000));
      if (!_isActiveRun(token)) return (advice: null, error: null);

      final res = await _repo.getAdviceStatus(videoId);
      if (!_isActiveRun(token)) return (advice: null, error: null);

      if (res is Success<AdviceResponseModel>) {
        final resp = res.data;
        if (resp.isSuccess) {
          if (updateProgress) {
            setState(() => _adviceProgress = 100);
          }
          return (advice: resp.advice, error: null);
        }
        if (resp.isFailed) {
          return (
            advice: null,
            error: resp.error ?? _l10n.tr('analysis.errorAdviceFailed'),
          );
        }
        if (updateProgress) {
          final next = resp.progress > _adviceProgress
              ? resp.progress
              : (_adviceProgress + 6).clamp(0, 92);
          setState(() => _adviceProgress = next);
        }
      }
    }
    return (advice: null, error: _l10n.tr('analysis.errorAdviceTimedOut'));
  }

  Future<void> _retryAdvice() async {
    final videoId = _videoId;
    final currentResult = _analysisResult;
    if (videoId == null ||
        videoId.isEmpty ||
        currentResult == null ||
        _isRetryingAdvice) {
      return;
    }

    final token = _runToken;
    setState(() {
      _isRetryingAdvice = true;
      _adviceError = null;
    });

    try {
      final statusRes = await _repo.getAdviceStatus(videoId);
      if (!_isActiveRun(token)) return;

      AnalysisAdvice? advice;
      String? error;

      if (statusRes is Success<AdviceResponseModel>) {
        final resp = statusRes.data;
        if (resp.isSuccess && resp.advice != null) {
          advice = resp.advice;
        } else if (resp.isFailed) {
          final retryRes = await _repo.retryAdvice(videoId);
          if (!_isActiveRun(token)) return;
          if (retryRes is Error<AdviceResponseModel>) {
            error = retryRes.failure.localizedMessage(_l10n);
          } else {
            final poll = await _pollAdviceStatus(videoId, token);
            advice = poll.advice;
            error = poll.error;
          }
        } else {
          final poll = await _pollAdviceStatus(videoId, token);
          advice = poll.advice;
          error = poll.error;
        }
      } else {
        final triggered = await _repo.triggerAdvice(videoId);
        if (!_isActiveRun(token)) return;
        if (triggered is Error<AdviceResponseModel>) {
          error = triggered.failure.localizedMessage(_l10n);
        } else {
          final poll = await _pollAdviceStatus(videoId, token);
          advice = poll.advice;
          error = poll.error;
        }
      }

      if (!_isActiveRun(token)) return;

      if (advice != null) {
        setState(() {
          _isRetryingAdvice = false;
          _adviceError = null;
          _analysisResult = PoseAnalysisResult(
            fps: currentResult.fps,
            width: currentResult.width,
            height: currentResult.height,
            frames: currentResult.frames,
            metrics: currentResult.metrics,
            movements: currentResult.movements,
            pauses: currentResult.pauses,
            advice: advice,
          );
        });
      } else {
        setState(() {
          _isRetryingAdvice = false;
          _adviceError = error ?? _l10n.tr('analysis.errorAdviceUnavailable');
        });
      }
    } catch (e) {
      if (!_isActiveRun(token)) return;
      setState(() {
        _isRetryingAdvice = false;
        _adviceError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _retryFailedAnalysis() async {
    final videoId = _videoId;
    if (videoId == null || videoId.isEmpty || _isRetryingAnalysis) {
      await _loadAnalysis();
      return;
    }

    final token = ++_runToken;
    final oldAnalysisId = _activeAnalysisId;
    setState(() {
      _isRetryingAnalysis = true;
    });

    if (!ClimbSessionController.isPendingUploadId(oldAnalysisId)) {
      final deleteRes = await _repo.deleteAnalysis(oldAnalysisId);
      if (!_isActiveRun(token)) return;
      final isNotFound =
          deleteRes is Error &&
          (deleteRes.failure.params['status'] == '404' ||
              deleteRes.failure.message.contains('404') ||
              deleteRes.failure.message.toLowerCase().contains('not found'));
      if (deleteRes is Error && !isNotFound) {
        setState(() {
          _isRetryingAnalysis = false;
          _errorMessage = deleteRes.failure.localizedMessage(_l10n);
        });
        return;
      }
    }

    final triggerRes = await _repo.triggerAnalysis(
      videoId: videoId,
      type: widget.initialSummary?.type.apiValue ?? '2d',
      visibility: 'private',
    );
    if (!_isActiveRun(token)) return;

    switch (triggerRes) {
      case Error(:final failure):
        setState(() {
          _isRetryingAnalysis = false;
          _errorMessage = failure.localizedMessage(_l10n);
        });
        return;

      case Success(:final data):
        _activeAnalysisId = data.id;
        final base = widget.initialSummary;
        final newSummary = ClimbAnalysisSummary(
          id: data.id,
          title: base?.title ?? AnalysisType.pose2d.translationKey,
          type: base?.type ?? AnalysisType.pose2d,
          status: AnalysisStatus.inProgress,
          createdAt: data.startedAt ?? DateTime.now(),
          videoId: videoId,
          climbingSessionId: base?.climbingSessionId,
          progressPercentage: data.progress,
          startedAt: data.startedAt,
        );
        try {
          ref
              .read(climbSessionControllerProvider.notifier)
              .replaceAnalysisId(oldId: oldAnalysisId, updated: newSummary);
        } catch (_) {}
        setState(() {
          _isRetryingAnalysis = false;
          _mode = _AnalysisDetailViewMode.processing;
          _analysisProgress = data.progress;
          _adviceProgress = 0;
          _processingStage = AnalysisProcessingStage.detectingPose;
          _currentProcessingStep = 'analysis.statusExtractingSkeleton';
          _estimatedRemainingSeconds = null;
          _errorMessage = null;
        });
        await _pollUntilComplete(data.id, token);
    }
  }

  String _headerTitle(BuildContext context, PoseAnalysisState? livePoseState) {
    if (livePoseState != null) {
      if (livePoseState.isProcessing) {
        return context.tr('analysis.processingHeader');
      }
      if (livePoseState.isError) {
        return context.tr('analysis.errorHeader');
      }
      return context.tr('analysis.resultsTitle');
    }

    switch (_mode) {
      case _AnalysisDetailViewMode.loading:
      case _AnalysisDetailViewMode.completed:
        return context.tr('analysis.resultsTitle');
      case _AnalysisDetailViewMode.processing:
        return context.tr('analysis.processingHeader');
      case _AnalysisDetailViewMode.failed:
        return context.tr('analysis.errorHeader');
    }
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<PoseAnalysisState>(poseAnalysisControllerProvider, (prev, next) {
      if (_boundToLivePoseController) {
        if (next.trackingAnalysisId != null &&
            next.trackingAnalysisId != _activeAnalysisId) {
          _activeAnalysisId = next.trackingAnalysisId!;
        }
        if (next.videoId != null && next.videoId!.isNotEmpty) {
          _videoId = next.videoId;
        }
        if (next.isSelection || next.isPreview) {
          _boundToLivePoseController = false;
          if (!ClimbSessionController.isPendingUploadId(_activeAnalysisId)) {
            unawaited(_loadAnalysis());
          } else if (mounted) {
            context.pop();
          }
        }
      }
    });

    final poseState = ref.watch(poseAnalysisControllerProvider);
    final isLive =
        (_boundToLivePoseController || _matchesLivePoseState(poseState)) &&
        (poseState.isProcessing || poseState.isCompleted || poseState.isError);
    final livePoseState = isLive ? poseState : null;

    return FScaffold(
      header: FHeader.nested(
        title: Text(_headerTitle(context, livePoseState)),
        prefixes: [FHeaderAction.back(onPress: () => context.pop())],
      ),
      child: SafeArea(top: false, child: _buildBody(context, livePoseState)),
    );
  }

  Widget _buildBody(BuildContext context, PoseAnalysisState? livePoseState) {
    if (livePoseState != null) {
      if (livePoseState.isProcessing) {
        return AnalysisProcessingView(
          uploadProgress: livePoseState.uploadProgress,
          analysisProgress: livePoseState.analysisProgress,
          adviceProgress: livePoseState.adviceProgress,
          processingStage: livePoseState.processingStage,
          uploadSpeedBytesPerSec: livePoseState.uploadSpeedBytesPerSec,
          estimatedRemainingSeconds: livePoseState.estimatedRemainingSeconds,
          currentStep: livePoseState.currentProcessingStep.isNotEmpty
              ? livePoseState.currentProcessingStep
              : 'analysis.statusExtractingSkeleton',
          cancelLabel: context.tr('analysis.backToHistory'),
          onCancel: () => context.pop(),
        );
      }

      if (livePoseState.isCompleted && livePoseState.analysisResult != null) {
        return AnalysisResultsView(
          videoFile: livePoseState.selectedVideoFile,
          videoUrl: _videoUrl,
          analysisResult: livePoseState.analysisResult!,
          adviceError: livePoseState.adviceError,
          isRetryingAdvice: livePoseState.isRetryingAdvice,
          onRetryAdvice: () =>
              ref.read(poseAnalysisControllerProvider.notifier).retryAdvice(),
        );
      }

      if (livePoseState.isError) {
        return _buildErrorView(
          context,
          errorMessage: livePoseState.errorMessage,
          onRetry: livePoseState.selectedVideoFile != null
              ? () => unawaited(
                  ref
                      .read(poseAnalysisControllerProvider.notifier)
                      .confirmAndStartAnalysis(
                        climbingSessionId:
                            widget.initialSummary?.climbingSessionId,
                      ),
                )
              : null,
        );
      }
    }

    switch (_mode) {
      case _AnalysisDetailViewMode.loading:
        return _buildLoadingView(context);

      case _AnalysisDetailViewMode.processing:
        return AnalysisProcessingView(
          uploadProgress: 1.0,
          analysisProgress: _analysisProgress,
          adviceProgress: _adviceProgress,
          processingStage: _processingStage,
          estimatedRemainingSeconds: _estimatedRemainingSeconds,
          currentStep: _currentProcessingStep,
          cancelLabel: context.tr('analysis.backToHistory'),
          onCancel: () => context.pop(),
        );

      case _AnalysisDetailViewMode.completed:
        return AnalysisResultsView(
          videoUrl: _videoUrl,
          analysisResult: _analysisResult!,
          adviceError: _adviceError,
          isRetryingAdvice: _isRetryingAdvice,
          onRetryAdvice: _videoId != null && _videoId!.isNotEmpty
              ? _retryAdvice
              : null,
        );

      case _AnalysisDetailViewMode.failed:
        return _buildErrorView(context);
    }
  }

  Widget _buildLoadingView(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          mainAxisSize: MainAxisSize.min,
          children: [
            const FCircularProgress(size: FCircularProgressSizeVariant.lg),
            const SizedBox(height: 16),
            Text(
              context.tr('analysis.loadingAnalysis'),
              textAlign: TextAlign.center,
              style: context.theme.typography.body.sm.copyWith(
                color: context.theme.colors.mutedForeground,
              ),
            ),
          ],
        ).animate().fadeIn(duration: 200.ms),
      ),
    );
  }

  Widget _buildErrorView(
    BuildContext context, {
    String? errorMessage,
    VoidCallback? onRetry,
  }) {
    final canRetryRemote = _videoId != null && _videoId!.isNotEmpty;
    final retryHandler =
        onRetry ??
        (canRetryRemote
            ? _retryFailedAnalysis
            : (ClimbSessionController.isPendingUploadId(_activeAnalysisId)
                  ? null
                  : _loadAnalysis));

    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 460),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: context.theme.colors.destructive.withValues(
                    alpha: 0.12,
                  ),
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
                context.tr('analysis.errorTitle'),
                textAlign: TextAlign.center,
                style: context.theme.typography.body.lg.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                errorMessage ??
                    _errorMessage ??
                    context.tr('analysis.errorGenericFailed'),
                textAlign: TextAlign.center,
                style: context.theme.typography.body.sm.copyWith(
                  color: context.theme.colors.mutedForeground,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 24),
              if (retryHandler != null) ...[
                FButton(
                  onPress: _isRetryingAnalysis ? null : retryHandler,
                  prefix: _isRetryingAnalysis
                      ? const Padding(
                          padding: EdgeInsets.only(right: 8),
                          child: FCircularProgress(
                            size: FCircularProgressSizeVariant.sm,
                          ),
                        )
                      : const Padding(
                          padding: EdgeInsets.only(right: 8),
                          child: Icon(FLucideIcons.rotateCcw, size: 16),
                        ),
                  child: Text(
                    context.tr(
                      _isRetryingAnalysis
                          ? 'analysis.retryingAnalysis'
                          : 'analysis.retry',
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              FButton(
                variant: FButtonVariant.outline,
                onPress: () => context.pop(),
                child: Text(context.tr('analysis.backToHistory')),
              ),
            ],
          ).animate().fadeIn(duration: 250.ms).slideY(begin: 0.04),
        ),
      ),
    );
  }
}
