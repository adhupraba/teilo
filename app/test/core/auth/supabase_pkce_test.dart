import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
// Test-only fake HTTP transport for the real GoTrue client; `http` is pinned
// transitively by supabase_flutter.
// ignore: depend_on_referenced_packages
import 'package:http/http.dart' as http;
// MockClient lives in the testing helper of the same pinned package.
// ignore: depend_on_referenced_packages
import 'package:http/testing.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:teilo/core/auth/secure_session_store.dart';
import 'package:teilo/core/auth/supabase_auth_gateway.dart';
import 'package:teilo/core/config/cached_config.dart';

import '../../support/fake_secure_storage.dart';
import '../config/test_config_fixtures.dart';

void main() {
  test('createSupabaseClient wires PKCE secure storage for real signUp/resend/reset', () async {
    final storage = InMemorySecureStorage();
    final store = SecureSessionStore(storage: storage);
    final config = ServerConfig.fromJson(
      validConfigJson(authUrl: 'HTTPS://Auth.Example.COM:443/'),
    );
    final requests = <http.Request>[];
    final mockHttp = MockClient((request) async {
      requests.add(request);
      if (request.url.path == '/auth/v1/signup') {
        return http.Response(
          jsonEncode(<String, dynamic>{
            'id': 'user-1',
            'email': 'alice@example.com',
            'aud': 'authenticated',
            'created_at': '2026-01-01T00:00:00.000Z',
          }),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      if (request.url.path == '/auth/v1/resend') {
        return http.Response(
          jsonEncode(<String, dynamic>{'message_id': 'message-1'}),
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      if (request.url.path == '/auth/v1/recover') {
        return http.Response(
          '{}',
          200,
          headers: <String, String>{'content-type': 'application/json'},
        );
      }
      fail('Unexpected auth request: ${request.method} ${request.url}');
    });

    String? capturedUrl;
    String? capturedKey;
    AuthClientOptions? capturedAuthOptions;
    final client = createSupabaseClient(
      config,
      store,
      clientFactory: (url, key, {required authOptions}) {
        capturedUrl = url;
        capturedKey = key;
        capturedAuthOptions = authOptions;
        return SupabaseClient(
          url,
          key,
          authOptions: authOptions,
          httpClient: mockHttp,
        );
      },
    );
    final gateway = SupabaseAuthGateway(
      config: config,
      sessionStore: store,
      client: client,
    );

    expect(capturedUrl, 'https://auth.example.com');
    expect(capturedKey, 'sb_publishable_placeholder');
    final options = capturedAuthOptions! as FlutterAuthClientOptions;
    expect(options.pkceAsyncStorage, isNotNull);
    expect(options.localStorage, same(store));

    final signUp = await gateway.signUp(
      'alice@example.com',
      'password-1',
      'Alice',
    );
    expect(signUp.requiresEmailConfirmation, isTrue);
    await gateway.resendVerificationEmail('alice@example.com');
    await gateway.sendPasswordReset('alice@example.com');

    expect(requests.map((request) => request.url.path).toList(), <String>[
      '/auth/v1/signup',
      '/auth/v1/resend',
      '/auth/v1/recover',
    ]);
    for (final request in requests) {
      final body = jsonDecode(request.body) as Map<String, dynamic>;
      expect(body['code_challenge'], isA<String>());
      expect((body['code_challenge'] as String).isNotEmpty, isTrue);
      expect(body['code_challenge_method'], 's256');
    }
    expect(
      storage.data.keys.any(
        (key) => key.endsWith('supabase.auth.token-code-verifier'),
      ),
      isTrue,
    );

    await gateway.dispose();
  });
}
