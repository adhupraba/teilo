import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/auth/data/auth_repository.dart';
import 'package:teilo/features/auth/presentation/widgets/auth_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Account creation screen (`ui-spec.md` §5.4).
class SignUpScreen extends ConsumerStatefulWidget {
  /// Creates the Sign up screen.
  const new({super.key});

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final TextEditingController _nameController = TextEditingController();
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  String? _nameError;
  String? _emailError;
  String? _passwordError;
  String? _formError;
  bool _submitting = false;
  bool _socialPending = false;

  @override
  void initState() {
    super.initState();
    _nameController.addListener(_clearErrors);
    _emailController.addListener(_clearErrors);
    _passwordController.addListener(_clearErrors);
  }

  @override
  void dispose() {
    _nameController
      ..removeListener(_clearErrors)
      ..dispose();
    _emailController
      ..removeListener(_clearErrors)
      ..dispose();
    _passwordController
      ..removeListener(_clearErrors)
      ..dispose();
    super.dispose();
  }

  void _clearErrors() {
    if (_nameError == null &&
        _emailError == null &&
        _passwordError == null &&
        _formError == null) {
      return;
    }
    setState(() {
      _nameError = null;
      _emailError = null;
      _passwordError = null;
      _formError = null;
    });
  }

  bool get _busy => _submitting || _socialPending;

  Future<void> _submit() async {
    if (_busy) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final nameError = name.isEmpty
        ? l10n.errorEnterName
        : name.length > 80
        ? l10n.errorNameTooLong
        : null;
    final emailError = email.isEmpty
        ? l10n.errorEnterEmail
        : isValidEmail(email)
        ? null
        : l10n.errorInvalidEmail;
    final passwordError = password.length < 8 ? l10n.errorPasswordLength : null;
    if (nameError != null || emailError != null || passwordError != null) {
      setState(() {
        _nameError = nameError;
        _emailError = emailError;
        _passwordError = passwordError;
        _formError = null;
      });
      return;
    }
    setState(() {
      _nameError = null;
      _emailError = null;
      _passwordError = null;
      _formError = null;
      _submitting = true;
    });
    try {
      final result = await ref
          .read(authRepositoryProvider)
          .signUp(email, password, name);
      if (!mounted) {
        return;
      }
      if (result.requiresEmailConfirmation) {
        final redirect = authRedirectOf(context);
        unawaited(
          context.push(
            authLocation(
              TeiloRoutes.checkEmail,
              email: email,
              redirect: redirect,
            ),
          ),
        );
      }
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      if (error is AuthGatewayException &&
          error.code == AuthErrorCode.cancelled) {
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

  Future<void> _social(Future<void> Function() action) async {
    if (_busy) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _formError = null;
      _socialPending = true;
    });
    try {
      await action();
    } on Object catch (error) {
      if (!mounted) {
        return;
      }
      if (error is AuthGatewayException &&
          error.code == AuthErrorCode.cancelled) {
        return;
      }
      setState(() {
        _formError = authErrorMessage(l10n, error);
      });
    } finally {
      if (mounted) {
        setState(() {
          _socialPending = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final redirect = authRedirectOf(context);
    final signInLocation = authLocation(TeiloRoutes.signIn, redirect: redirect);
    final repo = ref.read(authRepositoryProvider);

    return AuthScaffold(
      key: const Key('sign-up-screen'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          StaggeredEntrance(
            0,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                AuthTopBar(
                  title: l10n.signUpJoinKicker,
                  onBack: () => context.go(signInLocation),
                ),
                const SizedBox(height: TeiloSpacing.x6),
                AuthHeader(kicker: l10n.signUpKicker, title: l10n.signUpTitle),
              ],
            ),
          ),
          const SizedBox(height: TeiloSpacing.x8),
          StaggeredEntrance(
            1,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                TeiloField(
                  l10n.displayNameLabel,
                  _nameController,
                  placeholder: l10n.displayNamePlaceholder,
                  autofillHints: const <String>[AutofillHints.name],
                  errorText: _nameError,
                ),
                const SizedBox(height: TeiloSpacing.x4),
                TeiloField(
                  l10n.emailLabel,
                  _emailController,
                  placeholder: l10n.emailPlaceholder,
                  keyboardType: TextInputType.emailAddress,
                  autofillHints: const <String>[AutofillHints.email],
                  errorText: _emailError,
                ),
                const SizedBox(height: TeiloSpacing.x4),
                TeiloField(
                  l10n.passwordLabel,
                  _passwordController,
                  placeholder: l10n.passwordHelper,
                  obscureText: true,
                  autofillHints: const <String>[AutofillHints.newPassword],
                  errorText: _passwordError,
                  helperText: _passwordError == null
                      ? l10n.passwordHelper
                      : null,
                ),
                const SizedBox(height: TeiloSpacing.x5),
                AuthHint(l10n.signUpVerificationHint),
              ],
            ),
          ),
          if (_formError != null) ...<Widget>[
            const SizedBox(height: TeiloSpacing.x4),
            AuthErrorCard(_formError!),
          ],
          const SizedBox(height: TeiloSpacing.x6),
          StaggeredEntrance(
            2,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                TeiloCta(
                  l10n.signUpTitle,
                  key: const Key('sign-up-cta'),
                  state: _submitting ? TeiloCtaState.busy : TeiloCtaState.idle,
                  onBusyLabel: l10n.creatingAccount,
                  onTap: _submit,
                ),
                const SizedBox(height: TeiloSpacing.x8),
                AuthDivider(l10n.orContinueWith),
                const SizedBox(height: TeiloSpacing.x5),
                TeiloKey(
                  l10n.continueWithGoogle,
                  key: const Key('sign-up-google'),
                  size: TeiloKeySize.tall,
                  fullWidth: true,
                  enabled: !_busy,
                  onTap: () => _social(repo.signInWithGoogle),
                ),
                const SizedBox(height: TeiloSpacing.x5),
                TeiloKey(
                  l10n.continueWithApple,
                  key: const Key('sign-up-apple'),
                  size: TeiloKeySize.tall,
                  fullWidth: true,
                  enabled: !_busy,
                  onTap: () => _social(repo.signInWithApple),
                ),
              ],
            ),
          ),
          const SizedBox(height: TeiloSpacing.x8),
          StaggeredEntrance(
            3,
            AuthSwapLine(
              prompt: l10n.alreadyHaveAccount,
              actionLabel: l10n.signIn,
              onTap: () => context.push(signInLocation),
            ),
          ),
        ],
      ),
    );
  }
}
