// @date 2026-12-07
// @file history_action_sheets.dart
// @brief Reusable Forui bottom sheets and confirmation dialogs for session & analysis actions.
// @project Ascension
// @copyright (c) 2026 Ascension
// @status done
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/core/l10n/app_localizations.dart';
import 'package:mobile/core/l10n/locale_provider.dart';
import 'package:mobile/core/utils/result.dart';
import 'package:mobile/features/analysis/data/models/analysis_model.dart';
import 'package:mobile/features/analysis/data/repositories/analysis_repository_impl.dart';
import 'package:mobile/features/analysis/presentation/controllers/pose_analysis_controller.dart';
import 'package:mobile/features/climb_session/domain/entities/climb_session.dart';
import 'package:mobile/features/climb_session/presentation/controllers/climb_session_controller.dart';
import 'package:mobile/routing/routes.dart';

enum _AnalysisSheetAction { reanalyze, delete }

enum _SessionSheetAction { delete }

/// Shows a slide-up bottom sheet with actions (Re-analyze, Delete) for an analysis.
Future<void> showAnalysisActionsSheet({
  required BuildContext context,
  required WidgetRef ref,
  required ClimbAnalysisSummary analysis,
  VoidCallback? onDeleted,
  void Function(ClimbAnalysisSummary newAnalysis)? onReanalyzed,
}) async {
  final isPendingUpload = ClimbSessionController.isPendingUploadId(analysis.id);

  final action = await showFSheet<_AnalysisSheetAction>(
    context: context,
    side: FLayout.btt,
    useRootNavigator: true,
    barrierDismissible: true,
    draggable: true,
    builder: (sheetContext) => _BottomActionSheetContainer(
      title: sheetContext.tr(analysis.title),
      child: FTileGroup(
        children: [
          if (!isPendingUpload)
            FTile(
              prefix: const Icon(FLucideIcons.rotateCcw, size: 18),
              title: Text(sheetContext.tr('sessions.reanalyzeAction')),
              onPress: () =>
                  Navigator.of(sheetContext)
                      .pop(_AnalysisSheetAction.reanalyze),
            ),
          FTile(
            prefix: Icon(
              FLucideIcons.trash2,
              size: 18,
              color: sheetContext.theme.colors.destructive,
            ),
            title: Text(
              sheetContext.tr('sessions.deleteAnalysisAction'),
              style: TextStyle(color: sheetContext.theme.colors.destructive),
            ),
            onPress: () =>
                Navigator.of(sheetContext).pop(_AnalysisSheetAction.delete),
          ),
        ],
      ),
    ),
  );

  if (!context.mounted || action == null) return;

  switch (action) {
    case _AnalysisSheetAction.reanalyze:
      await _reanalyze(
        context: context,
        ref: ref,
        analysis: analysis,
        onReanalyzed: onReanalyzed,
      );
    case _AnalysisSheetAction.delete:
      await _confirmAndDeleteAnalysis(
        context: context,
        ref: ref,
        analysis: analysis,
        onDeleted: onDeleted,
      );
  }
}

/// Shows a slide-up bottom sheet with the Delete action for a climbing session.
Future<void> showSessionActionsSheet({
  required BuildContext context,
  required WidgetRef ref,
  required ClimbSession session,
  VoidCallback? onDeleted,
}) async {
  final action = await showFSheet<_SessionSheetAction>(
    context: context,
    side: FLayout.btt,
    useRootNavigator: true,
    barrierDismissible: true,
    draggable: true,
    builder: (sheetContext) => _BottomActionSheetContainer(
      title: sheetContext.tr(session.name),
      child: FTileGroup(
        children: [
          FTile(
            prefix: Icon(
              FLucideIcons.trash2,
              size: 18,
              color: sheetContext.theme.colors.destructive,
            ),
            title: Text(
              sheetContext.tr('sessions.deleteSessionAction'),
              style: TextStyle(color: sheetContext.theme.colors.destructive),
            ),
            onPress: () =>
                Navigator.of(sheetContext).pop(_SessionSheetAction.delete),
          ),
        ],
      ),
    ),
  );

  if (!context.mounted || action != _SessionSheetAction.delete) return;

  final confirmed = await _showConfirmDeleteDialog(
    context: context,
    title: context.tr('sessions.deleteSessionConfirmTitle'),
    body: context.tr('sessions.deleteSessionConfirmBody'),
  );
  if (confirmed != true || !context.mounted) return;

  final deleted = await ref
      .read(climbSessionControllerProvider.notifier)
      .deleteSession(session.id, deleteAnalyses: true);

  if (!context.mounted) return;
  if (deleted) {
    onDeleted?.call();
  } else {
    final err =
        ref.read(climbSessionControllerProvider).errorMessage ??
        context.tr('errors.unexpected');
    await _showErrorDialog(context: context, message: err);
  }
}

