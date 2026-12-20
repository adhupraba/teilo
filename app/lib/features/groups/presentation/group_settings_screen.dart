import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/api/models/models.dart' show UpdateGroupRequest;
import 'package:teilo/core/ledger/balance_calculator.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/common/presentation/confirm_sheet.dart';
import 'package:teilo/features/groups/data/group_detail_repository.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/groups/data/invites_repository.dart';
import 'package:teilo/features/groups/presentation/widgets/currency_picker.dart';
import 'package:teilo/features/groups/presentation/widgets/icon_colour_picker.dart';
import 'package:teilo/features/groups/presentation/widgets/owner_rules.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Group settings screen (`ui-spec.md` §5.25).
class GroupSettingsScreen extends ConsumerWidget {
  /// Creates the Group settings screen for [groupId].
  const new({super.key, required this.groupId});

  /// Group identifier from the route path.
  final String groupId;

  void _goBack(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop();
      } else {
        router.go(TeiloRoutes.group(groupId));
      }
      return;
    }
    Navigator.maybePop(context);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(groupSettingsProvider(groupId));
    final data = state.value;
    final padding = MediaQuery.paddingOf(context);
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    final desiredTop = isIos
        ? TeiloSizes.safeContentTopIos
        : TeiloSizes.safeContentTopAndroid;
    final top = math.max(0, desiredTop - padding.top) + padding.top;
    final left = math.max(TeiloSpacing.screenHorizontal, padding.left);
    final right = math.max(TeiloSpacing.screenHorizontal, padding.right);
    final bottom = padding.bottom + TeiloSpacing.x20;

    if (data == null) {
      final detailState = ref.watch(groupDetailProvider(groupId));
      return Scaffold(
        key: const Key('group-settings-screen'),
        backgroundColor: TeiloColors.graphite,
        body: SingleChildScrollView(
          key: const Key('group-settings-scroll'),
          padding: EdgeInsets.fromLTRB(left, top, right, bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _SettingsTopBar(
                title: l10n.groupSettingsTitle.toUpperCase(),
                onBack: () => _goBack(context),
              ),
              const SizedBox(height: TeiloSpacing.x6),
              if (detailState.isError)
                TeiloTile(
                  key: const Key('group-settings-error'),
                  padding: const EdgeInsets.all(TeiloSpacing.x8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Text(
                        l10n.groupLoadErrorKicker.toUpperCase(),
                        style: TeiloTypography.labelMono,
                      ),
                      const SizedBox(height: TeiloSpacing.x4),
                      Text(
                        l10n.groupLoadErrorBody,
                        style: TeiloTypography.emptyBody,
                      ),
                      const SizedBox(height: TeiloSpacing.x5),
                      Align(
                        alignment: Alignment.centerLeft,
                        child: IntrinsicWidth(
                          child: TeiloKey(
                            l10n.retry,
                            key: const Key('group-settings-retry'),
                            variant: TeiloKeyVariant.signal,
                            onTap: () {
                              unawaited(
                                ref
                                    .read(groupDetailProvider(groupId).notifier)
                                    .retry(),
                              );
                            },
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              else
                const _SettingsLoadingCard(),
            ],
          ),
        ),
      );
    }

    if (data.left) {
      return Scaffold(
        key: const Key('group-settings-screen'),
        backgroundColor: TeiloColors.graphite,
        body: SingleChildScrollView(
          key: const Key('group-settings-scroll'),
          padding: EdgeInsets.fromLTRB(left, top, right, bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _SettingsTopBar(
                title: l10n
                    .settingsTopbarTitle(data.group.name, data.group.currency)
                    .toUpperCase(),
                onBack: () => _goBack(context),
              ),
              const SizedBox(height: TeiloSpacing.x6),
              TeiloTile(
                key: const Key('settings-unavailable'),
                padding: const EdgeInsets.all(TeiloSpacing.x8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      l10n.groupReadOnlyKicker.toUpperCase(),
                      style: TeiloTypography.labelMono,
                    ),
                    const SizedBox(height: TeiloSpacing.x4),
                    Text(
                      l10n.groupReadOnlyBody,
                      style: TeiloTypography.emptyBody,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Scaffold(
      key: const Key('group-settings-screen'),
      backgroundColor: TeiloColors.graphite,
      body: _GroupSettingsContent(
        key: ValueKey<String>('group-settings-${data.group.id}'),
        groupId: groupId,
        data: data,
      ),
    );
  }
}

class _SettingsLoadingCard extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return TeiloTile(
      key: const Key('group-settings-loading'),
      padding: const EdgeInsets.all(TeiloSpacing.x8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const TeiloSkeleton(height: TeiloSizes.avatarLarge),
          const SizedBox(height: TeiloSpacing.x4),
          Text(l10n.groupLoadLoading, style: TeiloTypography.labelMono),
        ],
      ),
    );
  }
}

/// Live group preview tile for Group settings with a token-driven colour
/// transition and reduced-motion collapse.
class GroupSettingsPreviewTile extends StatelessWidget {
  /// Creates a live preview tile for [tone], [icon] and [code].
  const new({
    super.key,
    required this.tone,
    required this.icon,
    required this.code,
  });

  /// Tone class for the tile fill.
  final TeiloTone tone;

  /// Optional curated glyph; falls back to [code] monogram.
  final IconData? icon;

  /// 1–2 character monogram fallback.
  final String code;

  @override
  Widget build(BuildContext context) {
    final motion = TeiloMotion.resolve(context);
    final foreground = TeiloToneColors.foreground(tone);
    const iconSize =
        TeiloSizes.groupTileXl * TeiloComponentMetrics.groupTileIconFactorLarge;
    return AnimatedContainer(
      duration: motion.emphasized,
      curve: motion.easeStandard,
      width: TeiloSizes.groupTileXl,
      height: TeiloSizes.groupTileXl,
      padding: const EdgeInsets.all(
        TeiloSizes.groupTileXl * TeiloComponentMetrics.tileInsetFactor,
      ),
      decoration: BoxDecoration(
        color: TeiloToneColors.fill(tone),
        borderRadius: TeiloBorders.all(TeiloRadii.groupTileXl),
      ),
      alignment: Alignment.center,
      child: icon != null
          ? Icon(icon, size: iconSize, color: foreground)
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                code.toUpperCase(),
                maxLines: 1,
                style: TeiloTypography.groupTileMonogramXl.copyWith(
                  color: foreground,
                ),
              ),
            ),
    );
  }
}

class _GroupSettingsContent extends ConsumerStatefulWidget {
  const new({super.key, required this.groupId, required this.data});

  final String groupId;
  final GroupSettingsData data;

  @override
  ConsumerState<_GroupSettingsContent> createState() =>
      _GroupSettingsContentState();
}

class _GroupSettingsContentState extends ConsumerState<_GroupSettingsContent> {
  late final TextEditingController _nameController;
  late String _lastProviderName;
  late String _lastRequestedName;
  bool _suppressName = false;
  String? _iconOverride;
  int? _colorOverride;
  String? _currencyOverride;
  bool? _simplifyOverride;
  bool? _mutedOverride;
  Future<void> _actionQueue = Future<void>.value();
  String? _notice;
  bool _inviteRefreshTriggered = false;

  @override
  void initState() {
    super.initState();
    final group = widget.data.group;
    _nameController = TextEditingController(text: group.name)
      ..addListener(_onNameChanged);
    _lastProviderName = group.name;
    _lastRequestedName = group.name;
  }

  @override
  void didUpdateWidget(covariant _GroupSettingsContent oldWidget) {
    super.didUpdateWidget(oldWidget);
    final newName = widget.data.group.name;
    if (newName != _lastProviderName) {
      final current = _nameController.text.trim();
      if (current == _lastProviderName) {
        _setNameSilently(newName);
        _lastRequestedName = newName;
      }
      _lastProviderName = newName;
    }
  }

  @override
  void dispose() {
    _nameController
      ..removeListener(_onNameChanged)
      ..dispose();
    super.dispose();
  }

  void _setNameSilently(String name) {
    _suppressName = true;
    _nameController.text = name;
    _suppressName = false;
  }

  String get _effectiveNameForSave {
    final trimmed = _nameController.text.trim();
    if (trimmed.isEmpty || trimmed.runes.length > 80) {
      return widget.data.group.name;
    }
    return trimmed;
  }

  void _onNameChanged() {
    if (_suppressName || !mounted) {
      return;
    }
    final trimmed = _nameController.text.trim();
    setState(() {});
    if (trimmed.isEmpty || trimmed.runes.length > 80) {
      return;
    }
    if (trimmed == _lastRequestedName) {
      return;
    }
    _lastRequestedName = trimmed;
    _persistGroupUpdate(rollback: _rollbackName);
  }

  void _rollbackName() {
    final name = widget.data.group.name;
    _lastRequestedName = name;
    _setNameSilently(name);
  }

  String? _nameError(AppLocalizations l10n, String name) {
    if (name.isEmpty) {
      return l10n.errorEnterGroupName;
    }
    if (name.runes.length > 80) {
      return l10n.errorGroupNameTooLong;
    }
    return null;
  }

  void _persistGroupUpdate({VoidCallback? rollback}) {
    final group = widget.data.group;
    final request = UpdateGroupRequest(
      name: _effectiveNameForSave,
      currency: _currencyOverride ?? group.currency,
      icon: _iconOverride ?? group.icon,
      color: _colorOverride ?? group.color,
      simplifyDebts: _simplifyOverride ?? group.simplifyDebts,
      baseVersion: group.serverVersion,
    );
    _enqueueAction(
      action: () => ref
          .read(groupsRepositoryProvider)
          .updateGroup(widget.groupId, request),
      rollback: rollback,
    );
  }

  void _enqueueAction({
    required Future<void> Function() action,
    VoidCallback? rollback,
  }) {
    _actionQueue = _actionQueue.then((_) async {
      try {
        await action();
      } on Object catch (error) {
        if (!mounted) {
          return;
        }
        final l10n = AppLocalizations.of(context)!;
        setState(() {
          rollback?.call();
          _notice = failureNoticeMessage(l10n, error);
        });
      }
    });
  }

  void _onIconChanged(String value) {
    final current = _iconOverride ?? widget.data.group.icon;
    if (value == current) {
      return;
    }
    setState(() {
      _iconOverride = value;
    });
    _persistGroupUpdate(rollback: () => _iconOverride = null);
  }

  void _onColorChanged(int value) {
    final current = _colorOverride ?? widget.data.group.color;
    if (value == current) {
      return;
    }
    setState(() {
      _colorOverride = value;
    });
    _persistGroupUpdate(rollback: () => _colorOverride = null);
  }

  void _onSimplifyChanged(bool value) {
    setState(() {
      _simplifyOverride = value;
    });
    _persistGroupUpdate(rollback: () => _simplifyOverride = null);
  }

  void _onMutedChanged(bool value) {
    setState(() {
      _mutedOverride = value;
    });
    _enqueueAction(
      action: () =>
          ref.read(groupsRepositoryProvider).setMuted(widget.groupId, value),
      rollback: () => _mutedOverride = null,
    );
  }

  Future<void> _openCurrencyPicker(String selectedCode) async {
    final catalog = ref.read(currencyCatalogProvider).value;
    if (catalog == null) {
      return;
    }
    final selected = await showGeneralDialog<String>(
      context: context,
      barrierColor: TeiloColors.graphite.withValues(alpha: TeiloAlphas.none),
      transitionDuration: TeiloMotion.resolve(context).standard,
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        return Material(
          type: MaterialType.transparency,
          child: _CurrencyPickerSheet(
            catalog: catalog,
            selected: selectedCode,
            onSelected: (code) => Navigator.of(dialogContext).pop(code),
            onCancel: () => Navigator.of(dialogContext).pop(),
          ),
        );
      },
    );
    if (selected == null || !mounted) {
      return;
    }
    final current = _currencyOverride ?? widget.data.group.currency;
    if (selected == current) {
      return;
    }
    setState(() {
      _currencyOverride = selected;
    });
    _persistGroupUpdate(rollback: () => _currencyOverride = null);
  }

  Future<void> _requestLeave() async {
    final data = widget.data;
    await showConfirmSheet(
      context,
      kind: ConfirmKind.leaveGroup,
      groupName: data.group.name,
      onConfirm: () => unawaited(_leave()),
    );
  }

  Future<void> _leave() async {
    final groupName = widget.data.group.name;
    try {
      await ref.read(groupsRepositoryProvider).leaveGroup(widget.groupId);
      if (!mounted) {
        return;
      }
      ref
          .read(noticeControllerProvider.notifier)
          .enqueue(
            NoticeEvent.groupLeft(
              groupId: widget.groupId,
              groupName: groupName,
            ),
          );
      _goGroups();
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      final l10n = AppLocalizations.of(context)!;
      setState(() {
        _notice = failureNoticeMessage(l10n, error);
      });
    }
  }

  Future<void> _requestDelete() async {
    final data = widget.data;
    await showConfirmSheet(
      context,
      kind: ConfirmKind.deleteGroup,
      groupName: data.group.name,
      onConfirm: () => unawaited(_delete(data)),
    );
  }

  Future<void> _delete(GroupSettingsData data) async {
    final groupName = data.group.name;
    try {
      await ref
          .read(groupsRepositoryProvider)
          .deleteGroup(widget.groupId, data.group.serverVersion);
      if (!mounted) {
        return;
      }
      ref
          .read(noticeControllerProvider.notifier)
          .enqueue(
            NoticeEvent.groupDeleted(
              groupId: widget.groupId,
              groupName: groupName,
            ),
          );
      _goGroups();
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      final l10n = AppLocalizations.of(context)!;
      setState(() {
        _notice = failureNoticeMessage(l10n, error);
      });
    }
  }

  void _goGroups() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go(TeiloRoutes.groups);
      return;
    }
    Navigator.maybePop(context);
  }

  void _openMembers() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      unawaited(router.push(TeiloRoutes.groupMembers(widget.groupId)));
    }
  }

  void _goBack() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop();
      } else {
        router.go(TeiloRoutes.group(widget.groupId));
      }
      return;
    }
    Navigator.maybePop(context);
  }

  Future<void> _refreshInvites() async {
    if (!mounted) {
      return;
    }
    try {
      await ref.read(invitesRepositoryProvider).listActive(widget.groupId);
    } on Object {
      // Offline or failed refresh keeps the locally cached active links.
    }
  }

  void _scheduleOverrideCleanup(GroupSettingsData data) {
    final group = data.group;
    final matched =
        (_iconOverride != null && _iconOverride == group.icon) ||
        (_colorOverride != null && _colorOverride == group.color) ||
        (_currencyOverride != null && _currencyOverride == group.currency) ||
        (_simplifyOverride != null &&
            _simplifyOverride == group.simplifyDebts) ||
        (_mutedOverride != null &&
            _mutedOverride == (data.ownMembership?.muted ?? false));
    if (!matched) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final latest = widget.data;
      if ((_iconOverride != null && _iconOverride == latest.group.icon) ||
          (_colorOverride != null && _colorOverride == latest.group.color) ||
          (_currencyOverride != null &&
              _currencyOverride == latest.group.currency) ||
          (_simplifyOverride != null &&
              _simplifyOverride == latest.group.simplifyDebts) ||
          (_mutedOverride != null &&
              _mutedOverride == (latest.ownMembership?.muted ?? false))) {
        setState(() {
          if (_iconOverride == latest.group.icon) {
            _iconOverride = null;
          }
          if (_colorOverride == latest.group.color) {
            _colorOverride = null;
          }
          if (_currencyOverride == latest.group.currency) {
            _currencyOverride = null;
          }
          if (_simplifyOverride == latest.group.simplifyDebts) {
            _simplifyOverride = null;
          }
          if (_mutedOverride == (latest.ownMembership?.muted ?? false)) {
            _mutedOverride = null;
          }
        });
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final data = widget.data;
    final group = data.group;
    final padding = MediaQuery.paddingOf(context);
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    final desiredTop = isIos
        ? TeiloSizes.safeContentTopIos
        : TeiloSizes.safeContentTopAndroid;
    final top = math.max(0, desiredTop - padding.top) + padding.top;
    final left = math.max(TeiloSpacing.screenHorizontal, padding.left);
    final right = math.max(TeiloSpacing.screenHorizontal, padding.right);
    final bottom = padding.bottom + TeiloSpacing.x20;
    _scheduleOverrideCleanup(data);
    if (!_inviteRefreshTriggered) {
      _inviteRefreshTriggered = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          unawaited(_refreshInvites());
        }
      });
    }

    final hasRows = data.hasRowsIncludingDeleted;
    final trimmedName = _nameController.text.trim();
    final nameError = _nameError(l10n, trimmedName);
    final displayName = nameError == null && trimmedName.isNotEmpty
        ? trimmedName
        : group.name;
    final monogram = groupMonogramFor(
      trimmedName,
      fallback: l10n.groupsMonogramFallback,
    );
    final effectiveIcon = _iconOverride ?? group.icon;
    final effectiveColor = _colorOverride ?? group.color;
    final effectiveCurrency = _currencyOverride ?? group.currency;
    final simplify = _simplifyOverride ?? group.simplifyDebts;
    final muted = _mutedOverride ?? (data.ownMembership?.muted ?? false);
    final tone = groupToneForColor(effectiveColor);
    final ownerName = memberDisplayName(
      userId: data.ownerUserId,
      currentUserId: data.currentUserId,
      profiles: data.profiles,
      l10n: l10n,
    );
    final ownerLine = ownerLineText(
      ownerUserId: data.ownerUserId,
      currentUserId: data.currentUserId,
      profiles: data.profiles,
      l10n: l10n,
    );
    final leaveReason = leaveBlockReason(
      left: data.left,
      activeMemberCount: data.activeMemberCount,
      pairwiseZero: BalanceCalculator.pairwiseZeroFor(
        data.currentUserId,
        data.ledger.pairwiseEdges,
      ),
    );
    final deleteReason = deleteBlockReason(
      left: data.left,
      isOwner: data.isOwner,
      hasAnyRows: hasRows,
    );
    final leaveEnabled = leaveReason == LeaveBlockReason.none;
    final deleteEnabled = deleteReason == DeleteBlockReason.none;

    final String leaveHint;
    switch (leaveReason) {
      case LeaveBlockReason.none:
        leaveHint = l10n.settingsLeaveEnabledHint;
      case LeaveBlockReason.onlyMember:
        leaveHint = l10n.settingsLeaveOnlyMemberHint;
      case LeaveBlockReason.nonZeroBalance:
        leaveHint = l10n.settingsLeaveBalanceHint;
      case LeaveBlockReason.unavailable:
        leaveHint = l10n.settingsLeaveBalanceHint;
    }
    final String deleteHint;
    switch (deleteReason) {
      case DeleteBlockReason.none:
        deleteHint = l10n.settingsDeleteEnabledHint;
      case DeleteBlockReason.notOwner:
        deleteHint = l10n.settingsDeleteOwnerHint(ownerName);
      case DeleteBlockReason.hasRows:
        deleteHint = l10n.settingsDeleteNotEmptyHint;
      case DeleteBlockReason.unavailable:
        deleteHint = l10n.settingsDeleteOwnerHint(ownerName);
    }

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        SingleChildScrollView(
          key: const Key('group-settings-scroll'),
          padding: EdgeInsets.fromLTRB(left, top, right, bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              StaggeredEntrance(
                0,
                _SettingsTopBar(
                  title: l10n
                      .settingsTopbarTitle(displayName, effectiveCurrency)
                      .toUpperCase(),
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
                      ownerLine.toUpperCase(),
                      key: const Key('settings-owner-line'),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TeiloTypography.labelMono,
                    ),
                    const SizedBox(height: TeiloSpacing.x3),
                    Semantics(
                      header: true,
                      child: Text(
                        l10n.groupSettingsTitle,
                        key: const Key('settings-title'),
                        style: TeiloTypography.title,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(vertical: TeiloSpacing.x7),
                child: Center(
                  child: GroupSettingsPreviewTile(
                    key: const Key('settings-preview'),
                    tone: tone,
                    icon: groupIconFor(effectiveIcon),
                    code: monogram,
                  ),
                ),
              ),
              TeiloField(
                l10n.newGroupNameLabel,
                _nameController,
                key: const Key('settings-name-field'),
                placeholder: l10n.settingsNamePlaceholder,
                errorText: nameError,
              ),
              const SizedBox(height: TeiloSpacing.x7),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      l10n.settingsIconLabel.toUpperCase(),
                      style: TeiloTypography.labelMono,
                    ),
                  ),
                  const SizedBox(width: TeiloSpacing.x4),
                  Text(
                    l10n.settingsIconHint.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.labelMonoSmall.copyWith(
                      color: TeiloColors.faint,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: TeiloSpacing.x4),
              GroupIconPicker(
                icon: effectiveIcon,
                monogram: monogram,
                autoLabel: l10n.settingsIconMonogram,
                onChanged: _onIconChanged,
              ),
              const SizedBox(height: TeiloSpacing.x7),
              Text(
                l10n.settingsColourLabel.toUpperCase(),
                style: TeiloTypography.labelMono,
              ),
              const SizedBox(height: TeiloSpacing.x4),
              GroupColourPicker(
                color: effectiveColor,
                onChanged: _onColorChanged,
              ),
              const SizedBox(height: TeiloSpacing.x8),
              _SettingsRowsTile(
                children: <Widget>[
                  _CurrencyRow(
                    currencyCode: effectiveCurrency,
                    locked: hasRows,
                    onChange: () =>
                        unawaited(_openCurrencyPicker(effectiveCurrency)),
                  ),
                  _ToggleRow(
                    interactiveKey: const Key('settings-simplify'),
                    title: l10n.newGroupSimplifyTitle,
                    subtitle: l10n.newGroupSimplifySubtitle,
                    value: simplify,
                    onChanged: _onSimplifyChanged,
                  ),
                  _ToggleRow(
                    interactiveKey: const Key('settings-mute'),
                    title: l10n.settingsMuteTitle,
                    subtitle: l10n.settingsMuteSubtitle,
                    value: muted,
                    onChanged: _onMutedChanged,
                  ),
                  _MembersRow(
                    subtitle: l10n.settingsMembersMeta(
                      data.activeMemberCount,
                      data.activeInvites.length,
                    ),
                    onTap: _openMembers,
                  ),
                ],
              ),
              const SizedBox(height: TeiloSpacing.x4),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: TeiloSpacing.x1,
                ),
                child: Text(
                  l10n.settingsCurrencyNote,
                  key: const Key('settings-currency-note'),
                  style: TeiloTypography.hintText,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(
                  top: TeiloSpacing.sectionHeaderTop,
                  bottom: TeiloSpacing.x5,
                  left: TeiloSpacing.x1,
                  right: TeiloSpacing.x1,
                ),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        l10n.settingsDangerZone.toUpperCase(),
                        style: TeiloTypography.labelMono,
                      ),
                    ),
                    const SizedBox(width: TeiloSpacing.x4),
                    Text(
                      l10n.settingsCareful.toUpperCase(),
                      style: TeiloTypography.labelMonoSmall.copyWith(
                        color: TeiloColors.faint,
                      ),
                    ),
                  ],
                ),
              ),
              _SettingsRowsTile(
                children: <Widget>[
                  _DangerRow(
                    interactiveKey: const Key('settings-leave'),
                    title: l10n.settingsLeaveTitle,
                    hint: leaveHint,
                    enabled: leaveEnabled,
                    onTap: () => unawaited(_requestLeave()),
                  ),
                  _DangerRow(
                    interactiveKey: const Key('settings-delete'),
                    title: l10n.settingsDeleteTitle,
                    hint: deleteHint,
                    enabled: deleteEnabled,
                    danger: true,
                    onTap: () => unawaited(_requestDelete()),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (_notice != null)
          Positioned(
            left: TeiloSpacing.x6,
            right: TeiloSpacing.x6,
            bottom: padding.bottom + TeiloSpacing.x12,
            child: TeiloNoticeToast(_notice!, () {
              setState(() {
                _notice = null;
              });
            }, key: const Key('settings-notice')),
          ),
      ],
    );
  }
}

