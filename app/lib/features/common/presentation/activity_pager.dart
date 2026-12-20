import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/api/models/models.dart'
    show Activity, ActivityListResponse;
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Loads one page of older activity for [before], or the newest page when null.
typedef ActivityPageFetcher = Future<ActivityListResponse> Function(
  String? before,
);

/// Persists a fetched page of activity rows into the local cache.
typedef ActivityCacheWriter = Future<void> Function(List<Activity> items);

/// Shared cursor pager for Activity feeds and per-expense history.
///
/// Owns the `before` cursor (`next_before` from the server), single-flight
/// loading, error/retry state, has-more tracking and the cache write contract.
/// The cache callback receives every successfully fetched page so callers can
/// upsert the returned [Activity] rows into Drift before notifying listeners.
class ActivityPager extends ChangeNotifier {
  /// Creates a pager over [fetchPage] with an optional [cache] writer.
  new({required this.fetchPage, this.cache});

  /// Loader invoked with the `before` cursor of the page to fetch.
  final ActivityPageFetcher fetchPage;

  /// Optional cache writer invoked after each successful page fetch.
  final ActivityCacheWriter? cache;

  bool _isLoading = false;
  bool _hasError = false;
  bool _hasMore = true;
  String? _nextBefore;
  int _pagesLoaded = 0;
  int _generation = 0;
  bool _disposed = false;

  /// Whether a page request is currently in flight.
  bool get isLoading => _isLoading;

  /// Whether the last page request failed and can be retried.
  bool get hasError => _hasError;

  /// Whether older pages may still exist.
  bool get hasMore => _hasMore;

  /// Cursor to pass as `before` for the next older page.
  String? get nextBefore => _nextBefore;

  /// Number of pages successfully loaded since construction or [reset].
  int get pagesLoaded => _pagesLoaded;

  /// Requests the next older page.
  ///
  /// Concurrent calls while loading are ignored. After an error, calling this
  /// method retries from the same cursor. Errors are reflected in [hasError]
  /// and never thrown to the caller.
  Future<void> loadMore() async {
    if (_isLoading || !_hasMore) {
      return;
    }
    final generation = _generation;
    final requestedBefore = _nextBefore;
    _isLoading = true;
    _hasError = false;
    _notify();
    try {
      final page = await fetchPage(requestedBefore);
      if (generation != _generation) {
        return;
      }
      final cacheWriter = cache;
      if (cacheWriter != null) {
        await cacheWriter(page.items);
        if (generation != _generation) {
          return;
        }
      }
      final next = page.nextBefore;
      _nextBefore = next;
      _hasMore = next != null && next.isNotEmpty && next != requestedBefore;
      _pagesLoaded++;
      _isLoading = false;
      _hasError = false;
      _notify();
    } on Object {
      if (generation != _generation) {
        return;
      }
      _isLoading = false;
      _hasError = true;
      _notify();
    }
  }

  /// Clears all paging state and ignores any in-flight response.
  void reset() {
    _generation++;
    _isLoading = false;
    _hasError = false;
    _hasMore = true;
    _nextBefore = null;
    _pagesLoaded = 0;
    _notify();
  }

  void _notify() {
    if (!_disposed) {
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _generation++;
    super.dispose();
  }
}

/// Inline list-end footer for an [ActivityPager].
///
/// Shows the shared loading row while an older page is in flight, or the
/// inline error copy with a manual Retry key after a failure. When it is
/// visible in the viewport and [autoLoad] is true, it requests one page; that
/// auto-load is done at most once per scroll position so a visible error never
/// loops and later pages require scrolling again.
class ActivityPagerFooter extends StatefulWidget {
  /// Creates the footer for [pager].
  const new({super.key, required this.pager, this.autoLoad = true});

  /// Shared cursor pager.
  final ActivityPager pager;

  /// Whether the footer should request a page when it becomes visible.
  final bool autoLoad;

  @override
  State<ActivityPagerFooter> createState() => _ActivityPagerFooterState();
}

class _ActivityPagerFooterState extends State<ActivityPagerFooter> {
  ScrollPosition? _position;
  bool _autoRequested = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final position = Scrollable.maybeOf(context)?.position;
    if (position != _position) {
      _position?.removeListener(_onScroll);
      _position = position;
      _position?.addListener(_onScroll);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _maybeAutoLoad();
      }
    });
  }

  @override
  void dispose() {
    _position?.removeListener(_onScroll);
    super.dispose();
  }

  void _onScroll() {
    final pager = widget.pager;
    if (pager.isLoading || pager.hasError) {
      return;
    }
    _autoRequested = false;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _maybeAutoLoad();
      }
    });
    _maybeAutoLoad();
  }

  bool _isVisible() {
    if (!mounted) {
      return false;
    }
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.attached) {
      return false;
    }
    final topLeft = renderObject.localToGlobal(Offset.zero);
    final bottomRight = renderObject.localToGlobal(
      renderObject.size.bottomRight(Offset.zero),
    );
    final viewportHeight =
        MediaQuery.maybeOf(context)?.size.height ?? TeiloSizes.deviceHeight;
    return bottomRight.dy > 0 && topLeft.dy < viewportHeight;
  }

  void _maybeAutoLoad() {
    if (!mounted || !widget.autoLoad) {
      return;
    }
    final pager = widget.pager;
    if (_autoRequested || !pager.hasMore || pager.isLoading || pager.hasError) {
      return;
    }
    if (!_isVisible()) {
      return;
    }
    _autoRequested = true;
    unawaited(pager.loadMore());
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return AnimatedBuilder(
      animation: widget.pager,
      builder: (context, _) {
        final pager = widget.pager;
        if (pager.hasError) {
          return Padding(
            key: const Key('activity-pager-error'),
            padding: const EdgeInsets.symmetric(vertical: TeiloSpacing.x5),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  l10n.activityLoadOlderError,
                  style: TeiloTypography.hintText,
                ),
                const SizedBox(height: TeiloSpacing.x3),
                IntrinsicWidth(
                  child: TeiloKey(
                    l10n.retry,
                    key: const Key('activity-pager-retry'),
                    variant: TeiloKeyVariant.signal,
                    onTap: () {
                      unawaited(pager.loadMore());
                    },
                  ),
                ),
              ],
            ),
          );
        }
        if (pager.isLoading) {
          return Padding(
            key: const Key('activity-pager-loading'),
            padding: const EdgeInsets.symmetric(vertical: TeiloSpacing.x5),
            child: Row(
              children: <Widget>[
                const TeiloSkeleton(
                  width: TeiloSizes.iconSmall,
                  height: TeiloSizes.iconSmall,
                  borderRadius: TeiloRadii.pill,
                ),
                const SizedBox(width: TeiloSpacing.x4),
                Expanded(
                  child: Text(
                    l10n.activityLoadingOlder,
                    style: TeiloTypography.labelMonoSmall.copyWith(
                      color: TeiloColors.signal,
                    ),
                  ),
                ),
              ],
            ),
          );
        }
        return const SizedBox.shrink();
      },
    );
  }
}
