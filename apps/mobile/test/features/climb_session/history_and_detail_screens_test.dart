// @date 2026-12-07
// @file history_and_detail_screens_test.dart
// @brief Widget tests for SessionsScreen capping/See All, AllSessionsScreen, AllAnalysesScreen, SessionDetailScreen, and AnalysisDetailScreen.
// @project Ascension
// @copyright (c) 2026 Ascension
// @status done
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile/app/app_theme.dart';
import 'package:mobile/core/errors/failures.dart';
import 'package:mobile/core/l10n/app_localizations.dart';
import 'package:mobile/core/storage/local_storage_service.dart';
import 'package:mobile/core/utils/result.dart';
import 'package:mobile/features/analysis/data/models/analysis_model.dart';
import 'package:mobile/features/analysis/data/repositories/analysis_repository_impl.dart';
import 'package:mobile/features/analysis/domain/entities/pose_landmarks.dart';
import 'package:mobile/features/analysis/domain/repositories/analysis_repository.dart';
import 'package:mobile/features/analysis/presentation/controllers/pose_analysis_controller.dart';
import 'package:mobile/features/analysis/presentation/controllers/pose_analysis_state.dart';
import 'package:mobile/features/analysis/presentation/screens/analysis_detail_screen.dart';
import 'package:mobile/features/climb_session/data/repositories/climb_session_repository_impl.dart';
import 'package:mobile/features/climb_session/domain/entities/climb_session.dart';
import 'package:mobile/features/climb_session/domain/repositories/climb_session_repository.dart';
import 'package:mobile/features/climb_session/presentation/controllers/climb_session_controller.dart';
import 'package:mobile/features/climb_session/presentation/screens/all_analyses_screen.dart';
import 'package:mobile/features/climb_session/presentation/screens/all_sessions_screen.dart';
import 'package:mobile/features/climb_session/presentation/screens/edit_session_screen.dart';
import 'package:mobile/features/climb_session/presentation/screens/session_detail_screen.dart';
import 'package:mobile/features/climb_session/presentation/screens/sessions_screen.dart';
import 'package:mobile/features/climb_session/presentation/widgets/analysis_summary_card.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:skeletonizer/skeletonizer.dart';

import '../../helpers/test_helper.dart';

class _FakeAnalysisRepository implements AnalysisRepository {
  _FakeAnalysisRepository({
    required this.analysisResult,
    this.getAnalysisCompleter,
  });

  final Result<AnalysisResponseModel> analysisResult;
  final Completer<Result<AnalysisResponseModel>>? getAnalysisCompleter;
  bool downloadUrlRequested = false;
  final List<String> deletedAnalysisIds = [];
  final List<String> callLog = [];

  @override
  Future<Result<AnalysisResponseModel>> getAnalysis(String analysisId) async {
    if (getAnalysisCompleter != null) {
      return getAnalysisCompleter!.future;
    }
    return analysisResult;
  }

  @override
  Future<Result<void>> deleteAnalysis(String analysisId) async {
    deletedAnalysisIds.add(analysisId);
    callLog.add('delete:$analysisId');
    return const Success(null);
  }

  @override
  Future<Result<String>> getVideoDownloadUrl(String videoId) async {
    downloadUrlRequested = true;
    return const Error(ServerFailure('unavailable'));
  }

  @override
  Future<Result<AdviceResponseModel>> getAdviceStatus(String videoId) async =>
      const Error(ServerFailure('no advice'));

  @override
  Future<Result<AnalysisAdvice?>> getAdvice(String videoId) async =>
      const Success(null);

  @override
  Future<Result<VideoUploadUrlModel>> requestUploadUrl({
    required String contentType,
    required int size,
    String? climbingSessionId,
    String? title,
    required String visibility,
  }) async => const Error(UnexpectedFailure('unimplemented'));

  @override
  Future<Result<void>> uploadVideoToS3({
    required String uploadUrl,
    required XFile videoFile,
    required String contentType,
    void Function(int sent, int total)? onProgress,
  }) async => const Success(null);

