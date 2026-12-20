import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/groups/data/group_detail_repository.dart'
    show resolveMemberName;
import 'package:teilo/features/groups/presentation/widgets/icon_colour_picker.dart'
    show groupMonogramFor;
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Deterministic avatar tone for an editor member profile.
TeiloTone expenseMemberTone(Profile? profile, {int fallbackIndex = 0}) {
  const tones = TeiloIcons.avatarTones;
  final index = profile?.avatarColor ?? fallbackIndex;
  return tones[(index % tones.length + tones.length) % tones.length];
}

/// Display name for an editor member with viewer and unknown fallbacks.
String expenseMemberName({
  required String userId,
  required String currentUserId,
  required Map<String, Profile> profiles,
  required AppLocalizations l10n,
  bool lower = false,
}) {
  return resolveMemberName(
    userId: userId,
    currentUserId: currentUserId,
    profiles: profiles,
    l10n: l10n,
    lower: lower,
  );
}

/// Initials for an editor member avatar.
String expenseMemberInitials({
  required String userId,
  required String currentUserId,
  required Map<String, Profile> profiles,
  required AppLocalizations l10n,
}) {
  final profile = profiles[userId];
  final raw = profile != null && profile.displayName.isNotEmpty
      ? profile.displayName
      : resolveMemberName(
          userId: userId,
          currentUserId: currentUserId,
          profiles: profiles,
          l10n: l10n,
        );
  return groupMonogramFor(raw, fallback: '?');
}

/// Avatar for an edge-sheet member row using deterministic profile tone.
class ExpenseMemberAvatar extends StatelessWidget {
  /// Creates a member avatar for [userId].
  const new({
    super.key,
    required this.userId,
    required this.profiles,
    required this.currentUserId,
    this.fallbackIndex = 0,
    this.size = TeiloSizes.avatarSmall,
  });

  /// Member user id.
  final String userId;

  /// Cached profiles.
  final Map<String, Profile> profiles;

  /// Signed-in viewer user id.
  final String currentUserId;

  /// Tone index used when the profile is missing.
  final int fallbackIndex;

  /// Avatar size token.
  final double size;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final profile = profiles[userId];
    return TeiloAvatar(
      expenseMemberInitials(
        userId: userId,
        currentUserId: currentUserId,
        profiles: profiles,
        l10n: l10n,
      ),
      expenseMemberTone(profile, fallbackIndex: fallbackIndex),
      size: size,
    );
  }
}
