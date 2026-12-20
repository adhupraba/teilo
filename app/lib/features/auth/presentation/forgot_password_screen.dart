import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/auth/data/auth_repository.dart';
import 'package:teilo/features/auth/presentation/widgets/auth_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Password reset request screen (`ui-spec.md` §5.6).
class ForgotPasswordScreen extends ConsumerStatefulWidget {
  /// Creates the Forgot password screen.
  const new({super.key});

  @override
  ConsumerState<ForgotPasswordScreen> createState() =>
      _ForgotPasswordScreenState();
}

class _ForgotPasswordScreenState extends ConsumerState<ForgotPasswordScreen> {
  final TextEditingController _emailController = TextEditingController();
  String? _emailError;
  String? _formError;
  String? _sentEmail;
  bool _submitting = false;

  @override
  void initState() {
    super.initState();
    _emailController.addListener(_clearErrors);
  }

  @override
  void dispose() {
    _emailController
      ..removeListener(_clearErrors)
      ..dispose();
    super.dispose();
  }

  void _clearErrors() {
    if (_emailError == null && _formError == null) {
      return;
    }
    setState(() {
      _emailError = null;
      _formError = null;
    });
  }

  Future<void> _submit() async {
    if (_submitting) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final email = _emailController.text.trim();
    final emailError = email.isEmpty
        ? l10n.errorEnterEmail
        : isValidEmail(email)
        ? null
        : l10n.errorInvalidEmail;
    if (emailError != null) {
      setState(() {
        _emailError = emailError;
        _formError = null;
      });
      return;
    }
    setState(() {
      _emailError = null;
      _formError = null;
      _submitting = true;
    });
    try {
      await ref.read(authRepositoryProvider).sendPasswordReset(email);
      if (!mounted) {
        return;
      }
      setState(() {
        _sentEmail = email;
      });
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      setState(() {
        _formError = authErrorMessage(l10n, error);
      });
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
    final sentEmail = _sentEmail;
    void backToSignIn() {
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(signInLocation);
      }
    }

    return AuthScaffold(
      key: const Key('forgot-password-screen'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          StaggeredEntrance(
            0,
            AuthTopBar(
              title: l10n.forgotPasswordTopKicker,
              onBack: () => context.go(signInLocation),
            ),
          ),
          const SizedBox(height: TeiloSpacing.x6),
          if (sentEmail != null)
            StaggeredEntrance(
              1,
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const Center(child: AuthIconTile(LucideIcons.mail)),
                  const SizedBox(height: TeiloSpacing.x9),
                  AuthHeader(title: l10n.checkInboxTitle, centered: true),
                  const SizedBox(height: TeiloSpacing.x4),
                  Text(
                    l10n.checkInboxBody(sentEmail),
                    textAlign: TextAlign.center,
                    style: TeiloTypography.bodyLede,
                  ),
                  const SizedBox(height: TeiloSpacing.x10),
                  TeiloCta(
                    l10n.backToSignIn,
                    key: const Key('forgot-sent-back'),
                    onTap: backToSignIn,
                  ),
                ],
              ),
            )
          else
            StaggeredEntrance(
              1,
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  AuthHeader(
                    kicker: l10n.forgotPasswordKicker,
                    title: l10n.forgotPasswordTitle,
                  ),
                  const SizedBox(height: TeiloSpacing.x4),
                  Text(
                    l10n.forgotPasswordLede,
                    style: TeiloTypography.bodyLede,
                  ),
                  const SizedBox(height: TeiloSpacing.x7),
                  TeiloField(
                    l10n.emailLabel,
                    _emailController,
                    placeholder: l10n.emailPlaceholder,
                    keyboardType: TextInputType.emailAddress,
                    autofillHints: const <String>[AutofillHints.email],
                    errorText: _emailError,
                  ),
                  if (_formError != null) ...<Widget>[
                    const SizedBox(height: TeiloSpacing.x4),
                    AuthErrorCard(_formError!),
                  ],
                  const SizedBox(height: TeiloSpacing.x8),
                  TeiloCta(
                    l10n.sendResetLink,
                    key: const Key('forgot-submit'),
                    state: _submitting
                        ? TeiloCtaState.busy
                        : TeiloCtaState.idle,
                    onBusyLabel: l10n.sendingResetLink,
                    onTap: _submit,
                  ),
                  const SizedBox(height: TeiloSpacing.x4),
                  TeiloTextButton(
                    l10n.backToSignIn,
                    key: const Key('forgot-back-link'),
                    variant: TeiloTextButtonVariant.linkrow,
                    onTap: backToSignIn,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
