import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/config/server_host.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/auth/data/auth_repository.dart';
import 'package:teilo/features/auth/presentation/widgets/auth_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Email/password and social sign-in screen (`ui-spec.md` §5.3).
class SignInScreen extends ConsumerStatefulWidget {
  /// Creates the Sign in screen.
  const new({super.key});

  @override
  ConsumerState<SignInScreen> createState() => _SignInScreenState();
}

class _SignInScreenState extends ConsumerState<SignInScreen> {
  final TextEditingController _emailController = TextEditingController();
  final TextEditingController _passwordController = TextEditingController();

  String? _emailError;
  String? _passwordError;
  String? _formError;
  bool _submitting = false;
  bool _socialPending = false;

  @override
  void initState() {
    super.initState();
    _emailController.addListener(_clearErrors);
    _passwordController.addListener(_clearErrors);
  }

  @override
  void dispose() {
    _emailController
      ..removeListener(_clearErrors)
      ..dispose();
    _passwordController
      ..removeListener(_clearErrors)
      ..dispose();
    super.dispose();
  }

  void _clearErrors() {
    if (_emailError == null && _passwordError == null && _formError == null) {
      return;
    }
    setState(() {
      _emailError = null;
      _passwordError = null;
      _formError = null;
    });
  }

  bool get _busy => _submitting || _socialPending;

  Future<void> _submitEmail() async {
    if (_busy) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final email = _emailController.text.trim();
    final password = _passwordController.text;
    final emailError = email.isEmpty
        ? l10n.errorEnterEmail
        : isValidEmail(email)
        ? null
        : l10n.errorInvalidEmail;
    final passwordError = password.isEmpty ? l10n.errorEnterPassword : null;
    if (emailError != null || passwordError != null) {
      setState(() {
        _emailError = emailError;
        _passwordError = passwordError;
        _formError = null;
      });
      return;
    }
    setState(() {
      _emailError = null;
      _passwordError = null;
      _formError = null;
      _submitting = true;
    });
    try {
      await ref
          .read(authRepositoryProvider)
          .signInWithPassword(email, password);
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
    final serverUrl =
        ref.read(authControllerProvider.notifier).serverUrl() ??
        ref.read(apiBaseUrlProvider);
    final host = serverHostLabel(serverUrl);
    final forgotLocation = authLocation(
      TeiloRoutes.forgotPassword,
      redirect: redirect,
    );
    final signUpLocation = authLocation(TeiloRoutes.signUp, redirect: redirect);
    final serverLocation = authLocation(
      TeiloRoutes.server,
      redirect: redirect,
      from: TeiloRoutes.signIn,
    );
    final repo = ref.read(authRepositoryProvider);

    return AuthScaffold(
      key: const Key('sign-in-screen'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          StaggeredEntrance(
            0,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                AuthTopBar(
                  title: l10n.welcomeBack,
                  onBack: () => context.go(
                    authLocation(TeiloRoutes.welcome, redirect: redirect),
                  ),
                ),
                const SizedBox(height: TeiloSpacing.x6),
                AuthHeader(kicker: l10n.signInKicker, title: l10n.signIn),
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
                  placeholder: l10n.passwordPlaceholder,
                  obscureText: true,
                  autofillHints: const <String>[AutofillHints.password],
                  errorText: _passwordError,
                ),
                const SizedBox(height: TeiloSpacing.x2),
                Align(
                  alignment: Alignment.centerLeft,
                  child: TeiloTextButton(
                    l10n.forgotPasswordLink,
                    key: const Key('sign-in-forgot'),
                    onTap: () => context.push(forgotLocation),
                  ),
                ),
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
                  l10n.signIn,
                  key: const Key('sign-in-cta'),
                  state: _submitting ? TeiloCtaState.busy : TeiloCtaState.idle,
                  onBusyLabel: l10n.signingIn,
                  onTap: _submitEmail,
                ),
                const SizedBox(height: TeiloSpacing.x8),
                AuthDivider(l10n.orContinueWith),
                const SizedBox(height: TeiloSpacing.x5),
                TeiloKey(
                  l10n.continueWithGoogle,
                  key: const Key('sign-in-google'),
                  size: TeiloKeySize.tall,
                  fullWidth: true,
                  enabled: !_busy,
                  onTap: () => _social(repo.signInWithGoogle),
                ),
                const SizedBox(height: TeiloSpacing.x5),
                TeiloKey(
                  l10n.continueWithApple,
                  key: const Key('sign-in-apple'),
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
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                AuthSwapLine(
                  prompt: l10n.newToTeilo,
                  actionLabel: l10n.createAccount,
                  onTap: () => context.push(signUpLocation),
                ),
                const SizedBox(height: TeiloSpacing.x4),
                TeiloTextButton(
                  l10n.welcomeServerEntry(host),
                  key: const Key('sign-in-server'),
                  variant: TeiloTextButtonVariant.quiet,
                  onTap: () => context.push(serverLocation),
                ),
                const SizedBox(height: TeiloSpacing.x4),
                AuthNote(l10n.signInLegalNote),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
