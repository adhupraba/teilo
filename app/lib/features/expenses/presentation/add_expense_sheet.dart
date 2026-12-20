import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';
import 'package:teilo/core/time/operational_timings.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/expenses/data/expenses_repository.dart';
import 'package:teilo/features/expenses/domain/expense_draft.dart';
import 'package:teilo/features/expenses/presentation/widgets/meta_tiles.dart';
import 'package:teilo/features/expenses/presentation/widgets/payer_list.dart';
import 'package:teilo/features/expenses/presentation/widgets/split_list.dart';
import 'package:teilo/features/expenses/presentation/widgets/split_preview_bar.dart';
import 'package:teilo/features/groups/data/group_detail_repository.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Full-height Add/Edit expense sheet (`ui-spec.md` §5.13).
class AddExpenseSheet extends ConsumerStatefulWidget {
  /// Creates the Add/Edit expense sheet.
  const new({
    super.key,
    required this.groupId,
    required this.groupName,
    required this.currency,
    required this.memberIds,
    required this.profiles,
    required this.currentUserId,
    this.initialDraft,
    this.onCancel,
    this.onSaved,
  });

  /// Owning group id.
  final String groupId;

  /// Group display name shown in the sheet meta.
  final String groupName;

  /// Group currency metadata.
  final Currency currency;

  /// Active member ids in display order.
  final List<String> memberIds;

  /// Cached profiles keyed by user id.
  final Map<String, Profile> profiles;

  /// Signed-in viewer user id.
  final String currentUserId;

  /// Optional prefilled draft used for edit and focused tests.
  final ExpenseDraft? initialDraft;

  /// Called when the sheet is cancelled or dismissed.
  final VoidCallback? onCancel;

  /// Called after the saved check hold with the saved expense id.
  final ValueChanged<String>? onSaved;

  @override
  ConsumerState<AddExpenseSheet> createState() => _AddExpenseSheetState();
}

class _AddExpenseSheetState extends ConsumerState<AddExpenseSheet> {
  late ExpenseDraft _draft;
  late final TextEditingController _titleController;
  late final TextEditingController _digitController;
  late bool _keypadOpen;
  bool _titleTouched = false;
  bool _busy = false;
  bool _saved = false;
  String? _submitError;
  Timer? _savedTimer;

  @override
  void initState() {
    super.initState();
    final today = formatExpenseDate(ref.read(groupsClockProvider).now());
    _draft =
        widget.initialDraft ??
        ExpenseDraft.newExpense(
          groupId: widget.groupId,
          memberIds: widget.memberIds,
          currentUserId: widget.currentUserId,
          date: today,
        );
    _titleController = TextEditingController(text: _draft.title)
      ..addListener(_onTitleChanged);
    _digitController = TextEditingController(
      text: _draft.amountMinor > 0 ? '${_draft.amountMinor}' : '',
    )..addListener(_onDigitsChanged);
    _keypadOpen = !_draft.isEdit;
  }

  @override
  void dispose() {
    _savedTimer?.cancel();
    _titleController
      ..removeListener(_onTitleChanged)
      ..dispose();
    _digitController
      ..removeListener(_onDigitsChanged)
      ..dispose();
    super.dispose();
  }

  void _onTitleChanged() {
    if (!mounted) {
      return;
    }
    setState(() {
      _titleTouched = true;
      _submitError = null;
      _draft = _draft.withTitle(_titleController.text);
    });
  }

  void _onDigitsChanged() {
    if (!mounted) {
      return;
    }
    final raw = _digitController.text;
    final minor = raw.isEmpty ? 0 : int.tryParse(raw) ?? 0;
    if (minor == _draft.amountMinor) {
      return;
    }
    setState(() {
      _submitError = null;
      _draft = _draft.withAmountMinor(minor);
    });
  }

  void _onTitleFocusChanged(bool focused) {
    if (focused && _keypadOpen && mounted) {
      setState(() {
        _keypadOpen = false;
      });
    }
  }

