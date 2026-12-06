// @date 2026-11-21
// @file video_analysis_player.dart
// @brief Interactive video player with synchronized MediaPipe skeleton overlay and analysis controls.
// @project Ascension
// @author Nicolas TORO <nicolas.toro@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:forui/forui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile/core/l10n/app_localizations.dart';
import 'package:mobile/features/analysis/domain/entities/pose_landmarks.dart';
import 'package:mobile/features/analysis/presentation/widgets/media_pipe_skeleton_painter.dart';
import 'package:video_player/video_player.dart';

/// Request payload to seek [VideoAnalysisPlayer] to a specific timestamp.
typedef VideoSeekRequest = ({Duration position, int seq});

class VideoAnalysisPlayer extends StatefulWidget {
  const VideoAnalysisPlayer({
    super.key,
    this.videoFile,
    this.videoUrl,
    this.analysisResult,
    this.initialPlay = true,
    this.maxVideoHeight,
    this.seekNotifier,
  });

  final XFile? videoFile;
  final String? videoUrl;
  final PoseAnalysisResult? analysisResult;
  final bool initialPlay;
  final double? maxVideoHeight;
  final ValueListenable<VideoSeekRequest?>? seekNotifier;

  @override
  State<VideoAnalysisPlayer> createState() => _VideoAnalysisPlayerState();
}

