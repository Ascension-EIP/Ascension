// @date 2026-11-21
// @file analysis_statistics_tab.dart
// @brief Tab presenting detailed biomechanical climbing statistics.
// @project Ascension
// @author Nicolas TORO <nicolas.toro@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:forui/forui.dart';
import 'package:mobile/core/l10n/app_localizations.dart';
import 'package:mobile/features/analysis/domain/entities/pose_landmarks.dart';

class AnalysisStatisticsTab extends StatelessWidget {
  const AnalysisStatisticsTab({super.key, required this.analysisResult});

  final PoseAnalysisResult analysisResult;

  @override
  Widget build(BuildContext context) {
    final metrics = analysisResult.metrics;
    // final detectionRate = metrics?.poseDetectionRate;
    // final durationMs = metrics?.durationMs;
    final hasAvgArmExt = metrics?.avgArmExtension?.hasAny ?? false;
    final hasBentArmRatio = metrics?.bentArmRatio?.hasAny ?? false;
    final hasArmPosture = hasAvgArmExt || hasBentArmRatio;

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Core KPIs Overview Grid (temporarily hidden)
          // Row(
          //   children: [
          //     Expanded(
          //       child: _buildMetricCard(
          //         context,
          //         icon: FLucideIcons.scan,
          //         title: context.tr('analysis.statPoseRate'),
          //         value: detectionRate != null
          //             ? '${(detectionRate * 100).toStringAsFixed(1)}%'
          //             : '—',
          //         subtitle: context.tr('analysis.statFramesCaptured', {
          //           'count': '${analysisResult.frames.length}',
          //         }),
          //         accentColor: const Color(0xFF00E5FF),
          //       ),
          //     ),
          //     const SizedBox(width: 12),
          //     Expanded(
          //       child: _buildMetricCard(
          //         context,
          //         icon: FLucideIcons.timer,
          //         title: context.tr('analysis.statDuration'),
          //         value: durationMs != null
          //             ? '${(durationMs / 1000.0).toStringAsFixed(1)}s'
          //             : '—',
          //         subtitle: context.tr('analysis.statFpsStandard', {
          //           'fps': analysisResult.fps.toStringAsFixed(0),
          //         }),
          //         accentColor: const Color(0xFFFFD600),
          //       ),
          //     ),
          //   ],
          // ).animate().fadeIn(duration: 250.ms).slideY(begin: 0.05),

          if (hasArmPosture) ...[
            const SizedBox(height: 14),

            // 2. Arm Extension & Bent Arm Ratio Cards
            FCard(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              FLucideIcons.dumbbell,
                              size: 18,
                              color: context.theme.colors.primary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              context.tr('analysis.statArmPostureTitle'),
                              style: context.theme.typography.body.md.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        if (hasAvgArmExt) ...[
                          const SizedBox(height: 14),

                          // Avg Arm Extension
                          Text(
                            context.tr('analysis.statAvgArmExt'),
                            style: context.theme.typography.body.sm.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 8),
                          _buildSideProgressRow(
                            context,
                            leftValue: metrics?.avgArmExtension?.left,
                            rightValue: metrics?.avgArmExtension?.right,
                          ),
                        ],
                        if (hasAvgArmExt && hasBentArmRatio) ...[
                          const SizedBox(height: 16),
                          const Divider(height: 1),
                        ],
                        if (hasBentArmRatio) ...[
                          const SizedBox(height: 16),

                          // Bent Arm Ratio
                          Row(
                            children: [
                              Text(
                                context.tr('analysis.statBentArmRatio'),
                                style: context.theme.typography.body.sm
                                    .copyWith(fontWeight: FontWeight.w600),
                              ),
                              const Spacer(),
                              FBadge(
                                variant: FBadgeVariant.secondary,
                                child: Text(
                                  context.tr('analysis.statLowerIsBetter'),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Text(
                            context.tr('analysis.statBentArmDesc'),
                            style: context.theme.typography.body.xs.copyWith(
                              color: context.theme.colors.mutedForeground,
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 10),
                          _buildSideProgressRow(
                            context,
                            leftValue: metrics?.bentArmRatio?.left,
                            rightValue: metrics?.bentArmRatio?.right,
                            isWarningMetric: true,
                          ),
                        ],
                      ],
                    ),
                  ),
                )
                .animate()
                .fadeIn(duration: 250.ms, delay: 50.ms)
                .slideY(begin: 0.05),
          ],

          // 3. Average Limb Speeds
          if (metrics?.avgSpeed != null && metrics!.avgSpeed!.isNotEmpty) ...[
            const SizedBox(height: 14),
            FCard(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(
                              FLucideIcons.gauge,
                              size: 18,
                              color: context.theme.colors.primary,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              context.tr('analysis.statLimbSpeeds'),
                              style: context.theme.typography.body.md.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          context.tr('analysis.statLimbSpeedsUnitDesc'),
                          style: context.theme.typography.body.xs.copyWith(
                            color: context.theme.colors.mutedForeground,
                          ),
                        ),
                        const SizedBox(height: 14),
                        for (final entry in _sortedAvgSpeedEntries(
                          metrics.avgSpeed!,
                        )) ...[
                          Row(
                            children: [
                              Text(
                                _translateLimbName(context, entry.key),
                                style: context.theme.typography.body.sm
                                    .copyWith(fontWeight: FontWeight.w500),
                              ),
                              const Spacer(),
                              Text(
                                context.tr('analysis.statSpeedUnit', {
                                  'value': entry.value.toStringAsFixed(2),
                                }),
                                style: context.theme.typography.body.sm
                                    .copyWith(fontWeight: FontWeight.bold),
                              ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          ClipRRect(
                            borderRadius: BorderRadius.circular(4),
                            child: LinearProgressIndicator(
                              value: (entry.value / 3.0).clamp(0.0, 1.0),
                              minHeight: 6,
                              backgroundColor: context.theme.colors.muted,
                              valueColor: AlwaysStoppedAnimation(
                                context.theme.colors.primary,
                              ),
                            ),
                          ),
                          const SizedBox(height: 10),
                        ],
                      ],
                    ),
                  ),
                )
                .animate()
                .fadeIn(duration: 250.ms, delay: 100.ms)
                .slideY(begin: 0.05),
          ],

          const SizedBox(height: 14),

          // 4. Movement Dynamics (Movements & Pauses)
          FCard(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        FLucideIcons.footprints,
                        size: 18,
                        color: context.theme.colors.primary,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        context.tr('analysis.statMovementsAndPauses'),
                        style: context.theme.typography.body.md.copyWith(
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: context.theme.colors.muted,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${analysisResult.movements.length}',
                                style: context.theme.typography.display.md
                                    .copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: context.theme.colors.primary,
                                    ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                context.tr('analysis.statMovementsCount'),
                                style: context.theme.typography.body.xs
                                    .copyWith(
                                      color:
                                          context.theme.colors.mutedForeground,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Container(
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: context.theme.colors.muted,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${analysisResult.pauses.length}',
                                style: context.theme.typography.display.md
                                    .copyWith(
                                      fontWeight: FontWeight.bold,
                                      color: const Color(0xFFFFD600),
                                    ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                context.tr('analysis.statPausesCount'),
                                style: context.theme.typography.body.xs
                                    .copyWith(
                                      color:
                                          context.theme.colors.mutedForeground,
                                    ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (analysisResult.pauses.isNotEmpty) ...[
                    const SizedBox(height: 16),
                    Text(
                      context.tr('analysis.statDetectedPauses'),
                      style: context.theme.typography.body.xs.copyWith(
                        fontWeight: FontWeight.bold,
                        color: context.theme.colors.mutedForeground,
                      ),
                    ),
                    const SizedBox(height: 6),
                    for (int i = 0; i < analysisResult.pauses.length; i++) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 3),
                        child: Row(
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: const BoxDecoration(
                                color: Color(0xFFFFD600),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              context.tr('analysis.statPauseItem', {
                                'index': '${i + 1}',
                                'duration':
                                    (analysisResult.pauses[i].durationMs /
                                            1000.0)
                                        .toStringAsFixed(1),
                              }),
                              style: context.theme.typography.body.xs.copyWith(
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const Spacer(),
                            Text(
                              '${(analysisResult.pauses[i].startMs / 1000.0).toStringAsFixed(1)}s → ${(analysisResult.pauses[i].endMs / 1000.0).toStringAsFixed(1)}s',
                              style: context.theme.typography.body.xs.copyWith(
                                color: context.theme.colors.mutedForeground,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ).animate().fadeIn(duration: 250.ms, delay: 150.ms).slideY(begin: 0.05),
        ],
      ),
    );
  }

  // Widget _buildMetricCard(
  //   BuildContext context, {
  //   required IconData icon,
  //   required String title,
  //   required String value,
  //   required String subtitle,
  //   required Color accentColor,
  // }) {
  //   return FCard(
  //     child: Padding(
  //       padding: const EdgeInsets.all(14),
  //       child: Column(
  //         crossAxisAlignment: CrossAxisAlignment.start,
  //         children: [
  //           Row(
  //             children: [
  //               Icon(icon, size: 18, color: accentColor),
  //               const Spacer(),
  //             ],
  //           ),
  //           const SizedBox(height: 10),
  //           Text(
  //             value,
  //             style: context.theme.typography.display.sm.copyWith(
  //               fontWeight: FontWeight.bold,
  //             ),
  //           ),
  //           const SizedBox(height: 2),
  //           Text(
  //             title,
  //             style: context.theme.typography.body.xs.copyWith(
  //               fontWeight: FontWeight.w600,
  //             ),
  //           ),
  //           const SizedBox(height: 2),
  //           Text(
  //             subtitle,
  //             style: context.theme.typography.body.xs.copyWith(
  //               color: context.theme.colors.mutedForeground,
  //               fontSize: 10,
  //             ),
  //           ),
  //         ],
  //       ),
  //     ),
  //   );
  // }

  Widget _buildSideProgressRow(
    BuildContext context, {
    required double? leftValue,
    required double? rightValue,
    bool isWarningMetric = false,
  }) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    context.tr('analysis.statArmLeft'),
                    style: context.theme.typography.body.xs.copyWith(
                      color: context.theme.colors.mutedForeground,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    leftValue != null
                        ? '${(leftValue * 100).toStringAsFixed(0)}%'
                        : '—',
                    style: context.theme.typography.body.xs.copyWith(
                      fontWeight: FontWeight.bold,
                      color: leftValue == null
                          ? context.theme.colors.mutedForeground
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: leftValue != null ? leftValue.clamp(0.0, 1.0) : 0.0,
                  minHeight: 6,
                  backgroundColor: context.theme.colors.muted,
                  valueColor: AlwaysStoppedAnimation(
                    leftValue == null
                        ? context.theme.colors.muted
                        : isWarningMetric
                        ? (leftValue > 0.5
                              ? context.theme.colors.destructive
                              : const Color(0xFFFFD600))
                        : const Color(0xFF00E5FF),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Text(
                    context.tr('analysis.statArmRight'),
                    style: context.theme.typography.body.xs.copyWith(
                      color: context.theme.colors.mutedForeground,
                    ),
                  ),
                  const Spacer(),
                  Text(
                    rightValue != null
                        ? '${(rightValue * 100).toStringAsFixed(0)}%'
                        : '—',
                    style: context.theme.typography.body.xs.copyWith(
                      fontWeight: FontWeight.bold,
                      color: rightValue == null
                          ? context.theme.colors.mutedForeground
                          : null,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: rightValue != null ? rightValue.clamp(0.0, 1.0) : 0.0,
                  minHeight: 6,
                  backgroundColor: context.theme.colors.muted,
                  valueColor: AlwaysStoppedAnimation(
                    rightValue == null
                        ? context.theme.colors.muted
                        : isWarningMetric
                        ? (rightValue > 0.5
                              ? context.theme.colors.destructive
                              : const Color(0xFFFFD600))
                        : const Color(0xFF8C52FF),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<MapEntry<String, double>> _sortedAvgSpeedEntries(
    Map<String, double> avgSpeed,
  ) {
    final entries = avgSpeed.entries.toList();
    entries.sort((a, b) {
      final orderCompare = _limbSortOrder(a.key)
          .compareTo(_limbSortOrder(b.key));
      return orderCompare != 0 ? orderCompare : a.key.compareTo(b.key);
    });
    return entries;
  }

  int _limbSortOrder(String limb) {
    switch (limb.toLowerCase()) {
      case 'left_wrist':
      case 'left_hand':
        return 0;
      case 'right_wrist':
      case 'right_hand':
        return 1;
      case 'left_ankle':
      case 'left_foot':
        return 2;
      case 'right_ankle':
      case 'right_foot':
        return 3;
      default:
        return 4;
    }
  }

  String _translateLimbName(BuildContext context, String limb) {
    switch (limb.toLowerCase()) {
      case 'left_wrist':
      case 'left_hand':
        return context.tr('bodyZone.left_hand');
      case 'right_wrist':
      case 'right_hand':
        return context.tr('bodyZone.right_hand');
      case 'left_ankle':
      case 'left_foot':
        return context.tr('bodyZone.left_foot');
      case 'right_ankle':
      case 'right_foot':
        return context.tr('bodyZone.right_foot');
      default:
        return context.trOrNull('bodyZone.${limb.toLowerCase()}') ??
            limb.replaceAll('_', ' ');
    }
  }
}
