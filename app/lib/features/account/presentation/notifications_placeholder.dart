import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Notification settings route placeholder replaced by the real screen later.
class NotificationsPlaceholderScreen extends StatelessWidget {
  /// Creates the notifications placeholder screen.
  const new({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return PlaceholderScaffold(
      key: const Key('account-notifications-placeholder'),
      title: l10n.notificationsTitle,
    );
  }
}
