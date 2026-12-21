import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/groups/data/group_detail_repository.dart';
import 'package:teilo/features/settle/data/settle_repository.dart';
import 'package:teilo/features/settle/presentation/custom_payment_sheet.dart';
import 'package:teilo/features/settle/presentation/widgets/settlement_row.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Balances tab body with Settle up CTA, net rows and spent bento (§5.11).
class BalancesTab extends ConsumerWidget {
  /// Creates the Balances tab for [groupId] from [data].
  const new({
    super.key,
    required this.groupId,
    required this.data,
    this.readOnly,
  });

  /// Owning group id.
  final String groupId;

  /// Group detail read model.
  final GroupDetailData data;

  /// Optional explicit read-only override for the left-group route.
  final bool? readOnly;

  Future<void> _openSettle(BuildContext context) async {
    final router = GoRouter.maybeOf(context);
    if (router == null) {
      return;
    }
    await router.push(TeiloRoutes.settle(groupId));
  }

  Future<void> _openCustomPay(
    BuildContext context,
    WidgetRef ref,
    BalancesData balances,
  ) async {
    final id = await showCustomPaymentSheet(
      context,
      groupId: groupId,
      groupName: balances.group.name,
      currency: balances.currency,
      memberIds: balances.memberIds,
      profiles: balances.profiles,
      currentUserId: balances.currentUserId,
      initialTransfer: balances.plan.isEmpty ? null : balances.plan.first,
    );
    if (id == null || !context.mounted) {
      return;
    }
    ref.read(paymentFlashProvider.notifier).flash(<String>[id]);
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go(TeiloRoutes.group(groupId, tab: 'payments'));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final asyncBalances = ref.watch(balancesProvider(groupId));
    final balances = asyncBalances.value;
    if (balances == null) {
      return const SizedBox.shrink(key: Key('balances-tab'));
    }
    final planCount = balances.plan.length;
    final left = readOnly ?? balances.left;
    final disabled = left || planCount == 0;
    final ctaLabel = left
        ? l10n.groupReadOnlyKicker
        : planCount == 0
        ? l10n.groupsAllSquare
        : l10n.balancesSettleUpCta(planCount);

    return Column(
      key: const Key('balances-tab'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        const SizedBox(height: TeiloSpacing.x6),
        TeiloCta(
          ctaLabel,
          key: const Key('balances-settle-cta'),
          icon: disabled ? null : LucideIcons.arrowLeftRight,
          state: disabled ? TeiloCtaState.disabled : TeiloCtaState.idle,
          onTap: disabled ? null : () => unawaited(_openSettle(context)),
        ),
        if (!left) ...<Widget>[
          const SizedBox(height: TeiloSpacing.x2),
          TeiloTextButton(
            l10n.balancesRecordPayment,
            key: const Key('balances-record-payment'),
            variant: TeiloTextButtonVariant.linkrow,
            onTap: () => unawaited(_openCustomPay(context, ref, balances)),
          ),
        ],
        const SizedBox(height: TeiloSpacing.x5),
        TeiloTile(
          borderRadius: TeiloRadii.xl,
          key: const Key('balances-net-list'),
          child: ClipRRect(
            borderRadius: TeiloBorders.all(TeiloRadii.xl),
            child: Column(
              children: <Widget>[
                for (
                  var index = 0;
                  index < balances.netRows.length;
                  index++
                ) ...<Widget>[
                  if (index > 0)
                    Container(
                      height: TeiloSizes.focusRing / TeiloSizes.focusRing,
                      color: TeiloColors.lineHairline,
                    ),
                  _BalanceNetRowWidget(
                    key: ValueKey<String>(
                      'balance-row-${balances.netRows[index].userId}',
                    ),
                    row: balances.netRows[index],
                    balances: balances,
                    l10n: l10n,
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: TeiloSpacing.x5),
        Row(
          children: <Widget>[
            Expanded(
              child: _SpentMiniTile(
                key: const Key('balances-spent-by-you'),
                label: l10n.balancesSpentByYou,
                amount: MoneyFormatter.format(
                  Money(
                    minorUnits: balances.spentByYouMinor.abs(),
                    currency: balances.currency,
                  ),
                  locale: 'en_US',
                ),
                caption: l10n.balancesPaidOutOfPocket,
              ),
            ),
            const SizedBox(width: TeiloSpacing.x5),
            Expanded(
              child: _SpentMiniTile(
                key: const Key('balances-total-spent'),
                label: l10n.balancesTotalSpent,
                amount: MoneyFormatter.format(
                  Money(
                    minorUnits: balances.totalSpentMinor.abs(),
                    currency: balances.currency,
                  ),
                  locale: 'en_US',
                ),
                caption: l10n.balancesExpenseCount(balances.expenseCount),
              ),
            ),
          ],
        ),
        const SizedBox(height: TeiloSpacing.x6),
        Text(
          l10n.balancesNote(balances.currency.code),
          key: const Key('balances-note'),
          style: TeiloTypography.hintText,
        ),
      ],
    );
  }
}

class _BalanceNetRowWidget extends StatelessWidget {
  const new({
    super.key,
    required this.row,
    required this.balances,
    required this.l10n,
  });

  final BalanceNetRow row;
  final BalancesData balances;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final currency = balances.currency;
    final net = row.netMinor;
    final amount = net == 0
        ? MoneyFormatter.format(
            Money(minorUnits: 0, currency: currency),
            locale: 'en_US',
          )
        : MoneyFormatter.formatSigned(
            Money(minorUnits: net, currency: currency),
            locale: 'en_US',
          );
    final label = net > 0
        ? l10n.balancesGetsBack
        : net < 0
        ? l10n.balancesPays
        : l10n.balancesSquare;
    final color = net > 0
        ? TeiloColors.acid
        : net < 0
        ? TeiloColors.rose
        : TeiloColors.muted;
    final profile = balances.profiles[row.userId];
    final name = profile != null && profile.displayName.isNotEmpty
        ? profile.displayName
        : settleMemberName(
            userId: row.userId,
            currentUserId: balances.currentUserId,
            profiles: balances.profiles,
            l10n: l10n,
          );
    final isSelf = row.userId == balances.currentUserId;
    final paidAmount = MoneyFormatter.format(
      Money(minorUnits: row.paidMinor.abs(), currency: currency),
      locale: 'en_US',
    );
    final paidMeta = l10n.balancesPaidMeta(paidAmount);
    final fallbackIndex = balances.memberIds.indexOf(row.userId);

    return Semantics(
      container: true,
      label: l10n.balancesRowAria(name, paidMeta, label, amount, currency.code),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: TeiloSpacing.listRowHorizontal,
          vertical: TeiloSpacing.listRowVertical,
        ),
        child: Row(
          children: <Widget>[
            SettlementPartyAvatar(
              userId: row.userId,
              profiles: balances.profiles,
              currentUserId: balances.currentUserId,
              fallbackIndex: fallbackIndex < 0 ? 0 : fallbackIndex,
            ),
            const SizedBox(width: TeiloSpacing.x6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Flexible(
                        child: Text(
                          name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TeiloTypography.bodyTileTitle,
                        ),
                      ),
                      if (isSelf) ...<Widget>[
                        const SizedBox(width: TeiloSpacing.x3),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: TeiloSpacing.x3,
                            vertical: TeiloSpacing.x1,
                          ),
                          decoration: BoxDecoration(
                            color: TeiloColors.signalTint12,
                            borderRadius: TeiloBorders.all(TeiloRadii.xs),
                          ),
                          child: Text(
                            l10n.balancesYouTag.toUpperCase(),
                            key: const Key('balances-you-tag'),
                            style: TeiloTypography.labelMonoSmall.copyWith(
                              color: TeiloColors.signal,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: TeiloSpacing.x1),
                  Text(
                    paidMeta.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.labelMonoSmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: TeiloSpacing.x6),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  amount,
                  maxLines: 1,
                  style: TeiloTypography.rowAmount.copyWith(color: color),
                ),
                const SizedBox(height: TeiloSpacing.x1),
                Text(
                  label.toUpperCase(),
                  maxLines: 1,
                  style: TeiloTypography.labelMonoSmall.copyWith(color: color),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _SpentMiniTile extends StatelessWidget {
  const new({
    super.key,
    required this.label,
    required this.amount,
    required this.caption,
  });

  final String label;
  final String amount;
  final String caption;

  @override
  Widget build(BuildContext context) {
    return TeiloTile(
      padding: const EdgeInsets.all(TeiloSpacing.x7),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            label.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TeiloTypography.labelMono,
          ),
          const SizedBox(height: TeiloSpacing.x4),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(amount, maxLines: 1, style: TeiloTypography.bigNumber),
          ),
          const SizedBox(height: TeiloSpacing.x3),
          Text(
            caption.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TeiloTypography.labelMonoSmall,
          ),
        ],
      ),
    );
  }
}
