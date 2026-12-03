// @date 2026-11-21
// @file analysis_results_view.dart
// @brief Screen presenting complete analysis results across 3 tabs (Video, Advice, Statistics).
// @project Ascension
// @author Nicolas TORO <nicolas.toro@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
import 'package:flutter/material.dart';
import 'package:forui/forui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile/core/l10n/app_localizations.dart';
import 'package:mobile/features/analysis/domain/entities/pose_landmarks.dart';
import 'package:mobile/features/analysis/presentation/widgets/analysis_advice_tab.dart';
import 'package:mobile/features/analysis/presentation/widgets/analysis_statistics_tab.dart';
import 'package:mobile/features/analysis/presentation/widgets/video_analysis_player.dart';
import 'package:mobile/features/analysis/presentation/widgets/video_skeleton_tab.dart';

class AnalysisResultsView extends StatefulWidget {
  const AnalysisResultsView({
    super.key,
    this.videoFile,
    this.videoUrl,
    required this.analysisResult,
    this.adviceError,
    this.isRetryingAdvice = false,
    this.onRetryAdvice,
  });

  final XFile? videoFile;
  final String? videoUrl;
  final PoseAnalysisResult analysisResult;
  final String? adviceError;
  final bool isRetryingAdvice;
  final VoidCallback? onRetryAdvice;

  @override
  State<AnalysisResultsView> createState() => _AnalysisResultsViewState();
}

class _AnalysisResultsViewState extends State<AnalysisResultsView>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final ValueNotifier<VideoSeekRequest?> _seekNotifier = ValueNotifier(null);
  int _seekSeq = 0;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 3, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _seekNotifier.dispose();
    super.dispose();
  }

  void _jumpToVideoTimestamp(Duration position) {
    _seekSeq++;
    _seekNotifier.value = (position: position, seq: _seekSeq);
    _tabController.animateTo(0);
  }

  Widget _buildTab(IconData icon, String label, double minHeight) {
    return SizedBox(
      height: minHeight,
      child: Center(
        child: FittedBox(
          fit: BoxFit.scaleDown,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 15),
              const SizedBox(width: 5),
              Text(label, maxLines: 1, softWrap: false),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = context.theme;
    final tabsStyle = theme.tabsStyle;

    return Material(
      color: Colors.transparent,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
            child: DecoratedBox(
              decoration: tabsStyle.decoration,
              child: TabBar(
                controller: _tabController,
                tabAlignment: TabAlignment.fill,
                padding: tabsStyle.padding,
                labelPadding: const EdgeInsets.symmetric(horizontal: 6),
                indicator: tabsStyle.indicatorDecoration,
                indicatorSize: TabBarIndicatorSize.tab,
                dividerColor: Colors.transparent,
                labelStyle: tabsStyle.labelTextStyle.resolve({
                  context.platformVariant,
                  FTabVariant.selected,
                }),
                unselectedLabelStyle: tabsStyle.labelTextStyle.resolve({
                  context.platformVariant,
                }),
                overlayColor: const WidgetStatePropertyAll(Colors.transparent),
                splashFactory: NoSplash.splashFactory,
                tabs: [
                  _buildTab(
                    FLucideIcons.video,
                    context.tr('analysis.tabVideo'),
                    tabsStyle.minHeight,
                  ),
                  _buildTab(
                    FLucideIcons.sparkles,
                    context.tr('analysis.tabAdvice'),
                    tabsStyle.minHeight,
                  ),
                  _buildTab(
                    FLucideIcons.barChart3,
                    context.tr('analysis.tabStats'),
                    tabsStyle.minHeight,
                  ),
                ],
              ),
            ),
          ),
          SizedBox(height: tabsStyle.spacing),
          Expanded(
            child: TabBarView(
              controller: _tabController,
              physics: const BouncingScrollPhysics(),
              children: [
                VideoSkeletonTab(
                  videoFile: widget.videoFile,
                  videoUrl: widget.videoUrl,
                  analysisResult: widget.analysisResult,
                  seekNotifier: _seekNotifier,
                ),
                AnalysisAdviceTab(
                  advice: widget.analysisResult.advice,
                  analysisResult: widget.analysisResult,
                  onTimecodeTap: _jumpToVideoTimestamp,
                  adviceError: widget.adviceError,
                  isRetrying: widget.isRetryingAdvice,
                  onRetry: widget.onRetryAdvice,
                ),
                AnalysisStatisticsTab(analysisResult: widget.analysisResult),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
