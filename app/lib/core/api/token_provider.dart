/// Supplies access tokens and refreshes the current auth session.
abstract interface class TokenProvider {
  /// Returns the current bearer access token, or `null` when signed out.
  Future<String?> accessToken();

  /// Attempts to refresh the session once; returns whether it succeeded.
  Future<bool> refreshSession();
}
