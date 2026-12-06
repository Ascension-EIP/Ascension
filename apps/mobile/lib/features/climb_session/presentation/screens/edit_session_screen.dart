// @date 2026-12-07
// @file edit_session_screen.dart
// @brief Screen for editing metadata of an existing climbing session.
// @project Ascension
// @copyright (c) 2026 Ascension
// @status done
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:forui/forui.dart';
import 'package:go_router/go_router.dart';
import 'package:mobile/core/l10n/app_localizations.dart';
import 'package:mobile/features/climb_session/domain/entities/climb_session.dart';
import 'package:mobile/features/climb_session/presentation/controllers/climb_session_controller.dart';

class EditSessionScreen extends ConsumerStatefulWidget {
  const EditSessionScreen({super.key, required this.session});

  final ClimbSession session;

  @override
  ConsumerState<EditSessionScreen> createState() => _EditSessionScreenState();
}

class _EditSessionScreenState extends ConsumerState<EditSessionScreen> {
  final _nameController = TextEditingController();
  final _locationController = TextEditingController();
  late ClimbSessionVisibility _visibility;
  bool _initializedFields = false;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _visibility = widget.session.visibility;
    _locationController.text = widget.session.location ?? '';
    _nameController.addListener(_onNameChanged);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedFields) {
      _initializedFields = true;
      _nameController.text = context.tr(widget.session.name);
    }
  }

  void _onNameChanged() {
    setState(() {});
  }

  @override
  void dispose() {
    _nameController.removeListener(_onNameChanged);
    _nameController.dispose();
    _locationController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final name = _nameController.text.trim();
    if (name.isEmpty || _isSaving) return;

    setState(() {
      _isSaving = true;
      _errorMessage = null;
    });

    final updated = await ref
        .read(climbSessionControllerProvider.notifier)
        .updateSession(
          sessionId: widget.session.id,
          title: name,
          visibility: _visibility,
        );

    if (!mounted) return;

    if (updated != null) {
      context.pop(updated);
    } else {
      final err =
          ref.read(climbSessionControllerProvider).errorMessage ??
          context.tr('errors.unexpected');
      setState(() {
        _isSaving = false;
        _errorMessage = err;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isNameEmpty = _nameController.text.trim().isEmpty;

    return FScaffold(
      header: FHeader.nested(
        title: Text(context.tr('sessions.editSessionTitle')),
        prefixes: [
          FHeaderAction.back(onPress: _isSaving ? null : () => context.pop()),
        ],
      ),
      child: SafeArea(
        top: false,
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Session name
                  FTextField(
                    control: FTextFieldControl.managed(
                      controller: _nameController,
                    ),
                    label: Text(context.tr('sessions.sessionNameLabel')),
                    hint: context.tr('sessions.sessionNameHint'),
                    enabled: !_isSaving,
                    textInputAction: TextInputAction.done,
                  ),
                  const SizedBox(height: 20),

                  // Location (Disabled, mirroring NewSessionScreen)
                  FTextField(
                    control: FTextFieldControl.managed(
                      controller: _locationController,
                    ),
                    label: Text(context.tr('sessions.sessionLocationLabel')),
                    description: Text(
                      context.tr('sessions.locationDisabledNote'),
                    ),
                    hint: context.tr('sessions.locationHint'),
                    enabled: false,
                  ),
                  const SizedBox(height: 20),

                  // Visibility selector (Dropdown)
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        context.tr('sessions.sessionVisibilityLabel'),
                        style: context.theme.typography.body.sm.copyWith(
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      const SizedBox(height: 6),
                      PopupMenuButton<ClimbSessionVisibility>(
                        initialValue: _visibility,
                        onSelected: _isSaving
                            ? null
                            : (visibility) =>
                                  setState(() => _visibility = visibility),
                        color: context.theme.colors.background,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(color: context.theme.colors.border),
                        ),
                        itemBuilder: (context) =>
                            ClimbSessionVisibility.values.map((v) {
                              final isSelected = _visibility == v;
                              final icon = switch (v) {
                                ClimbSessionVisibility.public =>
                                  FLucideIcons.globe,
                                ClimbSessionVisibility.friends =>
                                  FLucideIcons.users,
                                ClimbSessionVisibility.private =>
                                  FLucideIcons.lock,
                              };
                              return PopupMenuItem(
                                value: v,
                                child: Row(
                                  children: [
                                    Icon(icon, size: 16),
                                    const SizedBox(width: 10),
                                    Text(
                                      context.tr(v.translationKey),
                                      style: context.theme.typography.body.sm
                                          .copyWith(
                                            fontWeight: isSelected
                                                ? FontWeight.bold
                                                : FontWeight.normal,
                                          ),
                                    ),
                                  ],
                                ),
                              );
                            }).toList(),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 12,
                          ),
                          decoration: BoxDecoration(
                            color: context.theme.colors.background,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(
                              color: context.theme.colors.border,
                            ),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Row(
                                children: [
                                  Icon(
                                    switch (_visibility) {
                                      ClimbSessionVisibility.public =>
                                        FLucideIcons.globe,
                                      ClimbSessionVisibility.friends =>
                                        FLucideIcons.users,
                                      ClimbSessionVisibility.private =>
                                        FLucideIcons.lock,
                                    },
                                    size: 16,
                                    color: context.theme.colors.mutedForeground,
                                  ),
                                  const SizedBox(width: 10),
                                  Text(
                                    context.tr(_visibility.translationKey),
                                    style: context.theme.typography.body.sm,
                                  ),
                                ],
                              ),
                              const Icon(FLucideIcons.chevronDown, size: 16),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),

                  if (_errorMessage != null) ...[
                    const SizedBox(height: 16),
                    Text(
                      _errorMessage!,
                      style: context.theme.typography.body.sm.copyWith(
                        color: context.theme.colors.destructive,
                      ),
                    ),
                  ],

                  const SizedBox(height: 36),

                  // Save button
                  FButton(
                    onPress: (_isSaving || isNameEmpty) ? null : _submit,
                    prefix: _isSaving
                        ? const Padding(
                            padding: EdgeInsets.only(right: 8),
                            child: FCircularProgress(
                              size: FCircularProgressSizeVariant.sm,
                            ),
                          )
                        : const Padding(
                            padding: EdgeInsets.only(right: 8),
                            child: Icon(FLucideIcons.check, size: 16),
                          ),
                    child: Text(context.tr('common.save')),
                  ),
                ],
              ).animate().fadeIn(duration: 250.ms).slideY(begin: 0.04, end: 0),
            ),
          ),
        ),
      ),
    );
  }
}
