import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/api/models/models.dart' show CreateGroupRequest;
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/groups/presentation/widgets/currency_picker.dart';
import 'package:teilo/features/groups/presentation/widgets/icon_colour_picker.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';
import 'package:uuid/uuid.dart';

const Uuid _uuid = Uuid();

/// Full-height New group sheet (`ui-spec.md` §5.10).
class NewGroupSheet extends ConsumerStatefulWidget {
  /// Creates the New group sheet.
  const new({super.key, this.onCancel, this.onCreated});

  /// Called when the sheet is cancelled or dismissed.
  final VoidCallback? onCancel;

  /// Called with the local group id after creation succeeds.
  final ValueChanged<String>? onCreated;

  @override
  ConsumerState<NewGroupSheet> createState() => _NewGroupSheetState();
}

class _NewGroupSheetState extends ConsumerState<NewGroupSheet> {
  final TextEditingController _nameController = TextEditingController();
  String _icon = '';
  int _color = 1;
  bool _simplify = true;
  String? _selectedCurrency;
  bool _busy = false;
  bool _saved = false;
  bool _nameTouched = false;
  String? _submitError;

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
    super.dispose();
  }

  void _onNameChanged() {
    if (!mounted) {
      return;
    }
    setState(() {
      _nameTouched = true;
      _submitError = null;
    });
  }

  String get _trimmedName => _nameController.text.trim();

  String? _nameError(AppLocalizations l10n) {
    final trimmed = _trimmedName;
    if (trimmed.isEmpty) {
      return _nameTouched ? l10n.errorEnterGroupName : null;
    }
    if (trimmed.runes.length > 80) {
      return l10n.errorGroupNameTooLong;
    }
    return null;
  }

  bool _canCreate(String? selected) {
    final trimmed = _trimmedName;
    return !_busy &&
        !_saved &&
        selected != null &&
        trimmed.isNotEmpty &&
        trimmed.runes.length <= 80;
  }

  void _cancel() {
    if (_busy) {
      return;
    }
    if (widget.onCancel != null) {
      widget.onCancel!();
      return;
    }
    final navigator = Navigator.maybeOf(context);
    if (navigator != null && navigator.canPop()) {
      navigator.pop();
    }
  }

  Future<void> _create() async {
    final l10n = AppLocalizations.of(context)!;
    if (_busy || _saved) {
      return;
    }
    final trimmed = _trimmedName;
    if (trimmed.isEmpty || trimmed.runes.length > 80) {
      return;
    }
    final selected =
        _selectedCurrency ?? ref.read(newGroupDefaultCurrencyProvider).value;
    if (selected == null) {
      return;
    }
    setState(() {
      _busy = true;
      _submitError = null;
    });
    try {
      final id = _uuid.v7();
      await ref
          .read(groupsRepositoryProvider)
          .createGroup(
            CreateGroupRequest(
              id: id,
              name: trimmed,
              currency: selected,
              icon: _icon,
              color: _color,
              simplifyDebts: _simplify,
            ),
          );
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _saved = true;
      });
      widget.onCreated?.call(id);
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _submitError = l10n.errorUnknown;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final catalogAsync = ref.watch(currencyCatalogProvider);
    final defaultAsync = ref.watch(newGroupDefaultCurrencyProvider);
    final catalog = catalogAsync.value;
    final defaultCode = defaultAsync.value;
    final selectedCode = _selectedCurrency ?? defaultCode;
    final selectedCurrency = selectedCode == null
        ? null
        : catalog?.lookup(selectedCode);
    final monogram = groupMonogramFor(
      _trimmedName,
      fallback: l10n.groupsMonogramFallback,
    );
    final tone = groupToneForColor(_color);
    final errorText = _nameError(l10n);
    final enabled = _canCreate(selectedCode);
    final ctaState = _busy
        ? TeiloCtaState.busy
        : _saved
        ? TeiloCtaState.saved
        : enabled
        ? TeiloCtaState.idle
        : TeiloCtaState.disabled;
    final ctaLabel = _saved ? l10n.newGroupSaved : l10n.newGroupCreateCta;

    return TeiloSheet(
      key: const Key('new-group-sheet'),
      title: l10n.newGroupTitle,
      cancelLabel: l10n.cancel,
      onCancel: _cancel,
      onDismiss: _cancel,
      dismissSemanticLabel: l10n.dismiss,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(vertical: TeiloSpacing.x4),
            child: Center(
              child: TeiloGroupTile(
                key: const Key('new-group-preview'),
                size: TeiloSizes.groupTileXl,
                tone: tone,
                icon: groupIconFor(_icon),
                code: monogram,
              ),
            ),
          ),
          const SizedBox(height: TeiloSpacing.x2),
          TeiloField(
            l10n.newGroupNameLabel,
            _nameController,
            key: const Key('new-group-name-field'),
            placeholder: l10n.newGroupNamePlaceholder,
            errorText: errorText,
          ),
          const SizedBox(height: TeiloSpacing.x5),
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  l10n.newGroupCurrencyLabel.toUpperCase(),
                  style: TeiloTypography.labelMono,
                ),
              ),
              if (selectedCurrency != null)
                Text(
                  selectedCurrency.name.toUpperCase(),
                  key: const Key('new-group-currency-name'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TeiloTypography.labelMonoSmall.copyWith(
                    color: TeiloColors.faint,
                  ),
                ),
            ],
          ),
          const SizedBox(height: TeiloSpacing.x2),
          if (catalog != null)
            CurrencyPicker(
              catalog: catalog,
              selected: selectedCode,
              onSelected: (code) {
                setState(() {
                  _selectedCurrency = code;
                  _submitError = null;
                });
              },
            )
          else
            const SizedBox(height: TeiloSpacing.x16),
          const SizedBox(height: TeiloSpacing.x4),
          Text(l10n.newGroupCurrencyHint, style: TeiloTypography.hintText),
          const SizedBox(height: TeiloSpacing.x9),
          Text(
            l10n.newGroupIconColour.toUpperCase(),
            style: TeiloTypography.labelMono,
          ),
          const SizedBox(height: TeiloSpacing.x4),
          IconColourPicker(
            icon: _icon,
            color: _color,
            monogram: monogram,
            onIconChanged: (value) {
              setState(() {
                _icon = value;
              });
            },
            onColorChanged: (value) {
              setState(() {
                _color = value;
              });
            },
          ),
          const SizedBox(height: TeiloSpacing.x8),
          _SimplifyDebtsRow(
            value: _simplify,
            onChanged: (value) {
              setState(() {
                _simplify = value;
              });
            },
          ),
          const SizedBox(height: TeiloSpacing.x8),
          TeiloCta(
            ctaLabel,
            key: const Key('new-group-create'),
            state: ctaState,
            onBusyLabel: l10n.newGroupCreating,
            onTap: _create,
          ),
          if (_submitError != null) ...<Widget>[
            const SizedBox(height: TeiloSpacing.x3),
            Text(
              _submitError!,
              key: const Key('new-group-error'),
              textAlign: TextAlign.center,
              style: TeiloTypography.labelMonoSmall.copyWith(
                color: TeiloColors.rose,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _SimplifyDebtsRow extends StatelessWidget {
  const new({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return TeiloInteractive(
      key: const Key('new-group-simplify'),
      onTap: () => onChanged(!value),
      button: false,
      toggled: value,
      semanticLabel: l10n.newGroupSimplifyTitle,
      borderRadius: TeiloBorders.all(TeiloRadii.xl),
      pressedScale: TeiloComponentMetrics.pressedScaleTile,
      child: TeiloTile(
        borderRadius: TeiloRadii.xl,
        padding: const EdgeInsets.symmetric(
          horizontal: TeiloSpacing.x8,
          vertical: TeiloSpacing.x7,
        ),
        child: Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    l10n.newGroupSimplifyTitle,
                    style: TeiloTypography.bodyTileTitle,
                  ),
                  const SizedBox(height: TeiloSpacing.x1),
                  Text(
                    l10n.newGroupSimplifySubtitle.toUpperCase(),
                    maxLines: 2,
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

/// Shows [NewGroupSheet] in a full-screen modal and opens the created group.
Future<String?> showNewGroupSheet(BuildContext context) async {
  final result = await showGeneralDialog<String>(
    context: context,
    barrierColor: TeiloColors.graphite.withValues(alpha: TeiloAlphas.none),
    transitionDuration: TeiloMotion.resolve(context).standard,
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return Material(
        type: MaterialType.transparency,
        child: NewGroupSheet(
          onCancel: () => Navigator.of(dialogContext).pop(),
          onCreated: (id) => Navigator.of(dialogContext).pop(id),
        ),
      );
    },
  );
  if (result != null && context.mounted) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go(goGroup(result));
    }
  }
  return result;
}
