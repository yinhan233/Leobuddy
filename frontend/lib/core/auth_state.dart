import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'api_client.dart';

class AuthSession {
  const AuthSession.demo()
      : token = null,
        profile = const {
          'username': '狮山探索者',
          'is_demo': true,
        },
        courseSyncError = null;

  AuthSession.campus(Json response)
      : token = response['access_token'] as String,
        profile = response['user'] as Json,
        courseSyncError = response['sync_error'] as String? {
    if (token!.isEmpty || profile['is_demo'] != false) {
      throw const ApiException('此次认证未返回有效的校园账号，请重试。');
    }
  }

  final String? token;
  final Json profile;
  final String? courseSyncError;

  bool get isDemo => token == null;
}

final authSessionProvider = StateProvider<AuthSession?>((ref) => null);

final accountApiProvider = Provider<ApiClient?>((ref) {
  final token = ref.watch(authSessionProvider)?.token;
  if (token == null) return null;
  final api = ApiClient(
    ref.watch(httpClientProvider)(),
    ref.watch(apiBaseUrlProvider),
    token: token,
  );
  ref.onDispose(api.close);
  return api;
});
