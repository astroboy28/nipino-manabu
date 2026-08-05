// lib/services/api_service.dart
// ─── Core endpoints: auth, user, account, quiz, leaderboard, store ────────────
// HTTP plumbing (base URL, tokens, refresh-on-401, decoding) lives in ApiClient.
import 'api_client.dart';
import '../models/models.dart';
import '../models/social_models.dart';

class ApiService {
  // AUTH
  static Future<ApiResponse<User>> register({
    required String username,
    required String email,
    required String password,
  }) =>
      ApiClient.send<User>(
        () => ApiClient.post('/auth/register',
            {'username': username, 'email': email, 'password': password},
            auth: false),
        okStatus: 201,
        onData: (b) async {
          await ApiClient.saveTokens(b['access_token'], b['refresh_token']);
          return User.fromJson(b['user']);
        },
      );

  static Future<ApiResponse<User>> login({
    required String email,
    required String password,
  }) =>
      ApiClient.send<User>(
        () => ApiClient.post('/auth/login',
            {'email': email, 'password': password}, auth: false),
        onData: (b) async {
          await ApiClient.saveTokens(b['access_token'], b['refresh_token']);
          return User.fromJson(b['user']);
        },
      );

  static Future<void> logout() async {
    try { await ApiClient.post('/auth/logout', {}); } catch (_) {}
    await ApiClient.clearTokens();
  }

  static Future<ApiResponse<void>> forgotPassword(String email) =>
      ApiClient.sendFlagged<void>(() =>
          ApiClient.post('/auth/forgot-password', {'email': email}, auth: false));

  static Future<ApiResponse<void>> resendVerification(String email) =>
      ApiClient.sendFlagged<void>(() => ApiClient.post(
          '/auth/resend-verification', {'email': email}, auth: false));

  static Future<ApiResponse<void>> resetPassword({
    required String token,
    required String newPassword,
  }) =>
      ApiClient.sendFlagged<void>(() => ApiClient.post('/auth/reset-password',
          {'token': token, 'password': newPassword}, auth: false));

  static Future<ApiResponse<void>> changePassword({
    required String currentPassword,
    required String newPassword,
  }) =>
      ApiClient.send<void>(() => ApiClient.post('/auth/change-password', {
            'current_password': currentPassword,
            'new_password': newPassword,
          }));

  // USER
  static Future<ApiResponse<User>> getProfile() => ApiClient.send<User>(
        () => ApiClient.get('/user/profile'),
        onData: (b) => User.fromJson(b['user']),
      );

  static Future<ApiResponse<List<LevelProgress>>> getProgress() =>
      ApiClient.send<List<LevelProgress>>(
        () => ApiClient.get('/user/progress'),
        onData: (b) => ApiClient.parseList(b['progress'], LevelProgress.fromJson),
      );

  static Future<void> updateFcmToken(String token) async {
    try { await ApiClient.put('/user/profile', {'fcm_token': token}); } catch (_) {}
  }

  static Future<ApiResponse<Map<String,dynamic>>> claimDailyBonus() =>
      ApiClient.send<Map<String,dynamic>>(
        () => ApiClient.post('/user/daily-bonus', {}),
        onData: (b) => b,
      );

  static Future<ApiResponse<List<UserSearchResult>>> searchUsers(String query) =>
      ApiClient.send<List<UserSearchResult>>(
        () => ApiClient.get('/user/search?q=${Uri.encodeQueryComponent(query)}'),
        onData: (b) => ApiClient.parseList(b['users'], UserSearchResult.fromJson),
      );

  static Future<ApiResponse<List<AppBadge>>> getBadges() =>
      ApiClient.send<List<AppBadge>>(
        () => ApiClient.get('/user/badges'),
        onData: (b) => ApiClient.parseList(b['badges'], AppBadge.fromJson),
      );

  // ACCOUNT DELETION
  static Future<ApiResponse<void>> requestAccountDeletion(String password) =>
      ApiClient.sendFlagged<void>(
          () => ApiClient.post('/account/request-deletion', {'password': password}));

  static Future<ApiResponse<void>> cancelAccountDeletion() =>
      ApiClient.sendFlagged<void>(
          () => ApiClient.delete('/account/cancel-deletion'));

  // GDPR EXPORT — the whole body is the export document, not an envelope.
  static Future<ApiResponse<Map<String,dynamic>>> exportData() =>
      ApiClient.send<Map<String,dynamic>>(
        () => ApiClient.get('/account/export'),
        onData: (b) => b,
      );

  // QUIZ
  static Future<ApiResponse<List<QuizQuestion>>> getQuestions({
    required String level,
    required String category,
    int count = 10,
  }) =>
      ApiClient.send<List<QuizQuestion>>(
        () => ApiClient.get('/quiz/questions?level=$level&category=$category'
            '&count=${count.clamp(1, 20)}'),
        onData: (b) => ApiClient.parseList(b['questions'], QuizQuestion.fromJson),
      );

  static Future<ApiResponse<Map<String,dynamic>>> submitQuizResult({
    required String level,
    required String category,
    required List<Map<String,dynamic>> answers,
    required int timeTakenSeconds,
  }) =>
      ApiClient.send<Map<String,dynamic>>(
        () => ApiClient.post('/quiz/submit', {
          'level': level,
          'category': category,
          'answers': answers,
          'time_taken_seconds': timeTakenSeconds,
        }),
        onData: (b) => b,
      );

  // LEADERBOARD
  static Future<ApiResponse<List<LeaderboardEntry>>> getLeaderboard({
    String period = 'weekly',
    String? level,
    int currentUserId = 0,
  }) =>
      ApiClient.send<List<LeaderboardEntry>>(
        () => ApiClient.get('/leaderboard/list?period=$period'
            '${level != null ? '&level=$level' : ''}'),
        onData: (b) => (b['entries'] as List)
            .map((e) => LeaderboardEntry.fromJson(e, currentUserId))
            .toList(),
      );

  // IAP
  static Future<ApiResponse<Map<String,dynamic>>> validateIAPPurchase({
    required String productId,
    required String receiptData,
    required String platform,
  }) =>
      ApiClient.send<Map<String,dynamic>>(
        () => ApiClient.post('/store/validate-purchase', {
          'product_id': productId,
          'receipt_data': receiptData,
          'platform': platform,
        }),
        onData: (b) => b,
      );

  static Future<ApiResponse<Map<String,dynamic>>> getSubscriptionStatus() =>
      ApiClient.send<Map<String,dynamic>>(
        () => ApiClient.get('/store/subscription-status'),
        onData: (b) => b,
      );
}
