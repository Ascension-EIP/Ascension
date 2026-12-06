// @date 2026-12-07
// @file history_and_detail_screens_test.dart
// @brief Widget tests for SessionsScreen capping/See All, AllSessionsScreen, AllAnalysesScreen, SessionDetailScreen, and AnalysisDetailScreen.
// @project Ascension
// @copyright (c) 2026 Ascension
// @status done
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
import 'package:mobile/features/analysis/presentation/screens/analysis_detail_screen.dart';
import 'package:mobile/features/climb_session/data/repositories/climb_session_repository_impl.dart';
import 'package:mobile/features/climb_session/domain/entities/climb_session.dart';
import 'package:mobile/features/climb_session/domain/repositories/climb_session_repository.dart';
import 'package:mobile/features/climb_session/presentation/screens/all_analyses_screen.dart';
import 'package:mobile/features/climb_session/presentation/screens/all_sessions_screen.dart';
import 'package:mobile/features/climb_session/presentation/screens/session_detail_screen.dart';
import 'package:mobile/features/climb_session/presentation/screens/sessions_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/test_helper.dart';

class _FakeAnalysisRepository implements AnalysisRepository {
  _FakeAnalysisRepository({required this.analysisResult});

  final Result<AnalysisResponseModel> analysisResult;
  bool downloadUrlRequested = false;

  @override
  Future<Result<AnalysisResponseModel>> getAnalysis(String analysisId) async =>
      analysisResult;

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
  }) async => analysisResult;

  @override
  Future<Result<AdviceResponseModel>> triggerAdvice(String videoId) async =>
      const Error(ServerFailure('no advice'));

  @override
  Future<Result<AdviceResponseModel>> retryAdvice(String videoId) async =>
      const Error(ServerFailure('no advice'));
}

Widget _wrapTest({
  required Widget child,
  required SharedPreferences prefs,
  ClimbSessionRepository? sessionRepo,
  AnalysisRepository? analysisRepo,
}) {
  return ProviderScope(
    overrides: [
      sharedPreferencesProvider.overrideWithValue(prefs),
      climbSessionRepositoryProvider.overrideWithValue(
        sessionRepo ?? TestClimbSessionRepository(),
      ),
      if (analysisRepo != null)
        analysisRepositoryProvider.overrideWithValue(analysisRepo),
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
  });
}
