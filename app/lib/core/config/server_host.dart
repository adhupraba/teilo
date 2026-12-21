/// Formats a server URL as the quiet host label (scheme and trailing slash
/// stripped) used on Welcome, Sign in, Account and About.
String serverHostLabel(String? serverUrl) {
  if (serverUrl == null || serverUrl.trim().isEmpty) {
    return '';
  }
  final trimmed = serverUrl.trim();
  final uri = Uri.tryParse(trimmed);
  if (uri == null || uri.host.isEmpty) {
    var value = trimmed.replaceFirst(RegExp('^https?://'), '');
    if (value.endsWith('/')) {
      value = value.substring(0, value.length - 1);
    }
    return value;
  }
  final port = uri.hasPort ? ':${uri.port}' : '';
  final path = uri.path == '/' ? '' : uri.path;
  return '${uri.host}$port$path';
}
