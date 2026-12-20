import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/features/expenses/presentation/widgets/expense_party.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Split bar preview driven by canonical participant allocations.
class SplitPreviewBar extends StatelessWidget {
  /// Creates a split preview bar.
  const new({
    super.key,
    required this.memberIds,
    required this.allocations,
    required this.currency,
    required this.profiles,
    required this.currentUserId,
  });

  /// Active member ids in display order.
  final List<String> memberIds;

  /// Canonical allocated minor units keyed by participant user id.
  final Map<String, int> allocations;

  /// Group currency metadata.
  final Currency currency;

  /// Cached profiles used for tones and accessible names.
  final Map<String, Profile> profiles;

  /// Signed-in viewer user id.
  final String currentUserId;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final segments = <TeiloSplitSegment>[];
    final labels = <String>[];
    for (var index = 0; index < memberIds.length; index++) {
      final userId = memberIds[index];
      final amount = allocations[userId];
      if (amount == null) {
        continue;
      }
      final name = expenseMemberName(
        userId: userId,
        currentUserId: currentUserId,
        profiles: profiles,
        l10n: l10n,
      );
      final formatted = MoneyFormatter.format(
        Money(minorUnits: amount, currency: currency),
        locale: 'en_US',
      );
      segments.add(
        TeiloSplitSegment(
          tone: expenseMemberTone(profiles[userId], fallbackIndex: index),
          value: amount.toDouble(),
          label: '$name $formatted',
        ),
      );
      labels.add('$name $formatted');
    }
    return TeiloSplitBar(segments, semanticLabel: labels.join(', '));
  }
}
