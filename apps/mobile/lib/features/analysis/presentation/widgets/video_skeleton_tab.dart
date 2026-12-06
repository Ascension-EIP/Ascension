// @date 2026-11-21
// @file video_skeleton_tab.dart
// @brief Tab displaying video playback with synchronized MediaPipe skeleton edge rendering.
// @project Ascension
// @author Nicolas TORO <nicolas.toro@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile/features/analysis/domain/entities/pose_landmarks.dart';
import 'package:mobile/features/analysis/presentation/widgets/video_analysis_player.dart';

class VideoSkeletonTab extends StatefulWidget {
  const VideoSkeletonTab({
    super.key,
    this.videoFile,
    this.videoUrl,
    required this.analysisResult,
    this.seekNotifier,
  });

  final XFile? videoFile;
  final String? videoUrl;
  final PoseAnalysisResult analysisResult;
  final ValueListenable<VideoSeekRequest?>? seekNotifier;

  @override
  State<VideoSkeletonTab> createState() => _VideoSkeletonTabState();
}

class _VideoSkeletonTabState extends State<VideoSkeletonTab>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: VideoAnalysisPlayer(
        videoFile: widget.videoFile,
        videoUrl: widget.videoUrl,
        analysisResult: widget.analysisResult,
        seekNotifier: widget.seekNotifier,
      ),
    );
  }
}
