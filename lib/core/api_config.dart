class ApiConfig {
  static const String baseUrl = 'https://siladesbeng.inovasia.site';

  /// Web OAuth 2.0 Client ID (client_type: 3 pada android/app/google-services.json)
  /// agar GoogleSignIn Android menghasilkan id_token bertanda tangan Google yang valid.
  static const String googleServerClientId = String.fromEnvironment(
    'GOOGLE_SERVER_CLIENT_ID',
    defaultValue:
        '703754450805-2jd7l5lrbm01nvomg5vtpbtbr47t4let.apps.googleusercontent.com',
  );
}