Future<void> _reanalyze({
  required BuildContext context,
  required WidgetRef ref,
  required ClimbAnalysisSummary analysis,
  void Function(ClimbAnalysisSummary newAnalysis)? onReanalyzed,
}) async {
  final repo = ref.read(analysisRepositoryProvider);
  final l10n = ref.read(appLocalizationsProvider);

  String? videoId = analysis.videoId;
  if (videoId == null || videoId.isEmpty) {
    final fetchRes = await repo.getAnalysis(analysis.id);
    if (fetchRes is Success<AnalysisResponseModel> &&
        fetchRes.data.videoId.isNotEmpty) {
      videoId = fetchRes.data.videoId;
    }
  }

  if (!context.mounted) return;

  if (videoId == null || videoId.isEmpty) {
    await _showErrorDialog(
      context: context,
      message: context.tr('sessions.reanalyzeUnavailable'),
    );
    return;
  }

  // `analyses.video_id` has a UNIQUE constraint in Postgres, so delete the previous
  // analysis row first (the underlying video record & S3 object remain untouched).
  final deleteRes = await repo.deleteAnalysis(analysis.id);
  if (!context.mounted) return;

  final isNotFound =
      deleteRes is Error &&
      (deleteRes.failure.params['status'] == '404' ||
          deleteRes.failure.message.contains('404') ||
          deleteRes.failure.message.toLowerCase().contains('not found'));

  if (deleteRes is Error && !isNotFound) {
    await _showErrorDialog(
      context: context,
      message: deleteRes.failure.localizedMessage(l10n),
    );
    return;
  }

  final triggerRes = await repo.triggerAnalysis(
    videoId: videoId,
    type: analysis.type.apiValue,
    visibility: 'private',
  );
  if (!context.mounted) return;

  switch (triggerRes) {
    case Success(:final data):
      final newSummary = ClimbAnalysisSummary(
        id: data.id,
        title: analysis.title,
        type: analysis.type,
        status: AnalysisStatus.inProgress,
        createdAt: data.startedAt ?? DateTime.now(),
        videoId: videoId,
        climbingSessionId: analysis.climbingSessionId,
        progressPercentage: data.progress,
        startedAt: data.startedAt,
      );
      ref
          .read(climbSessionControllerProvider.notifier)
          .replaceAnalysisId(oldId: analysis.id, updated: newSummary);
      onReanalyzed?.call(newSummary);

      await context.pushNamed(
        AppRoute.analysisDetail.name,
        pathParameters: {'id': newSummary.id},
        extra: newSummary,
      );
    case Error(:final failure):
      await _showErrorDialog(
        context: context,
        message: failure.localizedMessage(l10n),
      );
  }
}

Future<void> _confirmAndDeleteAnalysis({
  required BuildContext context,
  required WidgetRef ref,
  required ClimbAnalysisSummary analysis,
  VoidCallback? onDeleted,
}) async {
  final confirmed = await _showConfirmDeleteDialog(
    context: context,
    title: context.tr('sessions.deleteAnalysisConfirmTitle'),
    body: context.tr('sessions.deleteAnalysisConfirmBody'),
  );
  if (confirmed != true || !context.mounted) return;

  // Cancel active upload if the user deletes an in-flight pending upload
  final poseState = ref.read(poseAnalysisControllerProvider);
  if (ClimbSessionController.isPendingUploadId(analysis.id) &&
      poseState.trackingAnalysisId == analysis.id) {
    ref.read(poseAnalysisControllerProvider.notifier).cancelPreview();
  }

  final deleted = await ref
      .read(climbSessionControllerProvider.notifier)
      .deleteAnalysis(analysis.id);

  if (!context.mounted) return;
  if (deleted) {
    onDeleted?.call();
  } else {
    final err =
        ref.read(climbSessionControllerProvider).errorMessage ??
        context.tr('errors.unexpected');
    await _showErrorDialog(context: context, message: err);
  }
}

Future<bool?> _showConfirmDeleteDialog({
  required BuildContext context,
  required String title,
  required String body,
}) {
  return showFDialog<bool>(
    context: context,
    builder: (dialogContext, style, animation) => FDialog(
      animation: animation,
      builder: (dialogContext, dialogStyle) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: dialogStyle.titleTextStyle),
            const SizedBox(height: 12),
            Text(body, style: dialogStyle.bodyTextStyle),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                FButton(
                  variant: FButtonVariant.outline,
                  onPress: () => Navigator.of(dialogContext).pop(false),
                  child: Text(dialogContext.tr('common.cancel')),
                ),
                const SizedBox(width: 12),
                FButton(
                  variant: FButtonVariant.destructive,
                  onPress: () => Navigator.of(dialogContext).pop(true),
                  child: Text(dialogContext.tr('common.delete')),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

Future<void> _showErrorDialog({
  required BuildContext context,
  required String message,
}) {
  return showFDialog<void>(
    context: context,
    builder: (dialogContext, style, animation) => FDialog(
      animation: animation,
      builder: (dialogContext, dialogStyle) => Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              dialogContext.tr('common.error'),
              style: dialogStyle.titleTextStyle,
            ),
            const SizedBox(height: 12),
            Text(message, style: dialogStyle.bodyTextStyle),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                FButton(
                  onPress: () => Navigator.of(dialogContext).pop(),
                  child: Text(dialogContext.tr('common.ok')),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

class _BottomActionSheetContainer extends StatelessWidget {
  const _BottomActionSheetContainer({required this.title, required this.child});

  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: context.theme.colors.background,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
        border: Border(top: BorderSide(color: context.theme.colors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: context.theme.colors.border,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 14),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  title,
                  style: context.theme.typography.body.sm.copyWith(
                    fontWeight: FontWeight.bold,
                    color: context.theme.colors.mutedForeground,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              const SizedBox(height: 12),
              child,
            ],
          ),
        ),
      ),
    );
  }
}
