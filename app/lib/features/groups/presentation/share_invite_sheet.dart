import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/services.dart' show Clipboard, ClipboardData;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/groups/data/invites_repository.dart';
import 'package:teilo/features/groups/presentation/widgets/icon_colour_picker.dart';
import 'package:teilo/features/groups/presentation/widgets/owner_rules.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Writes text to the device clipboard.
abstract interface class ClipboardWriter {
  /// Copies [text] to the clipboard.
  Future<void> writeText(String text);
}

/// Platform clipboard writer backed by [Clipboard].
class SystemClipboardWriter implements ClipboardWriter {
  /// Creates a system clipboard writer.
  const new();

  @override
  Future<void> writeText(String text) {
    return Clipboard.setData(ClipboardData(text: text));
  }
}

/// Provides the clipboard writer used by [ShareInviteSheet].
final clipboardWriterProvider = Provider<ClipboardWriter>((ref) {
  return const SystemClipboardWriter();
});

/// Opens the OS share sheet with an invite link.
abstract interface class ShareLinkSharer {
  /// Shares [url] with an optional dialog [title].
  Future<void> shareLink({required String url, String? title});
}

/// Platform share sheet backed by `share_plus`.
class SystemShareLinkSharer implements ShareLinkSharer {
  /// Creates a system share link sharer.
  const new();

  @override
  Future<void> shareLink({required String url, String? title}) async {
    await SharePlus.instance.share(ShareParams(text: url, title: title));
  }
}

/// Provides the OS share sheet adapter used by [ShareInviteSheet].
final shareLinkSharerProvider = Provider<ShareLinkSharer>((ref) {
  return const SystemShareLinkSharer();
});

/// Full-height Share / invite sheet (`ui-spec.md` §5.27).
class ShareInviteSheet extends ConsumerStatefulWidget {
  /// Creates the share invite sheet for [groupName] in [groupId].
  const new({
    super.key,
    required this.groupId,
    required this.groupName,
    this.icon = '',
    this.color = 1,
    this.onCopiedChanged,
    this.initialLink,
    this.forceCreateNewLink = false,
  });

  /// Group identifier.
  final String groupId;

  /// Group display name.
  final String groupName;

  /// Curated icon key or empty for monogram.
  final String icon;

  /// Group colour token index.
  final int color;

  /// Called with `true` after the link is copied or shared.
  final ValueChanged<bool>? onCopiedChanged;

  /// Optional preset link used by goldens and focused tests.
  final InviteLink? initialLink;

  /// Whether to always mint a fresh link instead of reusing an active one.
  ///
  /// Used by **Create another invite link** so a user with an existing (or
  /// cross-device-only) active link can still create a new local copyable URL.
  final bool forceCreateNewLink;

  @override
  ConsumerState<ShareInviteSheet> createState() => _ShareInviteSheetState();
}

class _ShareInviteSheetState extends ConsumerState<ShareInviteSheet> {
  InviteLink? _link;
  bool _loading = true;
  bool _copied = false;
  String? _error;
  bool _noticeDismissed = false;