  void _hideKeypad() {
    if (mounted) {
      setState(() {
        _keypadOpen = false;
      });
    }
  }

  void _showKeypad() {
    if (!mounted) {
      return;
    }
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _keypadOpen = true;
    });
  }

  void _updateDraft(ExpenseDraft next) {
    if (!mounted) {
      return;
    }
    setState(() {
      _draft = next;
      _submitError = null;
    });
  }

  void _cyclePayer() {
    if (_draft.multi || widget.memberIds.isEmpty) {
      return;
    }
    final current = _draft.primaryPayerId;
    final index = widget.memberIds.indexOf(current ?? '');
    final next = index < 0
        ? widget.memberIds.first
        : widget.memberIds[(index + 1) % widget.memberIds.length];
    _updateDraft(_draft.withPrimaryPayer(next));
  }

  void _cycleCategory() {
    final index = expenseCategories.indexOf(_draft.category);
    final next = expenseCategories[(index + 1) % expenseCategories.length];
    _updateDraft(_draft.withCategory(next));
  }

  Future<void> _pickDate() async {
    if (!mounted) {
      return;
    }
    final now = ref.read(groupsClockProvider).now().toLocal();
    final parsed = DateTime.tryParse(_draft.date);
    final initial = parsed == null
        ? DateTime(now.year, now.month, now.day)
        : DateTime(parsed.year, parsed.month, parsed.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100, 12, 31),
    );
    if (picked == null || !mounted) {
      return;
    }
    _updateDraft(_draft.withDate(formatExpenseDate(picked)));
  }

  void _toggleMulti() {
    _updateDraft(_draft.withMulti(!_draft.multi, memberIds: widget.memberIds));
  }

  void _close() {
    if (_busy || _saved) {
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

  String _formatMoney(int minorUnits) {
    return MoneyFormatter.format(
      Money(minorUnits: minorUnits, currency: widget.currency),
      locale: 'en_US',
    );
  }

  String _formatDigits(int minorUnits) {
    final formatted = _formatMoney(minorUnits);
    final symbol = widget.currency.symbol;
    if (formatted.startsWith(symbol)) {
      return formatted.substring(symbol.length).trimLeft();
    }
    return formatted;
  }

  String _dateLabel(AppLocalizations l10n, DateTime now) {
    final parsed = DateTime.tryParse(_draft.date);
    if (parsed == null) {
      return _draft.date;
    }
    final localNow = now.toLocal();
    final today = DateTime(localNow.year, localNow.month, localNow.day);
    final date = DateTime(parsed.year, parsed.month, parsed.day);
    final diff = today.difference(date).inDays;
    if (diff == 0) {
      return l10n.dateToday;
    }
    if (diff == 1) {
      return l10n.dateYesterday;
    }
    return DateFormat('d MMM', 'en_US').format(date);
  }

  String? _titleError(
    AppLocalizations l10n,
    ExpenseDraftValidation validation,
  ) {
    if (validation.titleError == ExpenseDraftError.titleTooLong) {
      return l10n.expenseTitleErrorTooLong;
    }
    if (validation.titleError == ExpenseDraftError.titleRequired &&
        _titleTouched) {
      return l10n.expenseTitleErrorRequired;
    }
    return null;
  }

  ({String text, bool ok}) _validationNote(
    AppLocalizations l10n,
    ExpenseDraftValidation validation,
  ) {
    if (validation.amountError == ExpenseDraftError.amountRequired) {
      return (text: l10n.expenseSplitErrorAmount, ok: false);
    }
    if (validation.amountError == ExpenseDraftError.amountTooLarge) {
      return (text: l10n.expenseSplitErrorAmountTooLarge, ok: false);
    }
    if (validation.splitError == ExpenseDraftError.noParticipants) {
      return (text: l10n.expenseSplitErrorNoParticipants, ok: false);
    }
    if (validation.splitError == ExpenseDraftError.percentSum) {
      final bp = validation.splitDelta.abs();
      final value = '${(bp / 100).toStringAsFixed(2)}%';
      return (
        text: validation.splitDelta < 0
            ? l10n.expenseSplitErrorPercentLeft(value)
            : l10n.expenseSplitErrorPercentOver(value),
        ok: false,
      );
    }
    if (validation.splitError == ExpenseDraftError.sharesZero) {
      return (text: l10n.expenseSplitErrorSharesZero, ok: false);
    }
    if (validation.splitError == ExpenseDraftError.exactMismatch) {
      final amount = _formatMoney(validation.splitDelta.abs());
      return (
        text: validation.splitDelta < 0
            ? l10n.expenseSplitErrorExactLeft(amount)
            : l10n.expenseSplitErrorExactOver(amount),
        ok: false,
      );
    }
    if (validation.splitError != null) {
      return (text: l10n.expenseSplitErrorInvalid, ok: false);
    }
    if (validation.payerError == ExpenseDraftError.payerSum) {
      final amount = _formatMoney(validation.payerDelta.abs());
      return (
        text: validation.payerDelta < 0
            ? l10n.expenseSplitErrorPayerLeft(amount)
            : l10n.expenseSplitErrorPayerOver(amount),
        ok: false,
      );
    }
    if (validation.payerError != null) {
      return (text: l10n.expenseSplitErrorInvalid, ok: false);
    }
    if (!validation.splitAndPayerValid) {
      return (text: l10n.expenseSplitErrorInvalid, ok: false);
    }
    final amount = _formatMoney(_draft.amountMinor);
    if (_draft.multi) {
      return (
        text: l10n.expenseSplitOkMulti(
          amount,
          validation.positivePayers.length,
        ),
        ok: true,
      );
    }
    if (widget.currency.exponent == 0) {
      return (text: l10n.expenseSplitOkSingleWhole(amount), ok: true);
    }
    return (text: l10n.expenseSplitOkSingleCents(amount), ok: true);
  }

  Future<void> _submit() async {
    if (_busy || _saved) {
      return;
    }
    final validation = _draft.validate();
    if (!validation.isValid) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final draft = _draft;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _submitError = null;
      _keypadOpen = false;
    });
    try {
      final repository = ref.read(expensesRepositoryProvider);
      final String id;
      if (draft.isEdit) {
        final baseVersion = draft.baseVersion;
        if (baseVersion == null) {
          throw StateError('Missing base version');
        }
        id = draft.editId!;
        await repository.update(id, draft, baseVersion);
      } else {
        id = await repository.create(draft);
      }
      if (!mounted) {
        return;
      }
      ref.read(expenseFlashProvider.notifier).flash(<String>[id]);
      setState(() {
        _busy = false;
        _saved = true;
      });
      _savedTimer?.cancel();
      _savedTimer = Timer(OperationalTimings.expenseSavedSheetHold, () {
        _savedTimer = null;
        if (!mounted) {
          return;
        }
        final callback = widget.onSaved;
        if (callback != null) {
          callback(id);
          return;
        }
        final navigator = Navigator.maybeOf(context);
        if (navigator != null && navigator.canPop()) {
          navigator.pop(id);
        }
      });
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
    final now = ref.watch(groupsClockProvider).now();
    final validation = _draft.validate();
    final note = _validationNote(l10n, validation);
    final amountFormatted = _formatMoney(_draft.amountMinor);
    final digits = _formatDigits(_draft.amountMinor);
    final titleError = _titleError(l10n, validation);
    final isEdit = _draft.isEdit;
    final canSave = validation.isValid && !_busy && !_saved;
    final ctaLabel = _saved
        ? l10n.expenseSaved
        : isEdit
        ? l10n.saveChanges
        : l10n.expenseSaveExpense;
    final ctaState = _busy
        ? TeiloCtaState.busy
        : _saved
        ? TeiloCtaState.saved
        : canSave
        ? TeiloCtaState.idle
        : TeiloCtaState.disabled;
    final chip = widget.currency.exponent == 0
        ? l10n.expenseAmountChipWhole(widget.currency.code)
        : l10n.expenseAmountChipCents(widget.currency.code);

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        TeiloSheet(
          key: const Key('add-expense-sheet'),
          title: isEdit ? l10n.expenseEditTitle : l10n.expenseNewTitle,
          cancelLabel: l10n.cancel,
          meta: '${widget.groupName} · ${widget.currency.code}',
          onCancel: _close,
          onDismiss: _close,
          dismissSemanticLabel: l10n.dismiss,
          bodyBottomPadding: _keypadOpen ? TeiloSizes.keypadOpenBodyPadding : 0,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const SizedBox(height: TeiloSpacing.x1),
              TeiloTile(
                key: const Key('expense-amount-tile'),
                paper: true,
                onTap: _showKeypad,
                semanticLabel: l10n.expenseAmountAria(amountFormatted),
                borderRadius: TeiloRadii.xxl,
                padding: const EdgeInsets.fromLTRB(
                  TeiloSpacing.x7,
                  TeiloSpacing.x5,
                  TeiloSpacing.x7,
                  TeiloSpacing.x6,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Text(
                          l10n.expenseAmountLabel.toUpperCase(),
                          style: TeiloTypography.inkOnPaper,
                        ),
                        const SizedBox(width: TeiloSpacing.x4),
                        const Spacer(),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: TeiloSpacing.x4,
                            vertical: TeiloSpacing.x1,
                          ),
                          decoration: BoxDecoration(
                            color: TeiloColors.ink.withValues(
                              alpha: TeiloAlphas.inkTint,
                            ),
                            borderRadius: TeiloBorders.all(TeiloRadii.pill),
                            border: Border.all(
                              color: TeiloColors.ink.withValues(
                                alpha: TeiloAlphas.inkTint,
                              ),
                            ),
                          ),
                          child: Text(
                            chip,
                            maxLines: 1,
                            style: TeiloTypography.labelMonoSmall.copyWith(
                              color: TeiloColors.ink72,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: TeiloSpacing.x1),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Text(
                            widget.currency.symbol,
                            key: const Key('expense-amount-symbol'),
                            style: TeiloTypography.keypadSymbol,
                          ),
                          const SizedBox(width: TeiloSpacing.x2),
                          Text(
                            digits,
                            key: const Key('expense-amount-display'),
                            style: TeiloTypography.amountBig,
                          ),
                          if (_keypadOpen) ...<Widget>[
                            const SizedBox(width: TeiloSpacing.x3),
                            const _AmountCaret(
                              key: Key('expense-amount-caret'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: TeiloSpacing.x5),
              TeiloField(
                key: const Key('expense-title-field'),
                l10n.expenseTitleLabel,
                _titleController,
                placeholder: l10n.expenseTitlePlaceholder,
                errorText: titleError,
                onFocusChanged: _onTitleFocusChanged,
              ),
              const SizedBox(height: TeiloSpacing.x5),
              ExpenseMetaTiles(
                draft: _draft,
                profiles: widget.profiles,
                currentUserId: widget.currentUserId,
                dateLabel: _dateLabel(l10n, now),
                onCyclePayer: _cyclePayer,
                onCycleCategory: _cycleCategory,
                onPickDate: () {
                  unawaited(_pickDate());
                },
              ),
              const SizedBox(height: TeiloSpacing.x8),
              _MultiPayerToggle(
                value: _draft.multi,
                onChanged: (_) => _toggleMulti(),
              ),
              if (_draft.multi) ...<Widget>[
                const SizedBox(height: TeiloSpacing.x5),
                PayerList(
                  draft: _draft,
                  currency: widget.currency,
                  memberIds: widget.memberIds,
                  profiles: widget.profiles,
                  currentUserId: widget.currentUserId,
                  onChanged: _updateDraft,
                ),
              ],
              const SizedBox(height: TeiloSpacing.x9),
              SplitList(
                draft: _draft,
                validation: validation,
                currency: widget.currency,
                memberIds: widget.memberIds,
                profiles: widget.profiles,
                currentUserId: widget.currentUserId,
                onChanged: _updateDraft,
              ),
              const SizedBox(height: TeiloSpacing.x6),
              SplitPreviewBar(
                key: const Key('expense-split-bar'),
                memberIds: widget.memberIds,
                allocations: validation.allocations,
                currency: widget.currency,
                profiles: widget.profiles,
                currentUserId: widget.currentUserId,
              ),
              const SizedBox(height: TeiloSpacing.x5),
              Text(
                note.text,
                key: const Key('expense-validation-note'),
                style: TeiloTypography.labelMonoSmall.copyWith(
                  color: note.ok ? TeiloColors.acid : TeiloColors.rose,
                ),
              ),
              if (_submitError != null) ...<Widget>[
                const SizedBox(height: TeiloSpacing.x4),
                Text(
                  _submitError!,
                  key: const Key('expense-save-error'),
                  textAlign: TextAlign.center,
                  style: TeiloTypography.labelMonoSmall.copyWith(
                    color: TeiloColors.rose,
                  ),
                ),
              ],
              const SizedBox(height: TeiloSpacing.x8),
              TeiloCta(
                ctaLabel,
                key: const Key('expense-save-cta'),
                state: ctaState,
                onBusyLabel: l10n.expenseSaving,
                onTap: canSave ? _submit : null,
              ),
              const SizedBox(height: TeiloSpacing.x6),
              Text(
                l10n.expenseFooterNote,
                key: const Key('expense-footer-note'),
                textAlign: TextAlign.center,
                style: TeiloTypography.labelMonoSmall.copyWith(
                  color: TeiloColors.faint,
                ),
              ),
            ],
          ),
        ),
        if (_keypadOpen)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: TeiloSizes.sheetMaxWidth,
                ),
                child: KeyedSubtree(
                  key: const Key('expense-keypad'),
                  child: TeiloAmountKeypad(
                    _digitController,
                    wholeUnits: widget.currency.exponent == 0,
                    currencySymbol: widget.currency.symbol,
                    onDone: _hideKeypad,
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _MultiPayerToggle extends StatelessWidget {
  const new({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return TeiloInteractive(
      key: const Key('expense-multi-toggle'),
      onTap: () => onChanged(!value),
      button: false,
      toggled: value,
      semanticLabel: l10n.expenseMultiplePayers,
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
                    l10n.expenseMultiplePayers,
                    style: TeiloTypography.bodyTileTitle,
                  ),
                  const SizedBox(height: TeiloSpacing.x1),
                  Text(
                    l10n.expenseMultiplePayersSubtitle.toUpperCase(),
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

class _AmountCaret extends StatefulWidget {
  const new({super.key});

  @override
  State<_AmountCaret> createState() => _AmountCaretState();
}

class _AmountCaretState extends State<_AmountCaret>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _configured = false;
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = TeiloMotion.resolve(context);
    _reduced = motion.reducedMotion;
    if (_reduced) {
      _controller
        ..stop()
        ..value = TeiloAlphas.none;
      _configured = true;
      return;
    }
    if (!_configured) {
      _configured = true;
      _controller
        ..duration = motion.pulse
        ..repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bar = Container(
      width: TeiloSizes.flashBarWidth,
      height: TeiloComponentMetrics.keypadCaretHeight,
      decoration: BoxDecoration(
        color: TeiloColors.signal,
        borderRadius: TeiloBorders.all(TeiloRadii.caret),
      ),
    );
    if (_reduced) {
      return bar;
    }
    return FadeTransition(
      opacity: _controller.drive(
        Tween<double>(begin: TeiloAlphas.full, end: TeiloAlphas.none),
      ),
      child: bar,
    );
  }
}

/// Shows [AddExpenseSheet] in a full-screen modal and returns the saved id.
Future<String?> showAddExpenseSheet(
  BuildContext context, {
  required String groupId,
  required String groupName,
  required Currency currency,
  required List<String> memberIds,
  required Map<String, Profile> profiles,
  required String currentUserId,
  ExpenseDraft? initialDraft,
}) {
  return showGeneralDialog<String>(
    context: context,
    barrierColor: TeiloColors.graphite.withValues(alpha: TeiloAlphas.none),
    transitionDuration: TeiloMotion.resolve(context).standard,
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return Material(
        type: MaterialType.transparency,
        child: AddExpenseSheet(
          groupId: groupId,
          groupName: groupName,
          currency: currency,
          memberIds: memberIds,
          profiles: profiles,
          currentUserId: currentUserId,
          initialDraft: initialDraft,
          onCancel: () => Navigator.of(dialogContext).pop(),
          onSaved: (id) => Navigator.of(dialogContext).pop(id),
        ),
      );
    },
  );
}

/// Modal route host for editing an existing expense by id.
class ExpenseEditRoute extends ConsumerStatefulWidget {
  /// Creates the edit route for [expenseId] inside [groupId].
  const new({super.key, required this.groupId, required this.expenseId});

  /// Owning group id.
  final String groupId;

  /// Expense being edited.
  final String expenseId;

  @override
  ConsumerState<ExpenseEditRoute> createState() => _ExpenseEditRouteState();
}

class _ExpenseEditRouteState extends ConsumerState<ExpenseEditRoute> {
  bool _exitScheduled = false;

  void _scheduleExit() {
    if (_exitScheduled) {
      return;
    }
    _exitScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      final router = GoRouter.maybeOf(context);
      if (router != null) {
        router.go(TeiloRoutes.group(widget.groupId));
        return;
      }
      Navigator.maybePop(context);
    });
  }

  void _close() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop();
      } else {
        router.go(TeiloRoutes.expense(widget.groupId, widget.expenseId));
      }
      return;
    }
    final navigator = Navigator.maybeOf(context);
    if (navigator != null && navigator.canPop()) {
      navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(groupDetailProvider(widget.groupId));
    final data = state.data;
    if (data == null) {
      if (state.isError) {
        _scheduleExit();
      }
      return Scaffold(
        key: const Key('expense-edit-route'),
        backgroundColor: TeiloColors.graphite,
        body: Center(
          child: Text(l10n.groupLoadLoading, style: TeiloTypography.labelMono),
        ),
      );
    }
    if (data.left) {
      _scheduleExit();
      return const Scaffold(
        key: Key('expense-edit-route'),
        backgroundColor: TeiloColors.graphite,
      );
    }
    final rows = ref.watch(groupExpensesProvider(widget.groupId)).value;
    if (rows == null) {
      return Scaffold(
        key: const Key('expense-edit-route'),
        backgroundColor: TeiloColors.graphite,
        body: Center(
          child: Text(l10n.groupLoadLoading, style: TeiloTypography.labelMono),
        ),
      );
    }
    GroupExpenseRowData? row;
    for (final candidate in rows) {
      if (candidate.expense.id == widget.expenseId) {
        row = candidate;
        break;
      }
    }
    if (row == null) {
      _scheduleExit();
      return const Scaffold(
        key: Key('expense-edit-route'),
        backgroundColor: TeiloColors.graphite,
      );
    }
    final memberIds = data.members
        .where((member) => member.leftAt == null)
        .map((member) => member.userId)
        .toList();
    final draft = ExpenseDraft.fromExpense(
      expense: row.expense,
      payers: row.payers,
      splits: row.splits,
      splitInputValues: row.splitInputValues,
      memberIds: memberIds,
      currentUserId: data.currentUserId,
    );
    return Material(
      key: const Key('expense-edit-route'),
      color: TeiloColors.graphite,
      child: AddExpenseSheet(
        key: ValueKey<String>('edit-expense-${widget.expenseId}'),
        groupId: widget.groupId,
        groupName: data.group.name,
        currency: data.currency,
        memberIds: memberIds,
        profiles: data.profiles,
        currentUserId: data.currentUserId,
        initialDraft: draft,
        onCancel: _close,
        onSaved: (_) => _close(),
      ),
    );
  }
}
