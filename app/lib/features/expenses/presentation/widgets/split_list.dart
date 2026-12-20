import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/ledger/split_allocator.dart'
    show SplitMode, maxSplitPercent, maxSplitTotal, maxSplitWeight;
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/expenses/domain/expense_draft.dart';
import 'package:teilo/features/expenses/presentation/widgets/expense_party.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Split header, mode segmented control and participant rows.
class SplitList extends StatelessWidget {
  /// Creates the split editor section.
  const new({
    super.key,
    required this.draft,
    required this.validation,
    required this.currency,
    required this.memberIds,
    required this.profiles,
    required this.currentUserId,
    required this.onChanged,
  });

  /// Current expense draft.
  final ExpenseDraft draft;

  /// Latest draft validation including preview allocations.
  final ExpenseDraftValidation validation;

  /// Group currency metadata.
  final Currency currency;

  /// Active member ids in display order.
  final List<String> memberIds;

  /// Cached profiles.
  final Map<String, Profile> profiles;

  /// Signed-in viewer user id.
  final String currentUserId;

  /// Called with an updated draft after any split change.
  final ValueChanged<ExpenseDraft> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          children: <Widget>[
            Text(
              l10n.expenseSplitHeader.toUpperCase(),
              style: TeiloTypography.labelMono,
            ),
            const SizedBox(width: TeiloSpacing.x4),
            Expanded(
              child: Text(
                l10n.expenseSplitPersonCount(validation.selectedCount),
                key: const Key('split-person-count'),
                textAlign: TextAlign.right,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TeiloTypography.labelMonoSmall.copyWith(
                  color: TeiloColors.faint,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: TeiloSpacing.x4),
        TeiloSegmented<SplitMode>(
          key: const Key('split-mode-segmented'),
          <TeiloSegmentOption<SplitMode>>[
            TeiloSegmentOption<SplitMode>(
              value: SplitMode.equal,
              label: l10n.expenseSplitEqual,
            ),
            TeiloSegmentOption<SplitMode>(
              value: SplitMode.percent,
              label: l10n.expenseSplitPercent,
            ),
            TeiloSegmentOption<SplitMode>(
              value: SplitMode.shares,
              label: l10n.expenseSplitShares,
            ),
            TeiloSegmentOption<SplitMode>(
              value: SplitMode.exact,
              label: l10n.expenseSplitExact,
            ),
          ],
          draft.splitMode,
          (mode) => onChanged(draft.withSplitMode(mode)),
        ),
        const SizedBox(height: TeiloSpacing.x4),
        TeiloTile(
          key: const Key('split-participants'),
          borderRadius: TeiloRadii.xl,
          child: Column(
            children: <Widget>[
              for (
                var index = 0;
                index < memberIds.length;
                index++
              ) ...<Widget>[
                if (index > 0)
                  Container(
                    height: TeiloSizes.focusRing / TeiloSizes.focusRing,
                    color: TeiloColors.lineHairline,
                  ),
                _ParticipantRow(
                  key: ValueKey<String>(
                    'split-participant-${memberIds[index]}',
                  ),
                  userId: memberIds[index],
                  draft: draft,
                  participant:
                      draft.participants[memberIds[index]] ??
                      const ExpenseParticipantInput(selected: false),
                  mode: draft.splitMode,
                  allocatedMinor: validation.allocations[memberIds[index]],
                  currency: currency,
                  profiles: profiles,
                  currentUserId: currentUserId,
                  fallbackIndex: index,
                  l10n: l10n,
                  onToggle: () =>
                      onChanged(draft.toggleParticipant(memberIds[index])),
                  onChanged: onChanged,
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

class _ParticipantRow extends StatelessWidget {
  const new({
    super.key,
    required this.userId,
    required this.draft,
    required this.participant,
    required this.mode,
    required this.allocatedMinor,
    required this.currency,
    required this.profiles,
    required this.currentUserId,
    required this.fallbackIndex,
    required this.l10n,
    required this.onToggle,
    required this.onChanged,
  });

  final String userId;
  final ExpenseDraft draft;
  final ExpenseParticipantInput participant;
  final SplitMode mode;
  final int? allocatedMinor;
  final Currency currency;
  final Map<String, Profile> profiles;
  final String currentUserId;
  final int fallbackIndex;
  final AppLocalizations l10n;
  final VoidCallback onToggle;
  final ValueChanged<ExpenseDraft> onChanged;

  @override
  Widget build(BuildContext context) {
    final name = expenseMemberName(
      userId: userId,
      currentUserId: currentUserId,
      profiles: profiles,
      l10n: l10n,
    );
    final allocatedText = participant.selected && allocatedMinor != null
        ? MoneyFormatter.format(
            Money(minorUnits: allocatedMinor!, currency: currency),
            locale: 'en_US',
          )
        : '—';
    return ConstrainedBox(
      constraints: const BoxConstraints(
        minHeight: TeiloSizes.expenseListRowMinHeight,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: TeiloSpacing.x6),
        child: Row(
          children: <Widget>[
            TeiloCheckbox(
              participant.selected,
              (_) => onToggle(),
              key: ValueKey<String>('split-participant-checkbox-$userId'),
              semanticLabel: name,
            ),
            const SizedBox(width: TeiloSpacing.x2),
            ExpenseMemberAvatar(
              userId: userId,
              profiles: profiles,
              currentUserId: currentUserId,
              fallbackIndex: fallbackIndex,
            ),
            const SizedBox(width: TeiloSpacing.x4),
            Expanded(
              child: Text(
                name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TeiloTypography.bodyTileTitle,
              ),
            ),
            if (mode != SplitMode.equal) ...<Widget>[
              const SizedBox(width: TeiloSpacing.x2),
              _stepper(draft),
            ],
            const SizedBox(width: TeiloSpacing.x4),
            SizedBox(
              width: TeiloSizes.expenseAllocatedWidth,
              child: FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerRight,
                child: Text(
                  allocatedText,
                  key: ValueKey<String>('split-allocated-$userId'),
                  maxLines: 1,
                  style: TeiloTypography.withTabularFigures(
                    TeiloTypography.labelMono.copyWith(
                      color: participant.selected
                          ? TeiloColors.paper
                          : TeiloColors.faint,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _stepper(ExpenseDraft draft) {
    final name = expenseMemberName(
      userId: userId,
      currentUserId: currentUserId,
      profiles: profiles,
      l10n: l10n,
      lower: true,
    );
    switch (mode) {
      case SplitMode.percent:
        final value = participant.percentBps;
        return TeiloStepper(
          '${(value / 100).toStringAsFixed(2)}%',
          () {
            final next = math.max(0, value - 500);
            onChanged(draft.withParticipant(userId, percentBps: next));
          },
          () {
            final next = math.min(maxSplitPercent, value + 500);
            onChanged(draft.withParticipant(userId, percentBps: next));
          },
          key: ValueKey<String>('split-participant-stepper-$userId'),
          canDec: value > 0,
          canInc: value < maxSplitPercent,
          decSemanticLabel: l10n.expenseParticipantDecAria(name),
          incSemanticLabel: l10n.expenseParticipantIncAria(name),
        );
      case SplitMode.shares:
        final value = participant.shares;
        return TeiloStepper(
          '$value×',
          () {
            final next = math.max(0, value - 1);
            onChanged(draft.withParticipant(userId, shares: next));
          },
          () {
            final next = math.min(maxSplitWeight, value + 1);
            onChanged(draft.withParticipant(userId, shares: next));
          },
          key: ValueKey<String>('split-participant-stepper-$userId'),
          canDec: value > 0,
          canInc: value < maxSplitWeight,
          decSemanticLabel: l10n.expenseParticipantDecAria(name),
          incSemanticLabel: l10n.expenseParticipantIncAria(name),
        );
      case SplitMode.exact:
        final value = participant.exactMinor;
        final formatted = MoneyFormatter.format(
          Money(minorUnits: value, currency: currency),
          locale: 'en_US',
        );
        return TeiloStepper(
          formatted,
          () {
            final next = math.max(0, value - expenseStepperMinorStep);
            onChanged(draft.withParticipant(userId, exactMinor: next));
          },
          () {
            final next = math.min(
              maxSplitTotal,
              value + expenseStepperMinorStep,
            );
            onChanged(draft.withParticipant(userId, exactMinor: next));
          },
          key: ValueKey<String>('split-participant-stepper-$userId'),
          canDec: value > 0,
          canInc: value < maxSplitTotal,
          decSemanticLabel: l10n.expenseParticipantDecAria(name),
          incSemanticLabel: l10n.expenseParticipantIncAria(name),
        );
      case SplitMode.equal:
        return const SizedBox.shrink();
    }
  }
}
