import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Shared temporary scaffold used by Phase 3 placeholder routes.
///
/// Every placeholder shows a localized title, optional route data and optional
/// actions. Phase 4 replaces each placeholder with its real feature screen.
class PlaceholderScaffold extends StatelessWidget {
  /// Creates a placeholder scaffold with [title].
  const new({
    super.key,
    required this.title,
    this.subtitle,
    this.details = const <Widget>[],
    this.actions = const <Widget>[],
    this.fillerCount = 40,
    this.listKey,
  });

  /// Localized screen title.
  final String title;

  /// Optional localized supporting copy.
  final String? subtitle;

  /// Route parameter widgets rendered above the placeholder body.
  final List<Widget> details;

  /// Optional localized action controls.
  final List<Widget> actions;

  /// Number of placeholder tiles added to keep root lists scrollable.
  final int fillerCount;

  /// Optional key applied to the scrollable list.
  final Key? listKey;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final header = <Widget>[
      Text(title, style: TeiloTypography.greet),
      if (subtitle != null) ...<Widget>[
        const SizedBox(height: TeiloSpacing.x4),
        Text(subtitle!, style: TeiloTypography.bodyLede),
      ],
      if (details.isNotEmpty) ...<Widget>[
        const SizedBox(height: TeiloSpacing.x8),
        ...details,
      ],
      const SizedBox(height: TeiloSpacing.x8),
      Text(l10n.placeholderComingSoon, style: TeiloTypography.body),
      if (actions.isNotEmpty) ...<Widget>[
        const SizedBox(height: TeiloSpacing.x10),
        for (final action in actions) ...<Widget>[
          action,
          const SizedBox(height: TeiloSpacing.x4),
        ],
      ],
      if (fillerCount > 0) const SizedBox(height: TeiloSpacing.x4),
    ];

    return Scaffold(
      backgroundColor: TeiloColors.graphite,
      body: SafeArea(
        child: ListView(
          key: listKey,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(
            TeiloSpacing.screenHorizontal,
            TeiloSpacing.x20,
            TeiloSpacing.screenHorizontal,
            TeiloSpacing.x31,
          ),
          children: <Widget>[
            ...header,
            for (var index = 0; index < fillerCount; index++)
              Padding(
                padding: const EdgeInsets.only(bottom: TeiloSpacing.x4),
                child: TeiloTile(
                  padding: const EdgeInsets.all(TeiloSpacing.x8),
                  child: Text(
                    l10n.placeholderComingSoon,
                    style: TeiloTypography.body,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Small route-parameter label used by placeholder screens.
class PlaceholderDetail extends StatelessWidget {
  /// Creates a route detail with [value] and an optional [valueKey].
  const new({super.key, required this.value, this.valueKey});

  /// Route parameter value shown as data.
  final String value;

  /// Optional key applied to the value text.
  final Key? valueKey;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: TeiloSpacing.x2),
      child: Text(value, key: valueKey, style: TeiloTypography.bodySmall),
    );
  }
}