class _CurrencyPickerSheet extends StatelessWidget {
  const new({
    required this.catalog,
    required this.selected,
    required this.onSelected,
    required this.onCancel,
  });

  final CurrencyCatalog catalog;
  final String selected;
  final ValueChanged<String> onSelected;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return TeiloSheet(
      key: const Key('settings-currency-sheet'),
      title: l10n.settingsCurrencySheetTitle,
      cancelLabel: l10n.cancel,
      onCancel: onCancel,
      onDismiss: onCancel,
      dismissSemanticLabel: l10n.dismiss,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          CurrencyPicker(
            catalog: catalog,
            selected: selected,
            onSelected: onSelected,
          ),
          const SizedBox(height: TeiloSpacing.x5),
          Text(l10n.settingsCurrencyNote, style: TeiloTypography.hintText),
        ],
      ),
    );
  }
}

class _SettingsTopBar extends StatelessWidget {
  const new({required this.title, required this.onBack});

  final String title;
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
          key: const Key('settings-back'),
          icon: backIcon,
          semanticLabel: l10n.back,
          onTap: onBack,
        ),
        Expanded(
          child: Center(
            child: Text(
              title,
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

class _SettingsRowsTile extends StatelessWidget {
  const new({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return TeiloTile(
      borderRadius: TeiloRadii.xl,
      child: ClipRRect(
        borderRadius: TeiloBorders.all(TeiloRadii.xl),
        child: Column(
          children: <Widget>[
            for (var index = 0; index < children.length; index++) ...<Widget>[
              if (index > 0)
                Container(
                  height: TeiloSizes.focusRing / TeiloSizes.focusRing,
                  color: TeiloColors.lineHairline,
                ),
              children[index],
            ],
          ],
        ),
      ),
    );
  }
}

class _CurrencyRow extends StatelessWidget {
  const new({
    required this.currencyCode,
    required this.locked,
    required this.onChange,
  });

  final String currencyCode;
  final bool locked;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Padding(
      key: const Key('settings-currency-row'),
      padding: const EdgeInsets.symmetric(
        horizontal: TeiloSpacing.listRowHorizontal,
        vertical: TeiloSpacing.listRowVertical,
      ),
      child: Row(
        children: <Widget>[
          const TeiloCategoryTile(r'$€¥', TeiloTone.acid),
          const SizedBox(width: TeiloSpacing.x6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  l10n.settingsCurrencyTitle(currencyCode),
                  key: const Key('settings-currency-title'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TeiloTypography.bodyTileTitle,
                ),
                const SizedBox(height: TeiloSpacing.x1),
                Text(
                  (locked
                          ? l10n.settingsCurrencyLockedSub
                          : l10n.settingsCurrencyChange)
                      .toUpperCase(),
                  key: const Key('settings-currency-sub'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TeiloTypography.labelMonoSmall,
                ),
              ],
            ),
          ),
          const SizedBox(width: TeiloSpacing.x4),
          if (locked)
            const _DashedLockKey()
          else
            TeiloKey(
              l10n.settingsCurrencyChange,
              key: const Key('settings-currency-change'),
              size: TeiloKeySize.small,
              onTap: onChange,
            ),
        ],
      ),
    );
  }
}

class _DashedLockKey extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Semantics(
      container: true,
      label: l10n.settingsCurrencyLockedAria,
      excludeSemantics: true,
      child: const SizedBox(
        key: Key('settings-currency-lock'),
        width: TeiloSizes.key,
        height: TeiloSizes.key,
        child: CustomPaint(
          painter: _DashedBorderPainter(radius: TeiloRadii.key),
          child: Center(
            child: Icon(
              LucideIcons.lock,
              size: TeiloSizes.iconSmall,
              color: TeiloColors.faint,
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedBorderPainter extends CustomPainter {
  const new({required this.radius});

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = TeiloComponentMetrics.checkboxBorderWidth
      ..color = TeiloColors.lineStrong;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.elliptical(radius, radius),
        ),
      );
    const dash = TeiloSpacing.x3;
    const gap = TeiloSpacing.x2;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = math.min(distance + dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) {
    return oldDelegate.radius != radius;
  }
}

class _ToggleRow extends StatelessWidget {
  const new({
    required this.interactiveKey,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final Key interactiveKey;
  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return TeiloInteractive(
      key: interactiveKey,
      onTap: () => onChanged(!value),
      button: false,
      toggled: value,
      semanticLabel: l10n.settingsRowAria(title, subtitle),
      borderRadius: TeiloBorders.all(TeiloRadii.xl),
      pressedScale: TeiloComponentMetrics.pressedScaleTile,
      minHeight: TeiloSizes.minTouchTarget,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: TeiloSpacing.listRowHorizontal,
          vertical: TeiloSpacing.listRowVertical,
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.bodyTileTitle,
                  ),
                  const SizedBox(height: TeiloSpacing.x1),
                  Text(
                    subtitle.toUpperCase(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.labelMonoSmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: TeiloSpacing.x6),
            ExcludeSemantics(
              child: IgnorePointer(child: TeiloToggle(value, (_) {})),
            ),
          ],
        ),
      ),
    );
  }
}

class _MembersRow extends StatelessWidget {
  const new({required this.subtitle, required this.onTap});

  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return TeiloInteractive(
      key: const Key('settings-members'),
      onTap: onTap,
      semanticLabel: l10n.settingsRowAria(l10n.membersInvitesTitle, subtitle),
      borderRadius: TeiloBorders.all(TeiloRadii.xl),
      pressedScale: TeiloComponentMetrics.pressedScaleTile,
      minHeight: TeiloSizes.minTouchTarget,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: TeiloSpacing.listRowHorizontal,
          vertical: TeiloSpacing.listRowVertical,
        ),
        child: Row(
          children: <Widget>[
            Container(
              width: TeiloSizes.categoryTile,
              height: TeiloSizes.categoryTile,
              decoration: BoxDecoration(
                color: TeiloColors.panel2,
                borderRadius: TeiloBorders.all(TeiloRadii.categoryTile),
                border: Border.all(color: TeiloColors.lineHairline),
              ),
              alignment: Alignment.center,
              child: const Icon(
                LucideIcons.users,
                size: TeiloSizes.iconSmall,
                color: TeiloColors.muted,
              ),
            ),
            const SizedBox(width: TeiloSpacing.x6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    l10n.membersInvitesTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.bodyTileTitle,
                  ),
                  const SizedBox(height: TeiloSpacing.x1),
                  Text(
                    subtitle.toUpperCase(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.labelMonoSmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: TeiloSpacing.x4),
            const Icon(
              LucideIcons.chevronRight,
              size: TeiloSizes.iconSmall,
              color: TeiloColors.faint,
            ),
          ],
        ),
      ),
    );
  }
}

class _DangerRow extends StatelessWidget {
  const new({
    required this.interactiveKey,
    required this.title,
    required this.hint,
    required this.enabled,
    required this.onTap,
    this.danger = false,
  });

  final Key interactiveKey;
  final String title;
  final String hint;
  final bool enabled;
  final VoidCallback onTap;
  final bool danger;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final row = TeiloInteractive(
      key: interactiveKey,
      onTap: enabled ? onTap : null,
      enabled: enabled,
      semanticLabel: l10n.settingsRowAria(title, hint),
      borderRadius: TeiloBorders.all(TeiloRadii.xl),
      pressedScale: TeiloComponentMetrics.pressedScaleTile,
      minHeight: TeiloSizes.minTouchTarget,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: TeiloSpacing.listRowHorizontal,
          vertical: TeiloSpacing.listRowVertical,
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.bodyTileTitle.copyWith(
                      color: danger ? TeiloColors.rose : TeiloColors.paper,
                    ),
                  ),
                  const SizedBox(height: TeiloSpacing.x1),
                  Text(
                    hint.toUpperCase(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.labelMonoSmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: TeiloSpacing.x4),
            const Icon(
              LucideIcons.chevronRight,
              size: TeiloSizes.iconSmall,
              color: TeiloColors.faint,
            ),
          ],
        ),
      ),
    );
    if (enabled) {
      return row;
    }
    return Opacity(opacity: TeiloAlphas.disabledRow, child: row);
  }
}
