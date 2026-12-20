import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/tween_number.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Group balance hero tile with amount tween, subline and sync sweep.
class BalanceHero extends StatelessWidget {
  /// Creates a balance hero.
  const new({
    super.key,
    required this.netMinor,
    required this.currency,
    required this.simplifyDebts,
    required this.left,
    required this.hasRows,
    required this.peopleWhoOweYou,
    required this.syncing,
  });

  /// Signed balance in group minor units.
  final int netMinor;

  /// Group currency metadata.
  final Currency currency;

  /// Whether debts are simplified.
  final bool simplifyDebts;

  /// Whether the viewer left the group (read-only).
  final bool left;

  /// Whether the group has any expense or settlement rows.
  final bool hasRows;

  /// Number of people with a direct positive obligation to the viewer.
  final int peopleWhoOweYou;

  /// Whether a sync run is active and should show the sweep.
  final bool syncing;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final Color amountColor;
    final String ariaLabel;
    if (netMinor > 0) {
      amountColor = TeiloColors.acid;
      ariaLabel = l10n.groupsOwedToYou;
    } else if (netMinor < 0) {
      amountColor = TeiloColors.rose;
      ariaLabel = l10n.groupsYouOwe;
    } else {
      amountColor = TeiloColors.paper;
      ariaLabel = l10n.groupsAllSquare;
    }
    final String subline;
    if (left) {
      subline = l10n.groupBalanceLeft;
    } else if (netMinor > 0) {
      subline = l10n.groupBalanceOwed(peopleWhoOweYou);
    } else if (netMinor < 0) {
      subline = l10n.groupBalanceOwe;
    } else if (hasRows) {
      subline = l10n.groupBalanceSquare(currency.code);
    } else {
      subline = l10n.groupBalanceEmpty;
    }
    String formatAbs(int value) {
      return MoneyFormatter.format(
        Money(minorUnits: value, currency: currency),
        locale: 'en_US',
      );
    }

    final formattedAmount = formatAbs(netMinor.abs());
    final tile = TeiloTile(
      padding: const EdgeInsets.fromLTRB(
        TeiloSpacing.x8,
        TeiloSpacing.x8,
        TeiloSpacing.x8,
        TeiloSpacing.x5,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  l10n.groupBalanceLabel.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TeiloTypography.labelMono,
                ),
              ),
              const SizedBox(width: TeiloSpacing.x4),
              Text(
                (simplifyDebts ? l10n.groupSimplifyOn : l10n.groupDirectIous)
                    .toUpperCase(),
                maxLines: 1,
                style: TeiloTypography.labelMonoSmall.copyWith(
                  color: TeiloColors.faint,
                ),
              ),
            ],
          ),
          const SizedBox(height: TeiloSpacing.x3),
          Semantics(
            key: const Key('balance-hero-amount'),
            container: true,
            label: l10n.groupHeroAria(
              ariaLabel,
              formattedAmount,
              currency.code,
            ),
            child: ExcludeSemantics(
              child: TweenedNumber(
                netMinor.abs(),
                formatAbs,
                style: TeiloTypography.amount.copyWith(color: amountColor),
              ),
            ),
          ),
          const SizedBox(height: TeiloSpacing.x3),
          Text(
            subline.toUpperCase(),
            style: TeiloTypography.labelMono.copyWith(color: TeiloColors.muted),
          ),
        ],
      ),
    );

    return ClipRRect(
      key: const Key('balance-hero'),
      borderRadius: TeiloBorders.all(TeiloRadii.xl),
      child: Stack(
        children: <Widget>[
          tile,
          if (syncing)
            const Positioned.fill(
              child: IgnorePointer(
                child: _HeroSweep(key: Key('balance-hero-sweep')),
              ),
            ),
        ],
      ),
    );
  }
}

class _HeroSweep extends StatefulWidget {
  const new({super.key});

  @override
  State<_HeroSweep> createState() => _HeroSweepState();
}

class _HeroSweepState extends State<_HeroSweep>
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
        ..value = 0;
      return;
    }
    if (!_configured) {
      _configured = true;
      _controller
        ..duration = motion.sweep
        ..repeat();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final transparent = TeiloColors.paper.withValues(alpha: TeiloAlphas.none);
    final highlight = TeiloColors.paper.withValues(alpha: TeiloAlphas.inkTint);
    final band = FractionallySizedBox(
      widthFactor: TeiloComponentMetrics.skeletonShimmerWidthFactor,
      heightFactor: 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            colors: <Color>[transparent, highlight, transparent],
            stops: TeiloComponentMetrics.skeletonShimmerStops,
          ),
        ),
      ),
    );
    if (_reduced) {
      return Align(child: band);
    }
    return AnimatedBuilder(
      animation: _controller,
      child: band,
      builder: (context, child) {
        final x =
            TeiloComponentMetrics.skeletonShimmerOrigin +
            TeiloComponentMetrics.skeletonShimmerSpan *
                _controller.value.clamp(0, 1);
        return Align(alignment: Alignment(x, 0), child: child);
      },
    );
  }
}
