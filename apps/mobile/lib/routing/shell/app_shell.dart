// @date 2026-11-13
// @file app_shell.dart
// @brief File description.
// @project Ascension
// @author Nicolas TORO <nicolas.toro@epitech.eu>
// @copyright (c) 2026 Ascension
// @status done
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/core/l10n/app_localizations.dart';
import 'package:mobile/features/climb_session/presentation/controllers/climb_session_controller.dart';

/// Root application shell with 4 persistent Forui bottom navigation destinations:
/// Home, Sessions, Training, and Profile.
class AppShell extends ConsumerStatefulWidget {
  const AppShell({required this.navigationShell, super.key});

  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      unawaited(
        ref.read(climbSessionControllerProvider.notifier).refreshSilently(),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return FScaffold(
      footer: FBottomNavigationBar(
        safeAreaBottom: true,
        index: widget.navigationShell.currentIndex,
        onChange: (index) {
          if (index == 0 || index == 1) {
            unawaited(
              ref
                  .read(climbSessionControllerProvider.notifier)
                  .refreshSilently(),
            );
          }
          widget.navigationShell.goBranch(
            index,
            initialLocation: index == widget.navigationShell.currentIndex,
          );
        },
        children: [
          FBottomNavigationBarItem(
            icon: const Icon(FLucideIcons.house),
            label: Text(context.tr('nav.home')),
          ),
          FBottomNavigationBarItem(
            icon: const Icon(FLucideIcons.mountain),
            label: Text(context.tr('nav.sessions')),
          ),
          FBottomNavigationBarItem(
            icon: const Icon(FLucideIcons.dumbbell),
            label: Text(context.tr('nav.training')),
          ),
          FBottomNavigationBarItem(
            icon: const Icon(FLucideIcons.user),
            label: Text(context.tr('nav.profile')),
          ),
        ],
      ),
      child: widget.navigationShell,
    );
  }
}
