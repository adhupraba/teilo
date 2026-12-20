/// Synthetic valid `/v1/config` payload shared by config tests.
Map<String, dynamic> validConfigJson({
  String apiVersion = 'v1',
  String provider = 'supabase',
  String authUrl = 'https://auth.example.com',
  String publishableKey = 'sb_publishable_placeholder',
  Map<String, dynamic>? limits,
}) {
  return <String, dynamic>{
    'api_version': apiVersion,
    'auth': <String, dynamic>{
      'provider': provider,
      'url': authUrl,
      'publishable_key': publishableKey,
    },
    'limits':
        limits ??
        <String, dynamic>{
          'max_group_members': 64,
          'max_name_length': 80,
          'max_description_length': 200,
          'max_notes_length': 2000,
          'max_comment_length': 2000,
          'max_settlement_note_length': 200,
          'max_expense_amount_minor': 999999999999,
          'invite_default_expiry_days': 7,
          'invite_max_uses': 10,
        },
  };
}

/// Synthetic valid server URL.
const String apiBaseUrl = 'https://api.example.com';

/// Synthetic second server URL.
const String otherApiBaseUrl = 'https://other.example.com';
