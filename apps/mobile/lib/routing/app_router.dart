// @date 2026-11-06
// @file app_router.dart
// @brief File description.
// @project Ascension
// @author Nicolas TORO <nicolas.toro@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/features/analysis/presentation/screens/analysis_detail_screen.dart';
import 'package:mobile/features/auth/presentation/controllers/auth_state.dart';
import 'package:mobile/features/auth/presentation/screens/login_screen.dart';
import 'package:mobile/features/auth/presentation/screens/register_screen.dart';
import 'package:mobile/features/auth/presentation/screens/welcome_screen.dart';
import 'package:mobile/features/climb_session/domain/entities/climb_session.dart';
import 'package:mobile/features/climb_session/presentation/controllers/climb_session_controller.dart';
import 'package:mobile/features/climb_session/presentation/screens/active_session_screen.dart';
import 'package:mobile/features/climb_session/presentation/screens/all_analyses_screen.dart';
import 'package:mobile/features/climb_session/presentation/screens/all_sessions_screen.dart';
import 'package:mobile/features/climb_session/presentation/screens/analysis_selection_screen.dart';
import 'package:mobile/features/climb_session/presentation/screens/edit_session_screen.dart';
import 'package:mobile/features/climb_session/presentation/screens/home_screen.dart';
import 'package:mobile/features/climb_session/presentation/screens/new_session_screen.dart';
import 'package:mobile/features/climb_session/presentation/screens/session_detail_screen.dart';
import 'package:mobile/features/climb_session/presentation/screens/sessions_screen.dart';
import 'package:mobile/features/profile/presentation/screens/profile_screen.dart';
import 'package:mobile/features/profile/presentation/screens/settings_screen.dart';
import 'package:mobile/features/training/presentation/screens/training_screen.dart';
import 'package:mobile/features/video_upload/presentation/screens/record_screen.dart';
import 'package:mobile/routing/routes.dart';
import 'package:mobile/routing/shell/app_shell.dart';

final GlobalKey<NavigatorState> _rootNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'root',
);

/// Listenable that notifies [GoRouter] when [authStateProvider] changes.
class RouterNotifier extends ChangeNotifier {
  RouterNotifier(this.ref) {
    ref.listen(authStateProvider, (previous, next) {
      if (previous?.isAuthenticated == true && !next.isAuthenticated) {
        unawaited(
          ref.read(climbSessionControllerProvider.notifier).clearSessionData(),
        );
      } else if (previous?.isAuthenticated != true && next.isAuthenticated) {
        unawaited(
          ref
              .read(climbSessionControllerProvider.notifier)
              .refreshSilently(force: true),
        );
      }
      notifyListeners();
    });
  }

  final Ref ref;
}

final routerNotifierProvider = Provider<RouterNotifier>((ref) {
  return RouterNotifier(ref);
});

/// Riverpod provider configuring [GoRouter] with 4 main navigation tabs and auth guards.
final goRouterProvider = Provider<GoRouter>((ref) {
  final notifier = ref.watch(routerNotifierProvider);

  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: AppRoute.home.path,
    refreshListenable: notifier,
    redirect: (context, state) {
      final authState = ref.read(authStateProvider);

      if (authState.isInitial) {
        return null;
      }

      final isAuthRoute =
          state.matchedLocation == AppRoute.welcome.path ||
          state.matchedLocation == AppRoute.login.path ||
          state.matchedLocation == AppRoute.register.path;

      if (!authState.isAuthenticated && !isAuthRoute) {
        return AppRoute.welcome.path;
      }

      if (authState.isAuthenticated && isAuthRoute) {
        return AppRoute.home.path;
      }

      return null;
    },
    routes: [
      // Auth routes (outside the navigation shell)
      GoRoute(
        path: AppRoute.welcome.path,
        name: AppRoute.welcome.name,
        builder: (context, state) => const WelcomeScreen(),
      ),
      GoRoute(
        path: AppRoute.login.path,
        name: AppRoute.login.name,
        builder: (context, state) => const LoginScreen(),
      ),
      GoRoute(
        path: AppRoute.register.path,
        name: AppRoute.register.name,
        builder: (context, state) => const RegisterScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoute.settings.path,
        name: AppRoute.settings.name,
        builder: (context, state) => const SettingsScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoute.allSessions.path,
        name: AppRoute.allSessions.name,
        builder: (context, state) => const AllSessionsScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoute.sessionDetail.path,
        name: AppRoute.sessionDetail.name,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          final extra = state.extra;
          return SessionDetailScreen(
            sessionId: id,
            initialSession: extra is ClimbSession ? extra : null,
          );
        },
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoute.editSession.path,
        name: AppRoute.editSession.name,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          final extra = state.extra;
          ClimbSession? session = extra is ClimbSession ? extra : null;
          if (session == null) {
            final sessionState = ref.read(climbSessionControllerProvider);
            if (sessionState.activeSession?.id == id) {
              session = sessionState.activeSession;
            } else {
              session = sessionState.previousSessions
                  .where((s) => s.id == id)
                  .firstOrNull;
            }
          }
          if (session == null) {
            return SessionDetailScreen(sessionId: id);
          }
          return EditSessionScreen(session: session);
        },
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoute.newSession.path,
        name: AppRoute.newSession.name,
        builder: (context, state) => const NewSessionScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoute.activeSession.path,
        name: AppRoute.activeSession.name,
        builder: (context, state) => const ActiveSessionScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoute.analysisSelection.path,
        name: AppRoute.analysisSelection.name,
        builder: (context, state) => const AnalysisSelectionScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoute.allAnalyses.path,
        name: AppRoute.allAnalyses.name,
        builder: (context, state) => const AllAnalysesScreen(),
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoute.analysisDetail.path,
        name: AppRoute.analysisDetail.name,
        builder: (context, state) {
          final id = state.pathParameters['id']!;
          final extra = state.extra;
          return AnalysisDetailScreen(
            analysisId: id,
            initialSummary: extra is ClimbAnalysisSummary ? extra : null,
          );
        },
      ),
      GoRoute(
        parentNavigatorKey: _rootNavigatorKey,
        path: AppRoute.record.path,
        name: AppRoute.record.name,
        builder: (context, state) => const RecordScreen(),
      ),

      // Main application tabs (4 tabs: Home, Sessions, Training, Profile)
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          return AppShell(navigationShell: navigationShell);
        },
        branches: [
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoute.home.path,
                name: AppRoute.home.name,
                builder: (context, state) => const HomeScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoute.sessions.path,
                name: AppRoute.sessions.name,
                builder: (context, state) => const SessionsScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoute.training.path,
                name: AppRoute.training.name,
                builder: (context, state) => const TrainingScreen(),
              ),
            ],
          ),
          StatefulShellBranch(
            routes: [
              GoRoute(
                path: AppRoute.profile.path,
                name: AppRoute.profile.name,
                builder: (context, state) => const ProfileScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
});