  @override
  Future<Result<void>> notifyUploadDone(String videoId) async =>
      const Success(null);

  @override
  Future<Result<AnalysisResponseModel>> triggerAnalysis({
    required String videoId,
    required String type,
    required String visibility,
  }) async {
    callLog.add('trigger:$videoId');
    return analysisResult;
  }

  @override
  Future<Result<AdviceResponseModel>> triggerAdvice(String videoId) async =>
      const Error(ServerFailure('no advice'));

  @override
  Future<Result<AdviceResponseModel>> retryAdvice(String videoId) async =>
      const Error(ServerFailure('no advice'));
}

class _FixedPoseAnalysisController extends PoseAnalysisController {
  _FixedPoseAnalysisController(this._initialState);

  final PoseAnalysisState _initialState;

  @override
  PoseAnalysisState build() => _initialState;
}

Widget _wrapTest({
  required Widget child,
  required SharedPreferences prefs,
  ClimbSessionRepository? sessionRepo,
  AnalysisRepository? analysisRepo,
  PoseAnalysisState? poseState,
}) {
  return ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      climbSessionRepositoryProvider.overrideWithValue(
        sessionRepo ?? TestClimbSessionRepository(),
      ),
      if (analysisRepo != null)
        analysisRepositoryProvider.overrideWithValue(analysisRepo),
      if (poseState != null)
        poseAnalysisControllerProvider.overrideWith(
          () => _FixedPoseAnalysisController(poseState),
        ),
    ],
    child: MaterialApp(
      locale: const Locale('fr'),
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      builder: (context, child) => FTheme(
        data: AppTheme.dark(),
        child: Material(type: MaterialType.transparency, child: child!),
      ),
      home: child,
    ),
  );
}

