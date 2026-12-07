// @date 2026-11-21
// @file analysis_widgets_test.dart
// @brief Widget tests for AnalysisProcessingView, AnalysisAdviceTab, and AnalysisStatisticsTab.
// @project Ascension
// @author Nicolas TORO <nicolas.toro@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:forui/forui.dart';
import 'package:mobile/app/app_theme.dart';
import 'package:mobile/core/l10n/app_localizations.dart';
import 'package:mobile/features/analysis/domain/entities/pose_landmarks.dart';
import 'package:mobile/features/analysis/presentation/controllers/pose_analysis_state.dart';
import 'package:mobile/features/analysis/presentation/widgets/analysis_advice_tab.dart';
import 'package:mobile/features/analysis/presentation/widgets/analysis_processing_view.dart';
import 'package:mobile/features/analysis/presentation/widgets/analysis_statistics_tab.dart';

Widget _buildTestableWidget({required Widget child}) {
  return MaterialApp(
    locale: const Locale('fr'),
    localizationsDelegates: AppLocalizations.localizationsDelegates,
    supportedLocales: AppLocalizations.supportedLocales,
    builder: (context, c) => FTheme(
      data: AppTheme.dark(),
      child: Material(type: MaterialType.transparency, child: c!),
    ),
    home: Scaffold(body: child),
  );
}