  @override
  void initState() {
    super.initState();
    final preset = widget.initialLink;
    if (preset != null) {
      _link = preset;
      _loading = false;
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        unawaited(_load());
      }
    });
  }

  Future<void> _load() async {
    if (!mounted) {
      return;
    }
    setState(() {
      _loading = true;
      _error = null;
      _noticeDismissed = false;
    });
    try {
      final repository = ref.read(invitesRepositoryProvider);
      var links = const <InviteLink>[];
      var listed = false;
      try {
        links = await repository.listActive(widget.groupId);
        listed = true;
      } on Object {
        final cached = await repository.cachedActive(widget.groupId);
        if (cached.any((link) => link.hasLocalUrl)) {
          links = cached;
          listed = true;
        }
      }
      final now = ref.read(groupsClockProvider).now().toUtc();
      InviteLink? selected;
      if (!widget.forceCreateNewLink && listed) {
        final active = links.where((link) => link.isActiveAt(now)).toList();
        if (active.isNotEmpty) {
          for (final link in active) {
            if (link.hasLocalUrl) {
              selected = link;
              break;
            }
          }
          selected ??= active.first;
        }
      }
      selected ??= await repository.createLink(widget.groupId);
      if (!mounted) {
        return;
      }
      setState(() {
        _link = selected;
        _loading = false;
        _error = null;
        _noticeDismissed = false;
      });
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _loading = false;
        _error = AppLocalizations.of(context)!.inviteCreateError;
        _noticeDismissed = false;
      });
    }
  }

  Future<void> _copy() async {
    final url = _link?.url;
    if (url == null || url.isEmpty) {
      return;
    }
    try {
      await ref.read(clipboardWriterProvider).writeText(url);
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = AppLocalizations.of(context)!.inviteCopyError;
        _noticeDismissed = false;
      });
      return;
    }
    if (!mounted) {
      return;
    }
    setState(() {
      _copied = true;
      _error = null;
      _noticeDismissed = false;
    });
    widget.onCopiedChanged?.call(true);
  }

  Future<void> _share() async {
    final url = _link?.url;
    if (url == null || url.isEmpty) {
      return;
    }
    try {
      await ref
          .read(shareLinkSharerProvider)
          .shareLink(url: url, title: widget.groupName);
      if (!mounted) {
        return;
      }
      setState(() {
        _copied = true;
        _error = null;
        _noticeDismissed = false;
      });
      widget.onCopiedChanged?.call(true);
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _error = AppLocalizations.of(context)!.inviteShareError;
        _noticeDismissed = false;
      });
    }
  }

  void _close() {
    final navigator = Navigator.maybeOf(context);
    if (navigator != null && navigator.canPop()) {
      navigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final now = ref.watch(groupsClockProvider).now().toUtc();
    final link = _link;
    final url = link?.url;
    final copyable = link != null && url != null && url.isNotEmpty;
    final monogram = groupMonogramFor(
      widget.groupName,
      fallback: l10n.groupsMonogramFallback,
    );
    final tone = groupToneForColor(widget.color);
    final glyph = groupIconFor(widget.icon);
    final notePadding = MediaQuery.paddingOf(context).bottom;

    String? meta;
    if (link != null) {
      meta = inviteExpiryMetaText(l10n, link, now);
    }

    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        TeiloSheet(
          key: const Key('share-invite-sheet'),
          title: l10n.inviteSheetTitle,
          cancelLabel: l10n.cancel,
          onCancel: _close,
          onDismiss: _close,
          dismissSemanticLabel: l10n.dismiss,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const SizedBox(height: TeiloSpacing.x4),
              Center(
                child: TeiloGroupTile(
                  size: TeiloSizes.groupTileXl,
                  tone: tone,
                  icon: glyph,
                  code: monogram,
                ),
              ),
              const SizedBox(height: TeiloSpacing.x6),
              Text(
                widget.groupName,
                textAlign: TextAlign.center,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TeiloTypography.sectionHero,
              ),
              if (_loading)
                Padding(
                  padding: const EdgeInsets.symmetric(
                    vertical: TeiloSpacing.x8,
                  ),
                  child: Center(
                    child: Text(
                      l10n.inviteCreating,
                      key: const Key('share-invite-loading'),
                      style: TeiloTypography.labelMono,
                    ),
                  ),
                )
              else if (link != null) ...<Widget>[
                const SizedBox(height: TeiloSpacing.x5),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: TeiloSpacing.x1,
                  ),
                  child: Row(
                    children: <Widget>[
                      Text(
                        l10n.inviteLinkLabel.toUpperCase(),
                        style: TeiloTypography.labelMono,
                      ),
                      const SizedBox(width: TeiloSpacing.x4),
                      Expanded(
                        child: Text(
                          (meta ?? '').toUpperCase(),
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
                ),
                const SizedBox(height: TeiloSpacing.x4),
                _DashedLinkBox(
                  child: copyable
                      ? Text(
                          url,
                          key: const Key('share-invite-url'),
                          softWrap: true,
                          style: TeiloTypography.labelMono.copyWith(
                            color: TeiloColors.paper,
                          ),
                        )
                      : Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Text(
                              l10n.inviteCreatedOnAnotherDevice.toUpperCase(),
                              key: const Key('share-invite-other-device'),
                              style: TeiloTypography.labelMono.copyWith(
                                color: TeiloColors.paper,
                              ),
                            ),
                            const SizedBox(height: TeiloSpacing.x2),
                            Text(
                              l10n.inviteOtherDeviceNote,
                              style: TeiloTypography.hintText,
                            ),
                          ],
                        ),
                ),
                if (copyable) ...<Widget>[
                  const SizedBox(height: TeiloSpacing.x7),
                  TeiloCta(
                    _copied ? l10n.inviteLinkCopied : l10n.inviteCopyLink,
                    key: const Key('share-invite-copy'),
                    icon: _copied ? LucideIcons.check : LucideIcons.copy,
                    onTap: _copy,
                  ),
                  const SizedBox(height: TeiloSpacing.x4),
                  TeiloKey(
                    l10n.inviteShareLink,
                    key: const Key('share-invite-share'),
                    size: TeiloKeySize.tall,
                    fullWidth: true,
                    onTap: _share,
                  ),
                ],
                const SizedBox(height: TeiloSpacing.x8),
                Text(l10n.inviteSheetNote, style: TeiloTypography.hintText),
              ] else if (_error != null) ...<Widget>[
                const SizedBox(height: TeiloSpacing.x8),
                Center(
                  child: TeiloKey(
                    l10n.retry,
                    key: const Key('share-invite-retry'),
                    variant: TeiloKeyVariant.signal,
                    onTap: _load,
                  ),
                ),
              ],
            ],
          ),
        ),
        if (_error != null && !_noticeDismissed)
          Positioned(
            left: TeiloSpacing.x6,
            right: TeiloSpacing.x6,
            bottom: TeiloSpacing.x12 + notePadding,
            child: TeiloNoticeToast(_error!, () {
              setState(() {
                _noticeDismissed = true;
              });
            }, key: const Key('share-invite-error')),
          ),
      ],
    );
  }
}

class _DashedLinkBox extends StatelessWidget {
  const new({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: const _DashedBorderPainter(radius: TeiloRadii.lg),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(
          horizontal: TeiloSpacing.x8,
          vertical: TeiloSpacing.x7,
        ),
        child: child,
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

/// Shows [ShareInviteSheet] in a full-screen modal and waits for dismissal.
Future<void> showShareInviteSheet(
  BuildContext context, {
  required String groupId,
  required String groupName,
  String icon = '',
  int color = 1,
  ValueChanged<bool>? onCopiedChanged,
  InviteLink? initialLink,
  bool forceCreateNewLink = false,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierColor: TeiloColors.graphite.withValues(alpha: TeiloAlphas.none),
    transitionDuration: TeiloMotion.resolve(context).standard,
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return Material(
        type: MaterialType.transparency,
        child: ShareInviteSheet(
          groupId: groupId,
          groupName: groupName,
          icon: icon,
          color: color,
          onCopiedChanged: onCopiedChanged,
          initialLink: initialLink,
          forceCreateNewLink: forceCreateNewLink,
        ),
      );
    },
  );
}