void main() {
  late SharedPreferences prefs;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
  });

  group('SessionsScreen preview capping and See All buttons', () {
    testWidgets(
      'displays 2 sessions and 2 analyses without See All buttons when count is 2',
      (tester) async {
        final now = DateTime(2026, 12, 7, 14, 0);
        final repo = TestClimbSessionRepository(
          previousSessions: [
            ClimbSession(
              id: 's1',
              name: 'Session 1',
              visibility: ClimbSessionVisibility.public,
              startedAt: now.subtract(const Duration(days: 1)),
              endedAt: now
                  .subtract(const Duration(days: 1))
                  .add(const Duration(hours: 1)),
            ),
            ClimbSession(
              id: 's2',
              name: 'Session 2',
              visibility: ClimbSessionVisibility.private,
              startedAt: now.subtract(const Duration(days: 2)),
              endedAt: now
                  .subtract(const Duration(days: 2))
                  .add(const Duration(hours: 1)),
            ),
          ],
          previousAnalyses: [
            ClimbAnalysisSummary(
              id: 'a1',
              title: 'Analyse 1',
              type: AnalysisType.pose2d,
              status: AnalysisStatus.completed,
              createdAt: now.subtract(const Duration(hours: 1)),
            ),
            ClimbAnalysisSummary(
              id: 'a2',
              title: 'Analyse 2',
              type: AnalysisType.pose2d,
              status: AnalysisStatus.failed,
              createdAt: now.subtract(const Duration(hours: 2)),
            ),
          ],
        );

        await tester.pumpWidget(
          _wrapTest(
            child: const SessionsScreen(),
            prefs: prefs,
            sessionRepo: repo,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Session 1'), findsOneWidget);
        expect(find.text('Session 2'), findsOneWidget);
        expect(find.text('Voir toutes les sessions'), findsNothing);

        expect(find.text('Analyse 1'), findsOneWidget);
        expect(find.text('Analyse 2'), findsOneWidget);
        expect(find.text('Voir toutes les analyses'), findsNothing);
      },
    );

    testWidgets(
      'caps at 2 most recent items and shows See All buttons when 3+ sessions/analyses exist',
      (tester) async {
        final now = DateTime(2026, 12, 7, 14, 0);
        final repo = TestClimbSessionRepository(
          previousSessions: [
            ClimbSession(
              id: 's1',
              name: 'Session Récente 1',
              visibility: ClimbSessionVisibility.public,
              startedAt: now.subtract(const Duration(hours: 2)),
              endedAt: now.subtract(const Duration(hours: 1)),
            ),
            ClimbSession(
              id: 's2',
              name: 'Session Récente 2',
              visibility: ClimbSessionVisibility.friends,
              startedAt: now.subtract(const Duration(days: 1)),
              endedAt: now
                  .subtract(const Duration(days: 1))
                  .add(const Duration(hours: 1)),
            ),
            ClimbSession(
              id: 's3',
              name: 'Session Ancienne 3',
              visibility: ClimbSessionVisibility.private,
              startedAt: now.subtract(const Duration(days: 5)),
              endedAt: now
                  .subtract(const Duration(days: 5))
                  .add(const Duration(hours: 1)),
            ),
          ],
          previousAnalyses: [
            ClimbAnalysisSummary(
              id: 'a1',
              title: 'Analyse Récente 1',
              type: AnalysisType.pose2d,
              status: AnalysisStatus.completed,
              createdAt: now.subtract(const Duration(minutes: 10)),
            ),
            ClimbAnalysisSummary(
              id: 'a2',
              title: 'Analyse Récente 2',
              type: AnalysisType.pose2d,
              status: AnalysisStatus.completed,
              createdAt: now.subtract(const Duration(hours: 2)),
            ),
            ClimbAnalysisSummary(
              id: 'a3',
              title: 'Analyse Ancienne 3',
              type: AnalysisType.pose2d,
              status: AnalysisStatus.failed,
              createdAt: now.subtract(const Duration(days: 3)),
            ),
          ],
        );

        await tester.pumpWidget(
          _wrapTest(
            child: const SessionsScreen(),
            prefs: prefs,
            sessionRepo: repo,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Session Récente 1'), findsOneWidget);
        expect(find.text('Session Récente 2'), findsOneWidget);
        expect(find.text('Session Ancienne 3'), findsNothing);
        expect(find.text('Voir toutes les sessions'), findsOneWidget);

        expect(find.text('Analyse Récente 1'), findsOneWidget);
        expect(find.text('Analyse Récente 2'), findsOneWidget);
        expect(find.text('Analyse Ancienne 3'), findsNothing);
        expect(find.text('Voir toutes les analyses'), findsOneWidget);
      },
    );
  });

  group('AllSessionsScreen and AllAnalysesScreen sorting', () {
    testWidgets(
      'AllSessionsScreen shows all sessions sorted by newest date by default',
      (tester) async {
        final now = DateTime(2026, 12, 7, 14, 0);
        final repo = TestClimbSessionRepository(
          previousSessions: [
            ClimbSession(
              id: 'old',
              name: 'Zebra Old Session',
              visibility: ClimbSessionVisibility.public,
              startedAt: now.subtract(const Duration(days: 10)),
              endedAt: now
                  .subtract(const Duration(days: 10))
                  .add(const Duration(hours: 2)),
            ),
            ClimbSession(
              id: 'new',
              name: 'Alpha New Session',
              visibility: ClimbSessionVisibility.private,
              startedAt: now.subtract(const Duration(hours: 3)),
              endedAt: now.subtract(const Duration(hours: 2)),
            ),
          ],
        );

        await tester.pumpWidget(
          _wrapTest(
            child: const AllSessionsScreen(),
            prefs: prefs,
            sessionRepo: repo,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Toutes les sessions'), findsOneWidget);
        expect(find.text('Plus récentes'), findsOneWidget);
        final newPos = tester.getTopLeft(find.text('Alpha New Session')).dy;
        final oldPos = tester.getTopLeft(find.text('Zebra Old Session')).dy;
        expect(newPos, lessThan(oldPos));
      },
    );

    testWidgets(
      'AllAnalysesScreen shows all analyses sorted by newest date by default',
      (tester) async {
        final now = DateTime(2026, 12, 7, 14, 0);
        final repo = TestClimbSessionRepository(
          previousAnalyses: [
            ClimbAnalysisSummary(
              id: 'a-old',
              title: 'Ancienne analyse',
              type: AnalysisType.pose2d,
              status: AnalysisStatus.failed,
              createdAt: now.subtract(const Duration(days: 5)),
            ),
            ClimbAnalysisSummary(
              id: 'a-new',
              title: 'Nouvelle analyse',
              type: AnalysisType.pose2d,
              status: AnalysisStatus.completed,
              createdAt: now.subtract(const Duration(minutes: 5)),
            ),
          ],
        );

        await tester.pumpWidget(
          _wrapTest(
            child: const AllAnalysesScreen(),
            prefs: prefs,
            sessionRepo: repo,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Toutes les analyses'), findsOneWidget);
        expect(find.text('Plus récentes'), findsOneWidget);
        final newPos = tester.getTopLeft(find.text('Nouvelle analyse')).dy;
        final oldPos = tester.getTopLeft(find.text('Ancienne analyse')).dy;
        expect(newPos, lessThan(oldPos));
      },
    );
  });

  group('SessionDetailScreen', () {
    testWidgets('displays session details and its analyses list', (
      tester,
    ) async {
      final now = DateTime(2026, 12, 7, 14, 0);
      final session = ClimbSession(
        id: 'session-detail-1',
        name: 'Bloc Arkose Soir',
        visibility: ClimbSessionVisibility.friends,
        startedAt: now.subtract(const Duration(hours: 2)),
        endedAt: now.subtract(const Duration(hours: 1)),
        analyses: [
          ClimbAnalysisSummary(
            id: 'an-1',
            title: 'Voie rouge 6b',
            type: AnalysisType.pose2d,
            status: AnalysisStatus.completed,
            createdAt: now.subtract(const Duration(minutes: 90)),
            climbingSessionId: 'session-detail-1',
          ),
        ],
      );
      final repo = TestClimbSessionRepository(previousSessions: [session]);

      await tester.pumpWidget(
        _wrapTest(
          child: SessionDetailScreen(
            sessionId: 'session-detail-1',
            initialSession: session,
          ),
          prefs: prefs,
          sessionRepo: repo,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Détails de la session'), findsOneWidget);
      expect(find.text('Bloc Arkose Soir'), findsOneWidget);
      expect(find.text('Voie rouge 6b'), findsOneWidget);
      expect(find.text('1h 0min'), findsOneWidget);
    });
  });

  group('AnalysisDetailScreen states', () {
    testWidgets(
      'completed analysis fetches remote video URL and displays results view',
      (tester) async {
        final analysisRepo = _FakeAnalysisRepository(
          analysisResult: const Success(
            AnalysisResponseModel(
              id: 'an-complete',
              videoId: 'vid-123',
              type: '2d',
              status: 'success',
              progress: 100,
              result: PoseAnalysisResult(
                fps: 30,
                width: 1080,
                height: 1920,
                frames: [],
              ),
            ),
          ),
        );

        await tester.pumpWidget(
          _wrapTest(
            child: const AnalysisDetailScreen(analysisId: 'an-complete'),
            prefs: prefs,
            analysisRepo: analysisRepo,
          ),
        );
        await tester.pumpAndSettle();

        expect(analysisRepo.downloadUrlRequested, isTrue);
        expect(find.text('Résultat de l\'analyse'), findsOneWidget);
        expect(find.text('Vidéo'), findsOneWidget);
        expect(find.text('Conseils IA'), findsOneWidget);
        expect(find.text('Statistiques'), findsOneWidget);
      },
    );

    testWidgets(
      'failed analysis displays error screen with server error and retry button',
      (tester) async {
        final analysisRepo = _FakeAnalysisRepository(
          analysisResult: const Success(
            AnalysisResponseModel(
              id: 'an-failed',
              videoId: 'vid-456',
              type: '2d',
              status: 'failed',
              progress: 40,
              error: 'Aucun grimpeur détecté dans la vidéo',
            ),
          ),
        );

        await tester.pumpWidget(
          _wrapTest(
            child: const AnalysisDetailScreen(analysisId: 'an-failed'),
            prefs: prefs,
            analysisRepo: analysisRepo,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Erreur d\'analyse'), findsOneWidget);
        expect(
          find.text('Une erreur est survenue lors de l\'analyse'),
          findsOneWidget,
        );
        expect(
          find.text('Aucun grimpeur détecté dans la vidéo'),
          findsOneWidget,
        );
        expect(find.text('Réessayer'), findsOneWidget);
      },
    );

    testWidgets('in-progress analysis displays processing screen', (
      tester,
    ) async {
      final analysisRepo = _FakeAnalysisRepository(
        analysisResult: const Success(
          AnalysisResponseModel(
            id: 'an-running',
            videoId: 'vid-789',
            type: '2d',
            status: 'running',
            progress: 45,
          ),
        ),
      );

      await tester.pumpWidget(
        _wrapTest(
          child: AnalysisDetailScreen(
            analysisId: 'an-running',
            initialSummary: ClimbAnalysisSummary(
              id: 'an-running',
              title: 'sessions.analysisPose2dTitle',
              type: AnalysisType.pose2d,
              status: AnalysisStatus.inProgress,
              createdAt: DateTime(2026, 12, 7, 14, 0),
              progressPercentage: 45,
            ),
          ),
          prefs: prefs,
          analysisRepo: analysisRepo,
        ),
      );
      await tester.pump(const Duration(milliseconds: 300));

      expect(find.text('Analyse en cours'), findsWidgets);
      expect(find.text('Extraction du squelette du grimpeur'), findsOneWidget);
      expect(find.text('Retour'), findsOneWidget);

      // Unmount widget cleanly so polling loop exits without pending timers
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 3));
    });

    testWidgets(
      'loading analysis displays centered FCircularProgress instead of Skeletonizer',
      (tester) async {
        final completer = Completer<Result<AnalysisResponseModel>>();
        final analysisRepo = _FakeAnalysisRepository(
          analysisResult: const Error(ServerFailure('unused')),
          getAnalysisCompleter: completer,
        );

        await tester.pumpWidget(
          _wrapTest(
            child: const AnalysisDetailScreen(analysisId: 'an-loading'),
            prefs: prefs,
            analysisRepo: analysisRepo,
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));

        expect(find.byType(FCircularProgress), findsOneWidget);
        expect(find.text('Chargement de l\'analyse...'), findsOneWidget);
        expect(find.byType(Skeletonizer), findsNothing);

        completer.complete(const Error(ServerFailure('done')));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'binds directly to live PoseAnalysisController when opening a pending upload',
      (tester) async {
        const pendingId = '${ClimbSessionController.pendingUploadIdPrefix}999';
        final analysisRepo = _FakeAnalysisRepository(
          analysisResult: const Error(ServerFailure('should not be called')),
        );

        await tester.pumpWidget(
          _wrapTest(
            child: const AnalysisDetailScreen(analysisId: pendingId),
            prefs: prefs,
            analysisRepo: analysisRepo,
            poseState: const PoseAnalysisState(
              flowStep: PoseAnalysisFlowStep.processing,
              processingStage: AnalysisProcessingStage.uploading,
              uploadProgress: 0.42,
              trackingAnalysisId: pendingId,
              currentProcessingStep: 'analysis.statusUploading',
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 300));

        expect(find.text('Analyse en cours'), findsWidgets);
        expect(find.text('Téléversement de la vidéo...'), findsOneWidget);
        expect(find.text('Retour'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 1));
      },
    );
  });

  group('Refinements: badge icon color, long-press sheets, and edit session', () {
    testWidgets(
      'AnalysisSummaryCard failed badge icon matches destructive badge text color (not white)',
      (tester) async {
        final failedAnalysis = ClimbAnalysisSummary(
          id: 'failed-1',
          title: 'Analyse échouée',
          type: AnalysisType.pose2d,
          status: AnalysisStatus.failed,
          createdAt: DateTime(2026, 12, 7, 15, 0),
        );

        await tester.pumpWidget(
          _wrapTest(
            child: Scaffold(
              body: AnalysisSummaryCard(analysis: failedAnalysis),
            ),
            prefs: prefs,
          ),
        );
        await tester.pumpAndSettle();

        final iconWidget = tester.widget<Icon>(
          find.byIcon(FLucideIcons.alertTriangle),
        );
        final badgeContext = tester.element(find.text('Échouée'));
        final expectedColor = DefaultTextStyle.of(badgeContext).style.color;

        expect(iconWidget.color, isNotNull);
        expect(iconWidget.color, equals(expectedColor));
        expect(iconWidget.color, isNot(equals(Colors.white)));
      },
    );

    testWidgets(
      'long-press on analysis opens bottom sheet with Re-analyze and Delete, and confirms deletion',
      (tester) async {
        final now = DateTime(2026, 12, 7, 14, 0);
        final sessionRepo = TestClimbSessionRepository(
          previousAnalyses: [
            ClimbAnalysisSummary(
              id: 'an-del-1',
              title: 'Voie à supprimer',
              type: AnalysisType.pose2d,
              status: AnalysisStatus.completed,
              createdAt: now,
              videoId: 'vid-del-1',
            ),
          ],
        );
        final analysisRepo = _FakeAnalysisRepository(
          analysisResult: const Error(ServerFailure('unused')),
        );

        await tester.pumpWidget(
          _wrapTest(
            child: const SessionsScreen(),
            prefs: prefs,
            sessionRepo: sessionRepo,
            analysisRepo: analysisRepo,
          ),
        );
        await tester.pumpAndSettle();

        final analysisCard = find.text('Voie à supprimer');
        await tester.ensureVisible(analysisCard);
        await tester.longPress(analysisCard);
        await tester.pumpAndSettle();

        expect(find.text('Ré-analyser'), findsOneWidget);
        expect(find.text('Supprimer l\'analyse'), findsOneWidget);

        await tester.tap(find.text('Supprimer l\'analyse'));
        await tester.pumpAndSettle();

        expect(find.text('Supprimer l\'analyse ?'), findsOneWidget);
        await tester.tap(find.widgetWithText(FButton, 'Supprimer'));
        await tester.pumpAndSettle();

        expect(analysisRepo.deletedAnalysisIds, contains('an-del-1'));
        expect(find.text('Voie à supprimer'), findsNothing);
      },
    );

    testWidgets(
      'long-press on session opens bottom sheet with Delete only and confirms cascading deletion',
      (tester) async {
        final now = DateTime(2026, 12, 7, 14, 0);
        final sessionRepo = TestClimbSessionRepository(
          previousSessions: [
            ClimbSession(
              id: 'sess-del-1',
              name: 'Session à supprimer',
              visibility: ClimbSessionVisibility.private,
              startedAt: now.subtract(const Duration(hours: 2)),
              endedAt: now.subtract(const Duration(hours: 1)),
            ),
          ],
          previousAnalyses: [
            ClimbAnalysisSummary(
              id: 'an-in-sess',
              title: 'Analyse liée',
              type: AnalysisType.pose2d,
              status: AnalysisStatus.completed,
              createdAt: now.subtract(const Duration(minutes: 90)),
              climbingSessionId: 'sess-del-1',
            ),
          ],
        );

        await tester.pumpWidget(
          _wrapTest(
            child: const SessionsScreen(),
            prefs: prefs,
            sessionRepo: sessionRepo,
          ),
        );
        await tester.pumpAndSettle();

        final sessionCard = find.text('Session à supprimer');
        await tester.longPress(sessionCard);
        await tester.pumpAndSettle();

        expect(find.text('Supprimer la session'), findsOneWidget);
        expect(find.text('Ré-analyser'), findsNothing);

        await tester.tap(find.text('Supprimer la session'));
        await tester.pumpAndSettle();

        expect(find.text('Supprimer la session ?'), findsOneWidget);
        expect(
          find.textContaining('supprimera également toutes les analyses'),
          findsOneWidget,
        );

        await tester.tap(find.widgetWithText(FButton, 'Supprimer'));
        await tester.pumpAndSettle();

        expect(find.text('Session à supprimer'), findsNothing);
        expect(find.text('Analyse liée'), findsNothing);
      },
    );

    testWidgets(
      'SessionDetailScreen shows pencil edit action and EditSessionScreen renders metadata form',
      (tester) async {
        final now = DateTime(2026, 12, 7, 14, 0);
        final session = ClimbSession(
          id: 'session-edit-ui',
          name: 'Session Arkose',
          visibility: ClimbSessionVisibility.friends,
          startedAt: now.subtract(const Duration(hours: 2)),
          endedAt: now.subtract(const Duration(hours: 1)),
        );
        final repo = TestClimbSessionRepository(previousSessions: [session]);

        await tester.pumpWidget(
          _wrapTest(
            child: SessionDetailScreen(
              sessionId: session.id,
              initialSession: session,
            ),
            prefs: prefs,
            sessionRepo: repo,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.byIcon(FLucideIcons.pencil), findsOneWidget);

        // Render EditSessionScreen directly and verify pre-filled form fields
        await tester.pumpWidget(
          _wrapTest(
            child: EditSessionScreen(session: session),
            prefs: prefs,
            sessionRepo: repo,
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Modifier la session'), findsOneWidget);
        expect(find.text('Session Arkose'), findsOneWidget);
        expect(find.text('Nom de la session'), findsOneWidget);
        expect(find.text('Lieu'), findsOneWidget);
        expect(find.text('Visibilité'), findsOneWidget);
        expect(find.text('Enregistrer'), findsOneWidget);
      },
    );

    testWidgets(
      'AnalysisSummaryCard animates spinner icon when analysis is in progress',
      (tester) async {
        final runningAnalysis = ClimbAnalysisSummary(
          id: 'running-spin-1',
          title: AnalysisType.pose2d.translationKey,
          type: AnalysisType.pose2d,
          status: AnalysisStatus.inProgress,
          createdAt: DateTime(2026, 12, 7, 15, 0),
          progressPercentage: 61,
          remainingSeconds: 4,
        );

        await tester.pumpWidget(
          _wrapTest(
            child: Scaffold(
              body: AnalysisSummaryCard(analysis: runningAnalysis),
            ),
            prefs: prefs,
          ),
        );
        await tester.pump(const Duration(milliseconds: 250));

        final rotationFinder = find.ancestor(
          of: find.byIcon(FLucideIcons.loader2),
          matching: find.byType(RotationTransition),
        );
        expect(rotationFinder, findsOneWidget);

        final turnsBefore = tester
            .widget<RotationTransition>(rotationFinder)
            .turns
            .value;
        await tester.pump(const Duration(milliseconds: 250));
        final turnsAfter = tester
            .widget<RotationTransition>(rotationFinder)
            .turns
            .value;
        expect(turnsAfter, isNot(equals(turnsBefore)));
        expect(find.text('Analyse de pose 2D'), findsOneWidget);

        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'retrying a failed analysis deletes existing analysis before triggering a new one',
      (tester) async {
        final analysisRepo = _FakeAnalysisRepository(
          analysisResult: const Success(
            AnalysisResponseModel(
              id: 'an-failed-conflict',
              videoId: 'vid-conflict-1',
              type: '2d',
              status: 'failed',
              progress: 30,
              error: 'Erreur temporaire',
            ),
          ),
        );

        await tester.pumpWidget(
          _wrapTest(
            child: const AnalysisDetailScreen(analysisId: 'an-failed-conflict'),
            prefs: prefs,
            analysisRepo: analysisRepo,
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(find.widgetWithText(FButton, 'Réessayer'));
        await tester.pump(const Duration(milliseconds: 300));

        expect(analysisRepo.callLog, [
          'delete:an-failed-conflict',
          'trigger:vid-conflict-1',
        ]);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump(const Duration(seconds: 3));
      },
    );
  });
}