void main() {
  group('AnalysisProcessingView Widget Tests', () {
    testWidgets('renders progress, status message, and step indicators', (
      tester,
    ) async {
      bool cancelPressed = false;

      await tester.pumpWidget(
        _buildTestableWidget(
          child: AnalysisProcessingView(
            uploadProgress: 0.5,
            analysisProgress: 0,
            currentStep: 'Téléversement en cours...',
            onCancel: () {
              cancelPressed = true;
            },
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Téléversement en cours...'), findsOneWidget);
      expect(find.text('Envoi de la vidéo sur nos serveurs'), findsOneWidget);
      expect(find.text('Extraction du squelette du grimpeur'), findsOneWidget);
      expect(find.text('Calcul des données'), findsOneWidget);
      expect(find.text('Génération des conseils'), findsOneWidget);

      final cancelFinder = find.text('Annuler');
      expect(cancelFinder, findsOneWidget);
      await tester.ensureVisible(cancelFinder);
      await tester.tap(cancelFinder);
      await tester.pump(const Duration(milliseconds: 200));
      expect(cancelPressed, isTrue);
    });

    testWidgets('renders upload speed and ETA pills during upload stage', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildTestableWidget(
          child: AnalysisProcessingView(
            uploadProgress: 0.5,
            analysisProgress: 0,
            processingStage: AnalysisProcessingStage.uploading,
            uploadSpeedBytesPerSec: 2.5 * 1024 * 1024,
            estimatedRemainingSeconds: 18,
            currentStep: 'analysis.statusUploading',
            onCancel: () {},
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('2.5 Mo/s'), findsOneWidget);
      expect(find.text('Environ 18 s restantes'), findsOneWidget);
      expect(find.text('13%'), findsOneWidget);
    });

    testWidgets(
      'renders logical percentage and extrapolated ETA during pose detection',
      (tester) async {
        await tester.pumpWidget(
          _buildTestableWidget(
            child: AnalysisProcessingView(
              uploadProgress: 1.0,
              analysisProgress: 35,
              processingStage: AnalysisProcessingStage.detectingPose,
              estimatedRemainingSeconds: 24,
              currentStep: 'analysis.statusExtractingSkeleton',
              onCancel: () {},
            ),
          ),
        );
        await tester.pump(const Duration(milliseconds: 400));

        // 35/70 of the 25%->75% window = 50%
        expect(find.text('50%'), findsOneWidget);
        expect(find.text('Environ 24 s restantes'), findsOneWidget);
      },
    );

    testWidgets('renders advice stage and 100% finishing completion state', (
      tester,
    ) async {
      await tester.pumpWidget(
        _buildTestableWidget(
          child: AnalysisProcessingView(
            uploadProgress: 1.0,
            analysisProgress: 100,
            adviceProgress: 50,
            processingStage: AnalysisProcessingStage.generatingAdvice,
            currentStep: 'analysis.statusGeneratingAdvice',
            onCancel: () {},
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Conseils IA'), findsOneWidget);
      expect(find.text('92%'), findsOneWidget);

      await tester.pumpWidget(
        _buildTestableWidget(
          child: AnalysisProcessingView(
            uploadProgress: 1.0,
            analysisProgress: 100,
            adviceProgress: 100,
            processingStage: AnalysisProcessingStage.finishing,
            currentStep: 'analysis.statusCompleted',
            onCancel: () {},
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.text('Terminé'), findsOneWidget);
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('Analyse terminée !'), findsOneWidget);
    });
  });

  group('AnalysisAdviceTab Widget Tests', () {
    testWidgets(
      'renders unavailable state and retry button when advice is null or empty',
      (tester) async {
        var retried = false;
        await tester.pumpWidget(
          _buildTestableWidget(
            child: AnalysisAdviceTab(
              advice: null,
              onRetry: () => retried = true,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Conseils IA indisponibles'), findsOneWidget);
        expect(
          find.text(
            'Les conseils de coaching n\'ont pas pu être générés pour cette grimpe (le service d\'IA est peut-être temporairement indisponible ou a mis trop de temps à répondre).',
          ),
          findsOneWidget,
        );
        final retryButton = find.text('Réessayer la génération');
        expect(retryButton, findsOneWidget);
        await tester.tap(retryButton);
        await tester.pumpAndSettle();
        expect(retried, isTrue);
      },
    );

    testWidgets(
      'renders advice items, categories, explicit priorities, timecodes, and deduplicated body zones',
      (tester) async {
        Duration? tappedTimecode;
        const analysisResult = PoseAnalysisResult(
          fps: 30.0,
          width: 1080,
          height: 1920,
          frames: [],
        );
        const advice = AnalysisAdvice(
          id: 'adv-123',
          summary:
              'Belle grimpe dynamique. Travaillez le verrouillage des coudes.',
          model: 'gemini-1.5-pro',
          items: [
            AdviceItem(
              title: 'Verrouillage squelettique des bras',
              description: 'Gardez les bras tendus pour économiser l\'énergie.',
              category: 'technique',
              priority: 5,
              bodyZones: ['left_elbow', 'right_elbow', 'left_shoulder'],
              frameStart: 900,
              frameEnd: 1350,
            ),
            AdviceItem(
              title: 'Renforcement avant-bras',
              description: 'Augmentez la force de préhension.',
              category: 'strength',
              priority: 1,
              bodyZones: ['left_wrist', 'left_forearm'],
            ),
          ],
        );

        await tester.pumpWidget(
          _buildTestableWidget(
            child: AnalysisAdviceTab(
              advice: advice,
              analysisResult: analysisResult,
              onTimecodeTap: (d) => tappedTimecode = d,
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(find.text('Résumé du coach'), findsOneWidget);
        expect(find.text('Modèle : gemini-1.5-pro'), findsNothing);
        expect(find.text('2 conseils'), findsOneWidget);
        expect(
          find.text(
            'Belle grimpe dynamique. Travaillez le verrouillage des coudes.',
          ),
          findsOneWidget,
        );
        expect(find.text('Verrouillage squelettique des bras'), findsOneWidget);
        expect(find.text('Technique'), findsOneWidget);
        expect(find.text('Priorité très élevée'), findsOneWidget);
        expect(find.text('Priorité très faible'), findsOneWidget);
        expect(find.text('Coude gauche'), findsOneWidget);
        expect(find.text('Coude droit'), findsOneWidget);
        expect(find.text('Épaule gauche'), findsOneWidget);
        expect(find.text('Avant-bras gauche'), findsOneWidget);
        expect(find.text('Renforcement avant-bras'), findsOneWidget);
        expect(find.text('Force'), findsOneWidget);

        // Timecode chip replaces "Frames ..." and triggers callback on tap
        final timecodeFinder = find.text('0:30 - 0:45');
        expect(timecodeFinder, findsOneWidget);
        await tester.tap(timecodeFinder);
        await tester.pump();
        expect(tappedTimecode, const Duration(seconds: 30));
      },
    );

    testWidgets(
      'sorts advice items chronologically by default and supports priority/category sorting',
      (tester) async {
        const analysisResult = PoseAnalysisResult(
          fps: 30.0,
          width: 1080,
          height: 1920,
          frames: [],
        );
        const advice = AnalysisAdvice(
          id: 'adv-sort',
          summary: 'Résumé',
          model: 'gemini',
          items: [
            AdviceItem(
              title: 'Conseil tardif prioritaire',
              description: 'Desc 1',
              category: 'technique',
              priority: 5,
              frameStart: 600,
              frameEnd: 900,
            ),
            AdviceItem(
              title: 'Conseil précoce faible',
              description: 'Desc 2',
              category: 'endurance',
              priority: 1,
              frameStart: 90,
              frameEnd: 180,
            ),
          ],
        );

        await tester.pumpWidget(
          _buildTestableWidget(
            child: const AnalysisAdviceTab(
              advice: advice,
              analysisResult: analysisResult,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Default: chronological (frame 90 before frame 600)
        final earlyY = tester
            .getTopLeft(find.text('Conseil précoce faible'))
            .dy;
        final lateY = tester
            .getTopLeft(find.text('Conseil tardif prioritaire'))
            .dy;
        expect(earlyY, lessThan(lateY));

        // Open sort menu and select Priority
        await tester.tap(find.text('Chronologique'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Priorité').last);
        await tester.pumpAndSettle();

        // Priority: 5 before 1
        final highPrioY = tester
            .getTopLeft(find.text('Conseil tardif prioritaire'))
            .dy;
        final lowPrioY = tester
            .getTopLeft(find.text('Conseil précoce faible'))
            .dy;
        expect(highPrioY, lessThan(lowPrioY));
      },
    );
  });

  group('AnalysisStatisticsTab Widget Tests', () {
    testWidgets(
      'renders all biomechanical metrics, KPIs, arm extensions and dynamics',
      (tester) async {
        const result = PoseAnalysisResult(
          fps: 30.0,
          width: 1080,
          height: 1920,
          frames: [],
          metrics: AnalysisMetrics(
            durationMs: 14200,
            poseDetectionRate: 0.98,
            avgArmExtension: SidesData(left: 0.85, right: 0.80),
            bentArmRatio: SidesData(left: 0.28, right: 0.32),
            avgSpeed: {'left_wrist': 1.45, 'right_wrist': 1.62},
          ),
          movements: [
            AnalysisMovement(
              startFrame: 30,
              endFrame: 105,
              startMs: 1000,
              endMs: 3500,
              limb: 'right_wrist',
            ),
          ],
          pauses: [
            AnalysisPause(
              startFrame: 105,
              endFrame: 180,
              startMs: 3500,
              endMs: 6000,
            ),
          ],
        );

        await tester.pumpWidget(
          _buildTestableWidget(
            child: const AnalysisStatisticsTab(analysisResult: result),
          ),
        );
        await tester.pumpAndSettle();

        // KPIs (temporarily hidden)
        // expect(find.text('Taux de détection'), findsOneWidget);
        // expect(find.text('98.0%'), findsOneWidget);
        // expect(find.text('Durée de la grimpe'), findsOneWidget);
        // expect(find.text('14.2s'), findsOneWidget);

        // Arm Extension
        expect(find.text('Extension & Posture des bras'), findsOneWidget);
        expect(find.text('Extension moyenne des bras'), findsOneWidget);
        expect(find.text('Ratio bras fléchis'), findsOneWidget);
        expect(find.text('85%'), findsOneWidget);
        expect(find.text('80%'), findsOneWidget);

        // Limb speeds
        expect(find.text('Vitesse moyenne des membres'), findsOneWidget);
        expect(find.text('Main gauche'), findsOneWidget);
        expect(find.text('Main droite'), findsOneWidget);
        expect(find.text('1.45 buste/s'), findsOneWidget);
        expect(find.text('1.62 buste/s'), findsOneWidget);

        // Movements & Pauses
        expect(find.text('Dynamique de grimpe'), findsOneWidget);
        expect(find.text('Mouvements détectés'), findsOneWidget);
        expect(find.text('Pauses / Temps de repos'), findsOneWidget);
        expect(find.text('1'), findsWidgets);
        expect(find.text('Pause #1 (2.5s)'), findsOneWidget);
        expect(find.text('3.5s → 6.0s'), findsOneWidget);
      },
    );

    testWidgets(
      'does not display fallback values when metrics are missing or partial',
      (tester) async {
        const result = PoseAnalysisResult(
          fps: 30.0,
          width: 1080,
          height: 1920,
          frames: [],
          metrics: AnalysisMetrics(avgArmExtension: SidesData(left: 0.85)),
        );

        await tester.pumpWidget(
          _buildTestableWidget(
            child: const AnalysisStatisticsTab(analysisResult: result),
          ),
        );
        await tester.pumpAndSettle();

        // Missing KPIs render '—' instead of fabricated defaults
        expect(find.text('100.0%'), findsNothing);
        expect(find.text('0.0s'), findsNothing);
        expect(
          find.text('—'),
          findsOneWidget, // right arm (pose rate & duration temporarily hidden)
        );

        // Only provided arm metric is rendered; bent arm ratio is omitted
        expect(find.text('85%'), findsOneWidget);
        expect(find.text('78%'), findsNothing);
        expect(find.text('Ratio bras fléchis'), findsNothing);
        expect(find.text('35%'), findsNothing);
        expect(find.text('42%'), findsNothing);
      },
    );

    testWidgets(
      'renders average limb speeds in order: left hand, right hand, left foot, right foot',
      (tester) async {
        const result = PoseAnalysisResult(
          fps: 30.0,
          width: 1080,
          height: 1920,
          frames: [],
          metrics: AnalysisMetrics(
            avgSpeed: {
              'left_ankle': 0.90,
              'left_wrist': 1.45,
              'right_ankle': 1.10,
              'right_wrist': 1.62,
            },
          ),
        );

        await tester.pumpWidget(
          _buildTestableWidget(
            child: const AnalysisStatisticsTab(analysisResult: result),
          ),
        );
        await tester.pumpAndSettle();

        final leftHandY = tester.getTopLeft(find.text('Main gauche')).dy;
        final rightHandY = tester.getTopLeft(find.text('Main droite')).dy;
        final leftFootY = tester.getTopLeft(find.text('Pied gauche')).dy;
        final rightFootY = tester.getTopLeft(find.text('Pied droit')).dy;

        expect(leftHandY, lessThan(rightHandY));
        expect(rightHandY, lessThan(leftFootY));
        expect(leftFootY, lessThan(rightFootY));
      },
    );
  });
}
