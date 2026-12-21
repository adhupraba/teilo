import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/auth/data/auth_repository.dart';
import 'package:teilo/features/auth/presentation/widgets/auth_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Password recovery screen opened from the reset deep link
/// (`ui-spec.md` §5.7).
class ResetPasswordScreen extends ConsumerStatefulWidget {
  /// Creates the Reset password screen.
  const new({super.key, this.expired = false});

  /// Whether the recovery deep link failed or expired before opening.
  final bool expired;

  @override
  ConsumerState<ResetPasswordScreen> createState() =>
      _ResetPasswordScreenState();
}

class _ResetPasswordScreenState extends ConsumerState<ResetPasswordScreen> {
  final TextEditingController _newPasswordController = TextEditingController();
  final TextEditingController _confirmPasswordController =
      TextEditingController();

  String? _newPasswordError;
  String? _confirmPasswordError;
  String? _formError;
  bool _submitting = false;
  late bool _expired;
  bool _success = false;

  @override
  void initState() {
    super.initState();
    _expired = widget.expired;
    _newPasswordController.addListener(_clearErrors);
    _confirmPasswordController.addListener(_clearErrors);
  }

  @override
  void didUpdateWidget(covariant ResetPasswordScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expired != widget.expired) {
      _expired = widget.expired;
    }
  }

  @override
  void dispose() {
    _newPasswordController
      ..removeListener(_clearErrors)
      ..dispose();
    _confirmPasswordController
      ..removeListener(_clearErrors)
      ..dispose();
    super.dispose();
  }

  void _clearErrors() {
    if (_newPasswordError == null &&
        _confirmPasswordError == null &&
        _formError == null) {
      return;
    }
    setState(() {
      _newPasswordError = null;
      _confirmPasswordError = null;
      _formError = null;
    });
  }

  Future<void> _submit() async {
    if (_submitting) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final password = _newPasswordController.text;
    final confirm = _confirmPasswordController.text;
    final newError = password.length < 8 ? l10n.errorPasswordLength : null;
    final confirmError = password != confirm
        ? l10n.errorPasswordMismatch
        : null;
    if (newError != null || confirmError != null) {
      setState(() {
        _newPasswordError = newError;
        _confirmPasswordError = confirmError;
        _formError = null;
      });
      return;
    }
    setState(() {
      _newPasswordError = null;
      _confirmPasswordError = null;
      _formError = null;
      _submitting = true;
    });
    try {
      await ref.read(authRepositoryProvider).updatePassword(password);
      if (!mounted) {
        return;
      }
      setState(() {
        _success = true;
      });
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      if (error is AuthGatewayException) {
        switch (error.code) {
          case AuthErrorCode.network:
          case AuthErrorCode.rateLimited:
          case AuthErrorCode.weakPassword:
            setState(() {
              _formError = authErrorMessage(l10n, error);
            });
          case AuthErrorCode.cancelled:
            break;
          case AuthErrorCode.invalidCredentials:
          case AuthErrorCode.emailNotConfirmed:
          case AuthErrorCode.emailInUse:
          case AuthErrorCode.unknown:
            setState(() {
              _expired = true;
              _formError = null;
            });
        }
      } else {
        setState(() {
          _expired = true;
          _formError = null;
        });
      }
    } finally {
      if (mounted) {
        setState(() {
          _submitting = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final redirect = authRedirectOf(context);
    final signInLocation = authLocation(TeiloRoutes.signIn, redirect: redirect);
    final forgotLocation = authLocation(
      TeiloRoutes.forgotPassword,
      redirect: redirect,
    );

    final Widget body;
    if (_success) {
      body = StaggeredEntrance(
        1,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            const Center(child: AuthIconTile(LucideIcons.circleCheck)),
            const SizedBox(height: TeiloSpacing.x9),
            AuthHeader(title: l10n.passwordUpdatedTitle, centered: true),
            const SizedBox(height: TeiloSpacing.x4),
            Text(
              l10n.passwordUpdatedBody,
              textAlign: TextAlign.center,
              style: TeiloTypography.bodyLede,
            ),
            const SizedBox(height: TeiloSpacing.x10),
            TeiloCta(
              l10n.signIn,
              key: const Key('reset-success-signin'),
              onTap: () => context.push(signInLocation),
            ),
          ],
        ),
      );
    } else {
      body = StaggeredEntrance(
        1,
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            AuthHeader(
              kicker: l10n.resetKicker,
              title: l10n.resetPasswordTitle,
            ),
            const SizedBox(height: TeiloSpacing.x8),
            TeiloField(
              l10n.newPasswordLabel,
              _newPasswordController,
              placeholder: l10n.passwordHelper,
              obscureText: true,
              autofillHints: const <String>[AutofillHints.newPassword],
              errorText: _newPasswordError,
            ),
            const SizedBox(height: TeiloSpacing.x4),
            TeiloField(
              l10n.confirmPasswordLabel,
              _confirmPasswordController,
              placeholder: l10n.confirmPasswordPlaceholder,
              obscureText: true,
              autofillHints: const <String>[AutofillHints.newPassword],
              errorText: _confirmPasswordError,
            ),
            if (_expired || _formError != null) ...<Widget>[
              const SizedBox(height: TeiloSpacing.x4),
              if (_expired)
                AuthErrorCard(
                  l10n.resetLinkExpired,
                  action: Align(
                    alignment: Alignment.centerLeft,
                    child: TeiloKey(
                      l10n.requestNewLink,
                      key: const Key('reset-expired-action'),
                      size: TeiloKeySize.small,
                      onTap: () => context.push(forgotLocation),
                    ),
                  ),
                )
              else
                AuthErrorCard(_formError!),
            ],
            const SizedBox(height: TeiloSpacing.x8),
            TeiloCta(
              l10n.updatePassword,
              key: const Key('reset-submit'),
              state: _submitting ? TeiloCtaState.busy : TeiloCtaState.idle,
              onBusyLabel: l10n.updatingPassword,
              onTap: _submit,
            ),
            const SizedBox(height: TeiloSpacing.x8),
            AuthNote(l10n.resetNote),
          ],
        ),
      );
    }

    return AuthScaffold(
      key: const Key('reset-password-screen'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          StaggeredEntrance(
            0,
            AuthTopBar(
              title: l10n.resetTopKicker,
              onBack: () => context.go(signInLocation),
            ),
          ),
          const SizedBox(height: TeiloSpacing.x6),
          body,
        ],
      ),
    );
  }
}
