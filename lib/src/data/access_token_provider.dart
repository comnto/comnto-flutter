/// Supplies the signed-in user's access token to a `ComntoClient`.
///
/// The client asks for the token before each request that can carry one. When
/// the server refuses a token, the client calls [refresh] once and retries the
/// request once with the new token.
abstract interface class AccessTokenProvider {
  /// The current access token, or null when no user is signed in.
  Future<String?> accessToken();

  /// Replaces a token the server refused. Returns true when a new token is
  /// available from [accessToken], false when the user must sign in again.
  Future<bool> refresh();
}
