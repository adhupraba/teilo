/// Maps raw API paths to safe server-style route templates.
///
/// Raw paths can contain invite tokens or entity identifiers, so unknown paths
/// collapse to `<unknown>` and queries are never included.
String routeTemplateForPath(String path) {
  final withoutQuery = path.split('?').first;
  var normalized = withoutQuery;
  if (normalized.length > 1 && normalized.endsWith('/')) {
    normalized = normalized.substring(0, normalized.length - 1);
  }
  for (final entry in _templates) {
    if (entry.pattern.hasMatch(normalized)) {
      return entry.template;
    }
  }
  return '<unknown>';
}

final List<({RegExp pattern, String template})>
_templates = <({RegExp pattern, String template})>[
  (pattern: RegExp(r'^/v1/me$'), template: '/v1/me'),
  (
    pattern: RegExp(r'^/v1/devices/[^/]+$'),
    template: '/v1/devices/{installationId}',
  ),
  (pattern: RegExp(r'^/v1/groups$'), template: '/v1/groups'),
  (
    pattern: RegExp(r'^/v1/groups/[^/]+/members/me$'),
    template: '/v1/groups/{id}/members/me',
  ),
  (
    pattern: RegExp(r'^/v1/groups/[^/]+/members/[^/]+$'),
    template: '/v1/groups/{id}/members/{userId}',
  ),
  (
    pattern: RegExp(r'^/v1/groups/[^/]+/members$'),
    template: '/v1/groups/{id}/members',
  ),
  (
    pattern: RegExp(r'^/v1/groups/[^/]+/invites/[^/]+$'),
    template: '/v1/groups/{id}/invites/{inviteId}',
  ),
  (
    pattern: RegExp(r'^/v1/groups/[^/]+/invites$'),
    template: '/v1/groups/{id}/invites',
  ),
  (
    pattern: RegExp(r'^/v1/groups/[^/]+/snapshot$'),
    template: '/v1/groups/{id}/snapshot',
  ),
  (pattern: RegExp(r'^/v1/groups/[^/]+$'), template: '/v1/groups/{id}'),
  (
    pattern: RegExp(r'^/v1/invites/[^/]+/accept$'),
    template: '/v1/invites/{token}/accept',
  ),
  (pattern: RegExp(r'^/v1/invites/[^/]+$'), template: '/v1/invites/{token}'),
  (pattern: RegExp(r'^/join/[^/]+$'), template: '/join/{token}'),
  (
    pattern: RegExp(r'^/v1/expenses/[^/]+/comments$'),
    template: '/v1/expenses/{id}/comments',
  ),
  (pattern: RegExp(r'^/v1/expenses$'), template: '/v1/expenses'),
  (pattern: RegExp(r'^/v1/expenses/[^/]+$'), template: '/v1/expenses/{id}'),
  (pattern: RegExp(r'^/v1/settlements$'), template: '/v1/settlements'),
  (
    pattern: RegExp(r'^/v1/settlements/[^/]+$'),
    template: '/v1/settlements/{id}',
  ),
  (pattern: RegExp(r'^/v1/comments/[^/]+$'), template: '/v1/comments/{id}'),
  (pattern: RegExp(r'^/v1/sync$'), template: '/v1/sync'),
  (pattern: RegExp(r'^/v1/sync/bootstrap$'), template: '/v1/sync/bootstrap'),
  (pattern: RegExp(r'^/v1/sync/watch$'), template: '/v1/sync/watch'),
  (pattern: RegExp(r'^/v1/activity$'), template: '/v1/activity'),
  (pattern: RegExp(r'^/v1/config$'), template: '/v1/config'),
  (pattern: RegExp(r'^/healthz$'), template: '/healthz'),
  (pattern: RegExp(r'^/readyz$'), template: '/readyz'),
  (pattern: RegExp(r'^/metrics$'), template: '/metrics'),
  (pattern: RegExp(r'^/docs$'), template: '/docs'),
  (pattern: RegExp(r'^/api/openapi\.yaml$'), template: '/api/openapi.yaml'),
  (
    pattern: RegExp(r'^/\.well-known/apple-app-site-association$'),
    template: '/.well-known/apple-app-site-association',
  ),
  (
    pattern: RegExp(r'^/\.well-known/assetlinks\.json$'),
    template: '/.well-known/assetlinks.json',
  ),
];
