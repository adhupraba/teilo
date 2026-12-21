import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/account/data/account_repository.dart';
import 'package:teilo/features/account/presentation/widgets/settings_row.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Profile edit screen (`ui-spec.md` §5.22).
class ProfileEditScreen extends ConsumerStatefulWidget {
  /// Creates the Profile edit screen.
  const new({super.key});

  @override
  ConsumerState<ProfileEditScreen> createState() => _ProfileEditScreenState();
}

class _ProfileEditScreenState extends ConsumerState<ProfileEditScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  bool _initialized = false;
  bool _suppressName = false;
  bool _saving = false;
  String? _saveError;
  int _selectedColor = 0;

  @override
  void initState() {
    super.initState();
    _nameController.addListener(_onNameChanged);
  }

  @override
  void dispose() {
    _nameController
      ..removeListener(_onNameChanged)
      ..dispose();
    _emailController.dispose();
    super.dispose();
  }

  void _onNameChanged() {
    if (_suppressName || !mounted) {
      return;
    }
    setState(() {});
  }

  void _initializeFromProfile(AccountProfileData data) {
    final profile = data.profile;
    _suppressName = true;
    _nameController.text = profile.displayName;
    _suppressName = false;
    _emailController.text = profile.email;
    final validColor =
        profile.avatarColor >= 0 &&
        profile.avatarColor < TeiloIcons.avatarTones.length;
    _selectedColor = validColor
        ? profile.avatarColor
        : deterministicAvatarColor(profile.id);
    _initialized = true;
  }

  void _goBack() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop();
      } else {
        router.go(TeiloRoutes.account);
      }
      return;
    }
    Navigator.maybePop(context);
  }

  String? _nameError(AppLocalizations l10n, String trimmed) {
    if (trimmed.isEmpty) {
      return l10n.errorEnterName;
    }
    if (trimmed.runes.length > 80) {
      return l10n.errorNameTooLong;
    }
    return null;
  }

  String _swatchLabel(AppLocalizations l10n, int index) {
    return switch (index) {
      0 => l10n.newGroupColourSignal,
      1 => l10n.newGroupColourPaper,
      2 => l10n.newGroupColourAcid,
      3 => l10n.newGroupColourRose,
      _ => l10n.newGroupColourGraphite,
    };
  }

  Future<void> _save(String trimmed) async {
    if (_saving) {
      return;
    }
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      await ref
          .read(accountRepositoryProvider)
          .saveProfile(displayName: trimmed, avatarColor: _selectedColor);
      if (!mounted) {
        return;
      }
      ref
          .read(noticeControllerProvider.notifier)
          .enqueue(const NoticeEvent.profileSaved());
      final router = GoRouter.maybeOf(context);
      if (router != null) {
        if (router.canPop()) {
          router.pop();
        } else {
          router.go(TeiloRoutes.account);
        }
      } else if (Navigator.canPop(context)) {
        Navigator.of(context).pop();
      }
    } on Object {
      if (!mounted) {
        return;
      }
      final l10n = AppLocalizations.of(context)!;
      setState(() {
        _saving = false;
        _saveError = l10n.errorUnknown;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final profileData = ref.watch(accountProfileProvider).value;
    if (!_initialized && profileData != null) {
      _initializeFromProfile(profileData);
    }
    final email = _emailController.text;
    final trimmed = _nameController.text.trim();
    final nameError = _nameError(l10n, trimmed);
    final initials = profileInitials(trimmed, fallback: profileInitials(email));
    final tone = profileAvatarTone(_selectedColor);
    final previewName = trimmed.isEmpty
        ? (profileData?.profile.displayName ?? '')
        : trimmed;
    final padding = MediaQuery.paddingOf(context);
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    final desiredTop = isIos
        ? TeiloSizes.safeContentTopIos
        : TeiloSizes.safeContentTopAndroid;
    final top = math.max(0, desiredTop - padding.top) + padding.top;
    final left = math.max(TeiloSpacing.screenHorizontal, padding.left);
    final right = math.max(TeiloSpacing.screenHorizontal, padding.right);
    final bottom = padding.bottom + TeiloSpacing.x20;
    final canSave = nameError == null && !_saving && _initialized;

    return Scaffold(
      key: const Key('profile-edit-screen'),
      backgroundColor: TeiloColors.graphite,
      body: SingleChildScrollView(
        key: const Key('profile-edit-scroll'),
        padding: EdgeInsets.fromLTRB(left, top, right, bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            StaggeredEntrance(
              0,
              _AccountTopBar(
                backKey: const Key('profile-edit-back'),
                onBack: _goBack,
              ),
            ),
            const SizedBox(height: TeiloSpacing.x6),
            StaggeredEntrance(
              1,
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    l10n.profileKicker.toUpperCase(),
                    key: const Key('profile-kicker'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.labelMono,
                  ),
                  const SizedBox(height: TeiloSpacing.x3),
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.profileTitle,
                      key: const Key('profile-title'),
                      style: TeiloTypography.title,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: TeiloSpacing.x6),
            StaggeredEntrance(
              2,
              TeiloTile(
                key: const Key('profile-preview-tile'),
                padding: const EdgeInsets.fromLTRB(
                  TeiloSpacing.x8,
                  TeiloSpacing.x10,
                  TeiloSpacing.x8,
                  TeiloSpacing.x9,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    TeiloAvatar(initials, tone, size: TeiloSizes.avatarLarge),
                    const SizedBox(height: TeiloSpacing.x4),
                    Text(
                      previewName,
                      key: const Key('profile-preview-name'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TeiloTypography.bodyGroupName,
                    ),
                    const SizedBox(height: TeiloSpacing.x1),
                    Text(
                      email.toUpperCase(),
                      key: const Key('profile-preview-email'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      textAlign: TextAlign.center,
                      style: TeiloTypography.labelMono,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: TeiloSpacing.x5),
            StaggeredEntrance(
              3,
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  TeiloField(
                    l10n.displayNameLabel,
                    _nameController,
                    key: const Key('profile-name-field'),
                    placeholder: l10n.displayNamePlaceholder,
                    autofillHints: const <String>[AutofillHints.name],
                    errorText: nameError,
                  ),
                  const SizedBox(height: TeiloSpacing.x7),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          l10n.profileAvatarColour.toUpperCase(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TeiloTypography.labelMono,
                        ),
                      ),
                      const SizedBox(width: TeiloSpacing.x4),
                      Flexible(
                        child: Text(
                          l10n.profileAvatarColourHint.toUpperCase(),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          style: TeiloTypography.labelMonoSmall.copyWith(
                            color: TeiloColors.faint,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: TeiloSpacing.x4),
                  Row(
                    children: <Widget>[
                      for (
                        var index = 0;
                        index < TeiloIcons.avatarTones.length;
                        index++
                      ) ...<Widget>[
                        if (index > 0) const SizedBox(width: TeiloSpacing.x6),
                        _AvatarSwatch(
                          index: index,
                          selected: _selectedColor == index,
                          label: _swatchLabel(l10n, index),
                          onTap: () {
                            setState(() {
                              _selectedColor = index;
                            });
                          },
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: TeiloSpacing.x6),
            StaggeredEntrance(
              4,
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  TeiloField(
                    l10n.profileEmailLabel,
                    _emailController,
                    key: const Key('profile-email-field'),
                    readOnly: true,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const <String>[AutofillHints.email],
                  ),
                  const SizedBox(height: TeiloSpacing.x4),
                  Text(
                    l10n.profileEmailNote,
                    key: const Key('profile-email-note'),
                    style: TeiloTypography.hintText,
                  ),
                  if (_saveError != null) ...<Widget>[
                    const SizedBox(height: TeiloSpacing.x4),
                    Text(
                      _saveError!,
                      key: const Key('profile-save-error'),
                      style: TeiloTypography.labelMonoSmall.copyWith(
                        color: TeiloColors.rose,
                      ),
                    ),
                  ],
                  const SizedBox(height: TeiloSpacing.x6),
                  TeiloCta(
                    l10n.profileSave,
                    key: const Key('profile-save'),
                    state: _saving
                        ? TeiloCtaState.busy
                        : canSave
                        ? TeiloCtaState.idle
                        : TeiloCtaState.disabled,
                    onBusyLabel: l10n.profileSaving,
                    onTap: canSave ? () => unawaited(_save(trimmed)) : null,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AccountTopBar extends StatelessWidget {
  const new({required this.backKey, required this.onBack});

  final Key backKey;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    final backIcon = isIos ? LucideIcons.chevronLeft : LucideIcons.arrowLeft;
    return Row(
      children: <Widget>[
        TeiloKey(
          '',
          key: backKey,
          icon: backIcon,
          semanticLabel: l10n.back,
          onTap: onBack,
        ),
        Expanded(
          child: Center(
            child: Text(
              l10n.tabAccount.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TeiloTypography.labelMono,
            ),
          ),
        ),
        const SizedBox(width: TeiloSizes.minTouchTarget),
      ],
    );
  }
}

class _AvatarSwatch extends StatelessWidget {
  const new({
    required this.index,
    required this.selected,
    required this.label,
    required this.onTap,
  });

  final int index;
  final bool selected;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final motion = TeiloMotion.resolve(context);
    final tone = TeiloIcons.avatarTones[index];
    final transparent = TeiloColors.paper.withValues(alpha: TeiloAlphas.none);
    return TeiloInteractive(
      key: Key('profile-swatch-$index'),
      onTap: onTap,
      semanticLabel: label,
      selected: selected,
      borderRadius: TeiloBorders.all(TeiloRadii.key),
      pressedScale: TeiloComponentMetrics.pressedScaleTile,
      minWidth: TeiloSizes.minTouchTarget,
      minHeight: TeiloSizes.minTouchTarget,
      child: Center(
        child: AnimatedScale(
          key: Key('profile-swatch-$index-scale'),
          duration: motion.emphasized,
          curve: motion.springCurve,
          scale: selected ? TeiloComponentMetrics.colourSwatchSelectedScale : 1,
          child: AnimatedContainer(
            duration: motion.quick,
            curve: motion.easeStandard,
            width: TeiloSizes.colourSwatchSize,
            height: TeiloSizes.colourSwatchSize,
            decoration: BoxDecoration(
              color: TeiloToneColors.fill(tone),
              borderRadius: TeiloBorders.all(TeiloRadii.key),
              border: Border.all(
                color: selected ? TeiloColors.paper : transparent,
                width: TeiloComponentMetrics.colourSwatchBorderWidth,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
