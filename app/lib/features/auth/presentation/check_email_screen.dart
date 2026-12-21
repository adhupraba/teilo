import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/auth/data/auth_repository.dart';
import 'package:teilo/features/auth/presentation/widgets/auth_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Sign-up email confirmation screen (`ui-spec.md` §5.5).
class CheckEmailScreen extends ConsumerStatefulWidget {
  /// Creates the Check email screen for [email].
  const new({super.key, this.email, this.linkExpired = false});

  /// Recipient email address carried from Sign up or the route query.
  final String? email;

  /// Whether a confirmation deep link failed or expired.
  final bool linkExpired;

  @override
  ConsumerState<CheckEmailScreen> createState() => _CheckEmailScreenState();
}

class _CheckEmailScreenState extends ConsumerState<CheckEmailScreen> {
  bool _resending = false;
  String? _resendError;
  late bool _linkExpired;

  @override
  void initState() {
    super.initState();
    _linkExpired = widget.linkExpired;
  }

  @override
  void didUpdateWidget(covariant CheckEmailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.linkExpired != widget.linkExpired) {
      _linkExpired = widget.linkExpired;
    }
  }

  Future<void> _resend() async {
    if (_resending) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final email = widget.email ?? '';
    setState(() {
      _resending = true;
      _resendError = null;
    });
    try {
      await ref.read(authRepositoryProvider).resendVerificationEmail(email);
      if (!mounted) {
        return;
      }
      ref
          .read(noticeControllerProvider.notifier)
          .enqueue(NoticeEvent.confirmationEmailResent(email: email));
      setState(() {
        _linkExpired = false;
      });
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _resendError = l10n.resendFailedNotice;
      });
    } finally {
      if (mounted) {
        setState(() {
          _resending = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final redirect = authRedirectOf(context);
    final email = widget.email?.trim();
    final displayEmail = email != null && email.isNotEmpty
        ? email
        : l10n.checkEmailGenericEmail;
    final signInLocation = authLocation(TeiloRoutes.signIn, redirect: redirect);
    const marker = '\u0000';
    final template = l10n.checkEmailBody(marker);
    final parts = template.split(marker);

    return AuthScaffold(
      key: const Key('check-email-screen'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          StaggeredEntrance(
            0,
            AuthTopBar(
              title: l10n.checkEmailKicker,
              onBack: () => context.go(signInLocation),
            ),
          ),
          const SizedBox(height: TeiloSpacing.x6),
          StaggeredEntrance(
            1,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Center(child: AuthIconTile(LucideIcons.mail)),
                const SizedBox(height: TeiloSpacing.x9),
                AuthHeader(title: l10n.checkEmailTitle, centered: true),
                const SizedBox(height: TeiloSpacing.x4),
                Text.rich(
                  TextSpan(
                    style: TeiloTypography.bodyLede,
                    children: <InlineSpan>[
                      if (parts.isNotEmpty) TextSpan(text: parts.first),
                      TextSpan(
                        text: displayEmail,
                        style: TeiloTypography.bodyLede.copyWith(
                          color: TeiloColors.paper,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (parts.length > 1) TextSpan(text: parts[1]),
                    ],
                  ),
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
          if (_resendError != null || _linkExpired) ...<Widget>[
            const SizedBox(height: TeiloSpacing.x6),
            AuthErrorCard(_resendError ?? l10n.checkEmailLinkExpiredError),
          ],
          const SizedBox(height: TeiloSpacing.x10),
          StaggeredEntrance(
            2,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                TeiloKey(
                  _resending ? l10n.resendingEmail : l10n.resendEmail,
                  key: const Key('check-email-resend'),
                  size: TeiloKeySize.tall,
                  fullWidth: true,
                  enabled: !_resending,
                  onTap: _resend,
                ),
                const SizedBox(height: TeiloSpacing.x4),
                TeiloTextButton(
                  l10n.useDifferentEmail,
                  key: const Key('check-email-different'),
                  variant: TeiloTextButtonVariant.linkrow,
                  onTap: () => context.push(signInLocation),
                ),
              ],
            ),
          ),
          const SizedBox(height: TeiloSpacing.x8),
          StaggeredEntrance(3, AuthNote(l10n.checkEmailNote, centered: true)),
        ],
      ),
    );
  }
}
