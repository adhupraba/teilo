import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/common/presentation/inapp_banner.dart';
import 'package:teilo/features/common/presentation/overlays.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Persistent tab shell with platform navigation chrome.
///
/// Shows the iOS Liquid Glass capsule on iOS and the Android Kern bar on
/// Android only on the four branch roots. Pushed routes inside a branch hide
/// the bar. Root scroll notifications condense (iOS) or hide (Android) the bar
/// and the visual state resets whenever the active branch changes.
class AppShell extends ConsumerStatefulWidget {
  /// Creates the shell around [navigationShell].
  const new({super.key, required this.navigationShell});

  /// The stateful branch navigation shell managed by go_router.
  final StatefulNavigationShell navigationShell;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  static const Set<String> _rootPaths = <String>{
    '/groups',
    '/friends',
    '/activity',
    '/account',
  };

  bool _iosCondensed = false;
  bool _androidHidden = false;
  double? _reportedClearance;

  @override
  void deactivate() {
    final controller = ref.read(overlayBottomInsetProvider.notifier);
    _reportedClearance = null;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        controller.clear();
      } on Object {
        // The provider container may already be disposed during teardown.
      }
    });
    super.deactivate();
  }

  bool _isGroupDetail(String path) {
    final segments = Uri.parse(path).pathSegments;
    return segments.length == 2 && segments.first == 'groups';
  }

  @override
  void didUpdateWidget(covariant AppShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previousIndex = oldWidget.navigationShell.currentIndex;
    final nextIndex = widget.navigationShell.currentIndex;
    if (previousIndex != nextIndex) {
      _iosCondensed = false;
      _androidHidden = false;
    }
  }

  bool _handleScroll(
    ScrollNotification notification, {
    required bool isIos,
    required bool isRoot,
  }) {
    if (!isRoot ||
        notification.depth != 0 ||
        notification is! ScrollUpdateNotification) {
      return false;
    }
    final scrollDelta = notification.scrollDelta ?? 0;
    if (scrollDelta == 0) {
      return false;
    }
    final pixels = notification.metrics.pixels;

    if (isIos) {
      var condensed = _iosCondensed;
      if (pixels <= 0) {
        condensed = false;
      } else if (scrollDelta > 0 &&
          pixels > TeiloSizes.navCondenseScrollThreshold) {
        condensed = true;
      } else if (scrollDelta < 0) {
        condensed = false;
      }
      if (condensed != _iosCondensed) {
        setState(() {
          _iosCondensed = condensed;
        });
      }
    } else {
      final hidden = AndroidKernBar.shouldHide(
        previousOffset: pixels - scrollDelta,
        currentOffset: pixels,
        hidden: _androidHidden,
      );
      if (hidden != _androidHidden) {
        setState(() {
          _androidHidden = hidden;
        });
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final platform = Theme.of(context).platform;
    final isIos = platform == TargetPlatform.iOS;
    final location =
        widget.navigationShell.shellRouteContext.routerState.uri.path;
    final showNav = _rootPaths.contains(location);
    final hasFab = !showNav && _isGroupDetail(location);
    final clearance = teiloOverlayBottomClearance(
      isIos: isIos,
      hasNav: showNav,
      hasFab: hasFab,
    );
    if (_reportedClearance != clearance) {
      _reportedClearance = clearance;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        ref.read(overlayBottomInsetProvider.notifier).set(clearance);
      });
    }
    final tabs = <TeiloNavTab>[
      TeiloNavTab(icon: LucideIcons.layoutGrid, label: l10n.tabGroups),
      TeiloNavTab(icon: LucideIcons.users, label: l10n.tabFriends),
      TeiloNavTab(icon: LucideIcons.activity, label: l10n.tabActivity),
      TeiloNavTab(icon: LucideIcons.circleUser, label: l10n.tabAccount),
    ];

    final Widget navigation;
    if (isIos) {
      navigation = IosLiquidGlassNav(
        tabs: tabs,
        currentIndex: widget.navigationShell.currentIndex,
        condensed: _iosCondensed,
        onTap: _handleTabTap,
      );
    } else {
      navigation = AndroidKernBar(
        tabs: tabs,
        currentIndex: widget.navigationShell.currentIndex,
        hidden: _androidHidden,
        onTap: _handleTabTap,
      );
    }

    return Scaffold(
      backgroundColor: TeiloColors.graphite,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          NotificationListener<ScrollNotification>(
            onNotification: (notification) =>
                _handleScroll(notification, isIos: isIos, isRoot: showNav),
            child: widget.navigationShell,
          ),
          if (showNav) Positioned.fill(child: navigation),
          const TeiloOverlayLayer(children: <Widget>[InAppBanner()]),
        ],
      ),
    );
  }

  void _handleTabTap(int index) {
    final shell = widget.navigationShell;
    shell.goBranch(index, initialLocation: index == shell.currentIndex);
  }
}