class _VideoAnalysisPlayerState extends State<VideoAnalysisPlayer>
    with SingleTickerProviderStateMixin {
  VideoPlayerController? _controller;
  late final Ticker _syncTicker;
  final Stopwatch _playbackClock = Stopwatch();
  final ValueNotifier<FramePose?> _currentPoseNotifier = ValueNotifier(null);

  bool _isInitialized = false;
  bool _hasError = false;
  bool _isSourceMissing = false;
  bool _showSkeleton = true;
  final bool _showAngles = true;
  double _playbackSpeed = 1.0;
  double? _dragPositionMs;
  int _lastHandledSeekSeq = -1;

  double _anchorVideoMs = 0;
  int _anchorClockMicros = 0;
  int _lastReportedVideoMs = -1;
  bool _wasPlaying = false;

  @override
  void initState() {
    super.initState();
    _syncTicker = createTicker(_onSyncTick);
    _playbackClock.start();
    widget.seekNotifier?.addListener(_onSeekRequested);
    _initPlayer();
  }

  @override
  void didUpdateWidget(covariant VideoAnalysisPlayer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.seekNotifier != widget.seekNotifier) {
      oldWidget.seekNotifier?.removeListener(_onSeekRequested);
      widget.seekNotifier?.addListener(_onSeekRequested);
    }
    if (oldWidget.videoFile?.path != widget.videoFile?.path ||
        oldWidget.videoUrl != widget.videoUrl) {
      _disposeController();
      _isInitialized = false;
      _hasError = false;
      _isSourceMissing = false;
      _initPlayer();
      return;
    }
    if (oldWidget.analysisResult != widget.analysisResult && _isInitialized) {
      _updatePoseAtMs(_estimatedVideoMs().round());
      _syncTickerState();
    }
  }

  void _disposeController() {
    final controller = _controller;
    if (controller == null) return;
    _controller = null;
    if (_isInitialized) {
      controller.removeListener(_onControllerUpdate);
    }
    try {
      controller.dispose();
    } catch (_) {}
  }

  Future<void> _initPlayer() async {
    final VideoPlayerController controller;
    if (widget.videoFile != null) {
      if (kIsWeb) {
        controller = VideoPlayerController.networkUrl(
          Uri.parse(widget.videoFile!.path),
        );
      } else {
        final file = File(widget.videoFile!.path);
        if (!file.existsSync() &&
            widget.videoUrl != null &&
            widget.videoUrl!.isNotEmpty) {
          controller = VideoPlayerController.networkUrl(
            Uri.parse(widget.videoUrl!),
          );
        } else {
          controller = VideoPlayerController.file(file);
        }
      }
    } else if (widget.videoUrl != null && widget.videoUrl!.isNotEmpty) {
      controller = VideoPlayerController.networkUrl(
        Uri.parse(widget.videoUrl!),
      );
    } else {
      if (mounted) {
        setState(() {
          _hasError = true;
          _isSourceMissing = true;
        });
      }
      return;
    }

    _controller = controller;

    try {
      await controller.initialize();
      if (!mounted || _controller != controller) {
        await controller.dispose();
        return;
      }
      controller.addListener(_onControllerUpdate);

      final pendingSeek = widget.seekNotifier?.value;
      if (pendingSeek != null && pendingSeek.seq != _lastHandledSeekSeq) {
        _lastHandledSeekSeq = pendingSeek.seq;
        await _seekToClamped(pendingSeek.position);
      }

      if (widget.initialPlay || pendingSeek != null) {
        await controller.play();
      }
      if (mounted && _controller == controller) {
        _isInitialized = true;
        final initialMs = controller.value.position.inMilliseconds;
        _lastReportedVideoMs = initialMs;
        _wasPlaying = controller.value.isPlaying;
        _anchorTo(initialMs.toDouble());
        _syncTickerState();
        setState(() {});
      }
    } catch (e) {
      debugPrint('Error initializing video player: $e');
      if (mounted && _controller == controller) {
        setState(() {
          _hasError = true;
        });
      }
    }
  }

  void _anchorTo(double videoMs) {
    _anchorVideoMs = videoMs;
    _anchorClockMicros = _playbackClock.elapsedMicroseconds;
    _updatePoseAtMs(videoMs.round());
  }

  double _estimatedVideoMs() {
    if (_dragPositionMs != null) return _dragPositionMs!;
    final controller = _controller;
    if (!_isInitialized || controller == null) return 0;
    if (!controller.value.isPlaying || controller.value.isBuffering) {
      return _anchorVideoMs;
    }

    final elapsedMs =
        (_playbackClock.elapsedMicroseconds - _anchorClockMicros) / 1000.0;
    final estimated = _anchorVideoMs + elapsedMs * _playbackSpeed;
    final durationMs = controller.value.duration.inMilliseconds.toDouble();
    if (durationMs > 0) {
      return estimated.clamp(0.0, durationMs);
    }
    return estimated < 0 ? 0 : estimated;
  }

  void _updatePoseAtMs(int timestampMs) {
    final analysis = widget.analysisResult;
    if (analysis == null) return;
    final pose = analysis.getFrameAtTimestamp(timestampMs);
    if (_currentPoseNotifier.value != pose) {
      _currentPoseNotifier.value = pose;
    }
  }

  void _onSyncTick(Duration _) {
    if (!mounted || !_isInitialized) return;
    _updatePoseAtMs(_estimatedVideoMs().round());
  }

  void _syncTickerState() {
    final controller = _controller;
    final shouldTick =
        _isInitialized &&
        controller != null &&
        widget.analysisResult != null &&
        controller.value.isPlaying &&
        !controller.value.isBuffering &&
        _dragPositionMs == null;

    if (shouldTick && !_syncTicker.isActive) {
      _syncTicker.start();
    } else if (!shouldTick && _syncTicker.isActive) {
      _syncTicker.stop();
    }
  }

  Future<void> _seekToClamped(Duration target) async {
    final controller = _controller;
    if (controller == null) return;
    final duration = controller.value.duration;
    final clamped = target < Duration.zero
        ? Duration.zero
        : (duration > Duration.zero && target > duration ? duration : target);
    final clampedMs = clamped.inMilliseconds;
    _lastReportedVideoMs = clampedMs;
    _anchorTo(clampedMs.toDouble());
    await controller.seekTo(clamped);
  }

  Future<void> _onSeekRequested() async {
    final request = widget.seekNotifier?.value;
    final controller = _controller;
    if (request == null || request.seq == _lastHandledSeekSeq) return;
    if (!_isInitialized || _hasError || controller == null) return;

    _lastHandledSeekSeq = request.seq;
    await _seekToClamped(request.position);
    if (!controller.value.isPlaying) {
      await controller.play();
    }
  }

  void _onControllerUpdate() {
    final controller = _controller;
    if (!mounted || controller == null) return;
    final value = controller.value;
    final reportedMs = value.position.inMilliseconds;
    final isPlaying = value.isPlaying;

    if (_dragPositionMs == null) {
      if (!isPlaying || !_wasPlaying || _lastReportedVideoMs < 0) {
        _lastReportedVideoMs = reportedMs;
        _anchorTo(reportedMs.toDouble());
      } else if (reportedMs != _lastReportedVideoMs) {
        final estimated = _estimatedVideoMs();
        final drift = reportedMs - estimated;
        _lastReportedVideoMs = reportedMs;
        if (drift.abs() > 60) {
          _anchorTo(reportedMs.toDouble());
        } else {
          // Gently correct minor clock drift without causing backward frame jitter.
          _anchorTo(estimated + drift * 0.35);
        }
      }
    }

    _wasPlaying = isPlaying;
    _syncTickerState();
    setState(() {});
  }

  @override
  void dispose() {
    widget.seekNotifier?.removeListener(_onSeekRequested);
    _syncTicker.dispose();
    _playbackClock.stop();
    _currentPoseNotifier.dispose();
    _disposeController();
    super.dispose();
  }

  void _togglePlayPause() {
    final controller = _controller;
    if (controller == null) return;
    setState(() {
      if (controller.value.isPlaying) {
        controller.pause();
      } else {
        if (controller.value.position >= controller.value.duration) {
          _lastReportedVideoMs = 0;
          _anchorTo(0);
          controller.seekTo(Duration.zero);
        }
        controller.play();
      }
    });
  }

  void _cycleSpeed() {
    final controller = _controller;
    if (controller == null) return;
    final speeds = [0.5, 1.0, 1.5];
    final nextIndex = (speeds.indexOf(_playbackSpeed) + 1) % speeds.length;
    _anchorTo(_estimatedVideoMs());
    setState(() {
      _playbackSpeed = speeds[nextIndex];
      controller.setPlaybackSpeed(_playbackSpeed);
    });
  }

  String _formatDuration(Duration d) {
    final minutes = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final seconds = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$minutes:$seconds';
  }

  @override
  Widget build(BuildContext context) {
    if (_hasError) {
      final errorTitle = _isSourceMissing
          ? context.tr('analysis.videoRemoteUnavailableTitle')
          : context.tr('analysis.videoPlaybackErrorTitle');
      final errorDesc = _isSourceMissing
          ? context.tr('analysis.videoRemoteUnavailableDesc')
          : context.tr('analysis.videoPlaybackErrorDesc');
      return FCard(
        child: SizedBox(
          height: 240,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: context.theme.colors.muted,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      FLucideIcons.videoOff,
                      size: 28,
                      color: context.theme.colors.mutedForeground,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Text(
                    errorTitle,
                    textAlign: TextAlign.center,
                    style: context.theme.typography.body.md.copyWith(
                      fontWeight: FontWeight.w600,
                      color: context.theme.colors.foreground,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    errorDesc,
                    textAlign: TextAlign.center,
                    style: context.theme.typography.body.sm.copyWith(
                      color: context.theme.colors.mutedForeground,
                      height: 1.4,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ).animate().fadeIn(duration: 250.ms).slideY(begin: 0.03);
    }

    final controller = _controller;
    if (!_isInitialized || controller == null) {
      return Container(
        height: 280,
        decoration: BoxDecoration(
          color: Colors.black,
          borderRadius: BorderRadius.circular(16),
        ),
        child: const Center(
          child: CircularProgressIndicator(color: Colors.white),
        ),
      );
    }

    final videoSize = controller.value.size;
    final isPlaying = controller.value.isPlaying;
    final position = controller.value.position;
    final duration = controller.value.duration;
    final displayPosition = _dragPositionMs != null
        ? Duration(milliseconds: _dragPositionMs!.toInt())
        : position;

    Widget videoContent = ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        color: Colors.black,
        child: AspectRatio(
          aspectRatio: controller.value.aspectRatio > 0
              ? controller.value.aspectRatio
              : 16 / 9,
          child: Stack(
            fit: StackFit.expand,
            children: [
              // Video stream
              VideoPlayer(controller),

              // Edge Rendering Skeleton Overlay (only when analysis result is present)
              if (widget.analysisResult != null)
                Positioned.fill(
                  child: ValueListenableBuilder<FramePose?>(
                    valueListenable: _currentPoseNotifier,
                    builder: (context, pose, _) => CustomPaint(
                      painter: MediaPipeSkeletonPainter(
                        framePose: pose,
                        videoOriginalSize: videoSize,
                        showSkeleton: _showSkeleton,
                        showJoints: true,
                        showAngles: _showAngles,
                      ),
                    ),
                  ),
                ),

              // Tap to toggle play/pause directly on video
              Positioned.fill(
                child: GestureDetector(
                  behavior: HitTestBehavior.translucent,
                  onTap: _togglePlayPause,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    if (widget.maxVideoHeight != null) {
      videoContent = Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: widget.maxVideoHeight!),
          child: videoContent,
        ),
      );
    }

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Video viewport
        videoContent,

        const SizedBox(height: 10),

        // Timeline Slider
        SliderTheme(
          data: SliderTheme.of(context).copyWith(
            trackHeight: 3.5,
            thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.5),
            overlayShape: const RoundSliderOverlayShape(overlayRadius: 14),
            activeTrackColor: context.theme.colors.primary,
            inactiveTrackColor: context.theme.colors.muted,
            thumbColor: context.theme.colors.primary,
          ),
          child: Slider(
            min: 0,
            max: duration.inMilliseconds.toDouble() > 0
                ? duration.inMilliseconds.toDouble()
                : 1.0,
            value: (_dragPositionMs ?? position.inMilliseconds.toDouble())
                .clamp(
                  0,
                  duration.inMilliseconds.toDouble() > 0
                      ? duration.inMilliseconds.toDouble()
                      : 1.0,
                ),
            onChangeStart: (val) {
              setState(() {
                _dragPositionMs = val;
              });
              _syncTickerState();
              _anchorTo(val);
            },
            onChanged: (val) {
              setState(() {
                _dragPositionMs = val;
              });
              _anchorTo(val);
              controller.seekTo(Duration(milliseconds: val.toInt()));
            },
            onChangeEnd: (val) {
              _lastReportedVideoMs = val.round();
              _anchorTo(val);
              controller.seekTo(Duration(milliseconds: val.toInt()));
              setState(() {
                _dragPositionMs = null;
              });
              _syncTickerState();
            },
          ),
        ),

        // Controls bar: Play/Pause, timestamps, speed, Skeleton toggle (if analyzed)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6),
          child: Row(
            children: [
              // Play / Pause button
              GestureDetector(
                onTap: _togglePlayPause,
                child: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: context.theme.colors.muted,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    isPlaying ? FLucideIcons.pause : FLucideIcons.play,
                    size: 18,
                    color: context.theme.colors.primary,
                  ),
                ),
              ),

              const SizedBox(width: 10),

              // Time indicator
              Text(
                '${_formatDuration(displayPosition)} / ${_formatDuration(duration)}',
                style: context.theme.typography.body.xs.copyWith(
                  fontWeight: FontWeight.w500,
                  color: context.theme.colors.mutedForeground,
                ),
              ),

              const Spacer(),

              // Speed selector
              GestureDetector(
                onTap: _cycleSpeed,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: context.theme.colors.muted,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Text(
                    '${_playbackSpeed}x',
                    style: context.theme.typography.body.xs.copyWith(
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),

              // Skeleton toggle button (only shown when analysisResult is present)
              if (widget.analysisResult != null) ...[
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () {
                    setState(() {
                      _showSkeleton = !_showSkeleton;
                    });
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: _showSkeleton
                          ? context.theme.colors.primary.withValues(alpha: 0.15)
                          : context.theme.colors.muted,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: _showSkeleton
                            ? context.theme.colors.primary
                            : Colors.transparent,
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          FLucideIcons.personStanding,
                          size: 14,
                          color: _showSkeleton
                              ? context.theme.colors.primary
                              : context.theme.colors.mutedForeground,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          context.tr('analysis.skeletonToggle'),
                          style: context.theme.typography.body.xs.copyWith(
                            fontWeight: FontWeight.w600,
                            color: _showSkeleton
                                ? context.theme.colors.primary
                                : context.theme.colors.mutedForeground,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}
