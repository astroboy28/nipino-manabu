// lib/services/social_api_service.dart
// ─── API calls for duels, challenges, referrals, invitations ─────────────────
import 'api_client.dart';
import '../models/social_models.dart';
import '../models/models.dart';

class SocialApiService {
  // ════════════════════════════════════════════════════════════════════════
  // DUEL
  // ════════════════════════════════════════════════════════════════════════

  static Future<ApiResponse<Map<String,dynamic>>> createDuel({
    required String level,
    required String category,
    required int    coinBet,
    required int    maxPlayers,
    required bool   timedMode,
    required int    secondsPerQ,
    int questionCount = 10,
  }) =>
      ApiClient.send<Map<String,dynamic>>(
        () => ApiClient.post('/duel/create', {
          'level': level, 'category': category, 'coin_bet': coinBet,
          'max_players': maxPlayers, 'timed_mode': timedMode,
          'seconds_per_q': secondsPerQ, 'question_count': questionCount,
        }),
        okStatus: 201,
        onData: (b) => b,
      );

  static Future<ApiResponse<void>> inviteUserToDuel({
    required int roomId, required int inviteeId, String message = '',
  }) =>
      ApiClient.sendFlagged<void>(() => ApiClient.post('/duel/invite',
          {'room_id': roomId, 'invitee_id': inviteeId, 'message': message}));

  static Future<ApiResponse<Map<String,dynamic>>> joinDuel(String roomUuid) =>
      ApiClient.send<Map<String,dynamic>>(
        () => ApiClient.post('/duel/join', {'room_uuid': roomUuid}),
        onData: (b) => b,
      );

  static Future<ApiResponse<Map<String,dynamic>>> markReady(int roomId) =>
      ApiClient.sendFlagged<Map<String,dynamic>>(
        () => ApiClient.post('/duel/ready', {'room_id': roomId}),
        onData: (b) => b,
      );

  static Future<ApiResponse<Map<String,dynamic>>> submitDuelAnswer({
    required int roomId, required int questionOrder,
    int? chosenIndex, required int answerMs,
  }) =>
      ApiClient.sendFlagged<Map<String,dynamic>>(
        () => ApiClient.post('/duel/answer', {
          'room_id': roomId, 'question_order': questionOrder,
          'chosen_index': chosenIndex, 'answer_ms': answerMs,
        }),
        onData: (b) => b,
      );

  static Future<ApiResponse<DuelRoomState>> getDuelRoom(String uuid) =>
      ApiClient.send<DuelRoomState>(
        () => ApiClient.get('/duel/room?uuid=$uuid'),
        onData: DuelRoomState.fromJson,
      );

  static Future<ApiResponse<List<OpenDuelRoom>>> listOpenDuels() =>
      ApiClient.send<List<OpenDuelRoom>>(
        () => ApiClient.get('/duel/list'),
        onData: (b) => ApiClient.parseList(b['rooms'], OpenDuelRoom.fromJson),
      );

  static Future<void> forfeitDuel(int roomId) async {
    try { await ApiClient.post('/duel/forfeit', {'room_id': roomId}); } catch (_) {}
  }

  // ════════════════════════════════════════════════════════════════════════
  // CHALLENGE
  // ════════════════════════════════════════════════════════════════════════

  static Future<ApiResponse<ChallengeEvent?>> getFeaturedChallenge() =>
      ApiClient.send<ChallengeEvent?>(
        () => ApiClient.get('/challenge/featured'),
        onData: (b) =>
            b['event'] == null ? null : ChallengeEvent.fromJson(b['event']),
      );

  static Future<ApiResponse<List<ChallengeEvent>>> listChallenges(String status) =>
      ApiClient.send<List<ChallengeEvent>>(
        () => ApiClient.get('/challenge/list?status=$status'),
        onData: (b) => ApiClient.parseList(b['events'], ChallengeEvent.fromJson),
      );

  static Future<ApiResponse<ChallengeEvent>> getChallenge(int eventId) =>
      ApiClient.send<ChallengeEvent>(
        () => ApiClient.get('/challenge/get?event_id=$eventId'),
        onData: (b) => ChallengeEvent.fromJson(b['event']),
      );

  static Future<ApiResponse<void>> joinChallenge(int eventId) =>
      ApiClient.sendFlagged<void>(
          () => ApiClient.post('/challenge/join', {'event_id': eventId}));

  static Future<ApiResponse<void>> submitChallengeResult({
    required int eventId, required List<Map<String, dynamic>> answers,
    required int timeTakenMs,
  }) =>
      ApiClient.sendFlagged<void>(() => ApiClient.post('/challenge/submit-result', {
            'event_id': eventId, 'answers': answers, 'time_taken_ms': timeTakenMs,
          }));

  static Future<ApiResponse<List<ChallengeEntry>>> challengeLeaderboard(int eventId) =>
      ApiClient.send<List<ChallengeEntry>>(
        () => ApiClient.get('/challenge/leaderboard?event_id=$eventId'),
        onData: (b) => ApiClient.parseList(b['entries'], ChallengeEntry.fromJson),
      );

  // Admin-only challenge management (see AdminScreen).
  static Future<ApiResponse<void>> createChallenge(Map<String,dynamic> event) =>
      ApiClient.send<void>(
          () => ApiClient.post('/challenge/create', event), okStatus: 201);

  static Future<ApiResponse<void>> finalizeChallenge(int eventId) =>
      ApiClient.sendFlagged<void>(
          () => ApiClient.post('/challenge/finalize', {'event_id': eventId}));

  // ════════════════════════════════════════════════════════════════════════
  // INVITATIONS
  // ════════════════════════════════════════════════════════════════════════

  static Future<ApiResponse<List<Invitation>>> getInvitations() =>
      ApiClient.send<List<Invitation>>(
        () => ApiClient.get('/duel/invitations'),
        onData: (b) => ApiClient.parseList(b['invitations'], Invitation.fromJson),
      );

  static Future<ApiResponse<Map<String,dynamic>>> respondInvitation({
    required String invUuid, required String action,
  }) =>
      ApiClient.sendFlagged<Map<String,dynamic>>(
        () => ApiClient.post('/duel/respond-invite',
            {'invitation_uuid': invUuid, 'action': action}),
        onData: (b) => b,
      );

  // ════════════════════════════════════════════════════════════════════════
  // REFERRAL
  // ════════════════════════════════════════════════════════════════════════

  static Future<ApiResponse<Map<String,dynamic>>> getMyReferralLink() =>
      ApiClient.send<Map<String,dynamic>>(
        () => ApiClient.get('/referral/my-link'),
        onData: (b) => b,
      );

  static Future<ApiResponse<Map<String,dynamic>>> claimReferral(String code) =>
      ApiClient.sendFlagged<Map<String,dynamic>>(
        () => ApiClient.post('/referral/claim', {'referral_code': code}),
        onData: (b) => b,
      );

  // ════════════════════════════════════════════════════════════════════════
  // QUIZ PREFERENCES (timer settings)
  // ════════════════════════════════════════════════════════════════════════

  static Future<ApiResponse<void>> updateQuizPreferences({
    required bool timedMode, required int secondsPerQ,
  }) =>
      ApiClient.sendFlagged<void>(() => ApiClient.put('/user/profile', {
            'quiz_timed_mode': timedMode,
            'quiz_seconds_per_q': secondsPerQ,
          }));
}
