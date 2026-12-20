import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/config/cached_config.dart';
import 'package:teilo/core/config/config_repository.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/auth/data/auth_repository.dart';
import 'package:teilo/features/auth/presentation/widgets/auth_scaffold.dart';
import 'package:teilo/features/common/presentation/confirm_sheet.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Server address screen for the signed-out quiet entry and signed-in account
/// variant (`ui-spec.md` §5.8).
class ServerAddressScreen extends ConsumerStatefulWidget {
  /// Creates the Server address screen.
  ///
  /// Set [signedIn] for the `/account/server` warning variant.
  const new({super.key, this.signedIn = false});

  /// Whether the screen is shown from a signed-in account.
  final bool signedIn;

  @override
  ConsumerState<ServerAddressScreen> createState() =>
      _ServerAddressScreenState();
}

class _ServerAddressScreenState extends ConsumerState<ServerAddressScreen> {
  late final TextEditingController _serverController;

  String? _fieldError;
  bool _reachError = false;
  bool _busy = false;
  bool _showConfirm = false;
  ServerConfig? _pendingConfig;
  String? _pendingNormalized;

  @override
  void initState() {
    super.initState();
    final current =
        ref.read(authControllerProvider.notifier).serverUrl() ??
        ref.read(apiBaseUrlProvider);
    _serverController = TextEditingController(text: current)
      ..addListener(_clearFieldError);
  }

  @override
  void dispose() {
    _serverController
      ..removeListener(_clearFieldError)
      ..dispose();
    super.dispose();
  }

  void _clearFieldError() {
    if (_fieldError == null && !_reachError) {
      return;
    }
    setState(() {
      _fieldError = null;
      _reachError = false;
    });
  }

  String _returnLocation() {
    final from = authFromOf(context);
    if (from != null) {
      return authLocation(from, redirect: authRedirectOf(context));
    }
    if (widget.signedIn) {
      return TeiloRoutes.account;
    }
    return authLocation(TeiloRoutes.welcome, redirect: authRedirectOf(context));
  }

  void _goBack() {
    if (context.canPop()) {
      context.pop();
      return;
    }
    context.go(_returnLocation());
  }

  Future<void> _submit() async {
    if (_busy) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final raw = _serverController.text.trim();
    final String normalized;
    try {
      normalized = normalizeServerUrl(Uri.parse(raw));
    } on FormatException {
      setState(() {
        _fieldError = l10n.serverUrlInvalidError;
        _reachError = false;
      });
      return;
    }
    setState(() {
      _fieldError = null;
      _reachError = false;
      _busy = true;
    });
    try {
      final config = await ref
          .read(configRepositoryProvider)
          .fetchConfig(Uri.parse(normalized));
      if (!mounted) {
        return;
      }
      if (widget.signedIn) {
        setState(() {
          _busy = false;
          _pendingConfig = config;
          _pendingNormalized = normalized;
          _showConfirm = true;
        });
        return;
      }
      await ref
          .read(authRepositoryProvider)
          .saveServer(Uri.parse(normalized), config: config);
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
      });
      if (context.canPop()) {
        context.pop();
      } else {
        context.go(_returnLocation());
      }
    } on FormatException {
      if (!mounted) {
        return;
      }
      setState(() {
        _fieldError = l10n.serverUrlInvalidError;
        _reachError = false;
      });
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _reachError = true;
      });
    } finally {
      if (mounted && _busy) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  Future<void> _confirmChangeServer() async {
    final config = _pendingConfig;
    final normalized = _pendingNormalized;
    if (config == null || normalized == null) {
      return;
    }
    setState(() {
      _showConfirm = false;
      _busy = true;
    });
    try {
      await ref
          .read(authRepositoryProvider)
          .changeServer(Uri.parse(normalized), config: config);
      if (!mounted) {
        return;
      }
      context.go(TeiloRoutes.welcome);
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _reachError = true;
      });
    } finally {
      if (mounted && _busy) {
        setState(() {
          _busy = false;
        });
      }
    }
  }

  void _cancelConfirm() {
    setState(() {
      _showConfirm = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final ctaLabel = widget.signedIn ? l10n.changeServer : l10n.useThisServer;
    final busyLabel = widget.signedIn
        ? l10n.serverValidating
        : l10n.serverSaving;

    return AuthScaffold(
      key: const Key('server-address-screen'),
      overlay: _showConfirm
          ? ConfirmSheet(
              kind: ConfirmKind.changeServer,
              onCancel: _cancelConfirm,
              onConfirm: _confirmChangeServer,
            )
          : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          StaggeredEntrance(
            0,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                AuthTopBar(title: l10n.serverKicker, onBack: _goBack),
                const SizedBox(height: TeiloSpacing.x6),
                AuthHeader(
                  kicker: l10n.serverSubKicker,
                  title: l10n.serverAddressTitle,
                ),
                const SizedBox(height: TeiloSpacing.x4),
                Text(l10n.serverLede, style: TeiloTypography.bodyLede),
              ],
            ),
          ),
          const SizedBox(height: TeiloSpacing.x7),
          StaggeredEntrance(
            1,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                TeiloField(
                  l10n.serverUrlLabel,
                  _serverController,
                  placeholder: l10n.serverDefaultUrl,
                  keyboardType: TextInputType.url,
                  autofillHints: const <String>[AutofillHints.url],
                  errorText: _fieldError,
                ),
                if (widget.signedIn) ...<Widget>[
                  const SizedBox(height: TeiloSpacing.x5),
                  Container(
                    key: const Key('server-change-warning'),
                    padding: const EdgeInsets.all(TeiloSpacing.x7),
                    decoration: BoxDecoration(
                      color: TeiloColors.roseTint08,
                      borderRadius: TeiloBorders.all(TeiloRadii.key),
                      border: Border.all(color: TeiloColors.roseBorder35),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          l10n.beforeChangeServer.toUpperCase(),
                          style: TeiloTypography.labelMono,
                        ),
                        const SizedBox(height: TeiloSpacing.x2),
                        Text(
                          l10n.changeServerWarning,
                          style: TeiloTypography.bodySmall.copyWith(
                            color: TeiloColors.muted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: TeiloSpacing.x5),
                AuthHint(l10n.serverHint),
                if (_reachError) ...<Widget>[
                  const SizedBox(height: TeiloSpacing.x5),
                  AuthErrorCard(
                    l10n.serverReachError,
                    action: Align(
                      alignment: Alignment.centerLeft,
                      child: TeiloKey(
                        l10n.retry,
                        key: const Key('server-retry'),
                        size: TeiloKeySize.small,
                        onTap: _submit,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: TeiloSpacing.x8),
                TeiloCta(
                  ctaLabel,
                  key: const Key('server-submit'),
                  state: _busy ? TeiloCtaState.busy : TeiloCtaState.idle,
                  onBusyLabel: busyLabel,
                  onTap: _submit,
                ),
                const SizedBox(height: TeiloSpacing.x8),
                AuthNote(l10n.serverNote),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
