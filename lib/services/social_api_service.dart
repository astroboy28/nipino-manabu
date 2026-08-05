// lib/services/social_api_service.dart
// ─── API calls for duels, challenges, referrals, invitations ─────────────────
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'api_error.dart';
import 'api_service.dart';
import '../models/social_models.dart';
import '../models/models.dart';

class SocialApiService {
  static const _base = 'https://api.nipino-manabu.com/v1';

  static Future<Map<String,String>> _h() async {
    final t = await ApiService.getToken();
    return {
      'Content-Type': 'application/json',
      'Accept': 'application/json',
      if (t != null) 'Authorization': 'Bearer $t',
    };
  }

  static Future<http.Response> _post(String p, Map<String, dynamic> b) async =>
      http.post(Uri.parse('$_base$p'), headers: await _h(), body: jsonEncode(b));

  static Future<http.Response> _get(String p) async =>
      http.get(Uri.parse('$_base$p'), headers: await _h());

  // For endpoints whose body is a `{success: bool}` acknowledgement: keeps the
  // server's message (or the status code) instead of a null `error` the UI has
  // nothing to show for.
  static ApiResponse<T> _ack<T>(Map<String,dynamic> b, http.Response res, {T? data}) {
    final ok = b['success'] == true;
    return ApiResponse(success: ok, data: data,
        error: ok ? null : httpErrorMessage(b, res.statusCode),
        statusCode: res.statusCode);
  }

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
  }) async {
    try {
      final res  = await _post('/duel/create', {
        'level': level, 'category': category, 'coin_bet': coinBet,
        'max_players': maxPlayers, 'timed_mode': timedMode,
        'seconds_per_q': secondsPerQ, 'question_count': questionCount,
      });
      final b = decodeJsonBody('social:duel/create', res);
      if (res.statusCode == 201) return ApiResponse(success: true, data: b, statusCode: 201);
      return ApiResponse(success: false, error: httpErrorMessage(b, res.statusCode), statusCode: res.statusCode);
    } catch (e, s) { return apiFailure('social:duel/create', e, s); }
  }

  static Future<ApiResponse<void>> inviteUserToDuel({
    required int roomId, required int inviteeId, String message = '',
  }) async {
    try {
      final res = await _post('/duel/invite',
          {'room_id': roomId, 'invitee_id': inviteeId, 'message': message});
      final b = decodeJsonBody('social:duel/invite', res);
      return _ack<void>(b, res);
    } catch (e, s) { return apiFailure('social:duel/invite', e, s); }
  }

  static Future<ApiResponse<Map<String,dynamic>>> joinDuel(String roomUuid) async {
    try {
      final res = await _post('/duel/join', {'room_uuid': roomUuid});
      final b = decodeJsonBody('social:duel/join', res);
      if (res.statusCode == 200) return ApiResponse(success: true, data: b, statusCode: 200);
      return ApiResponse(success: false, error: httpErrorMessage(b, res.statusCode), statusCode: res.statusCode);
    } catch (e, s) { return apiFailure('social:duel/join', e, s); }
  }

  static Future<ApiResponse<Map<String,dynamic>>> markReady(int roomId) async {
    try {
      final res = await _post('/duel/ready', {'room_id': roomId});
      final b = decodeJsonBody('social:duel/ready', res);
      return _ack(b, res, data: b);
    } catch (e, s) { return apiFailure('social:duel/ready', e, s); }
  }

  static Future<ApiResponse<Map<String,dynamic>>> submitDuelAnswer({
    required int roomId, required int questionOrder,
    int? chosenIndex, required int answerMs,
  }) async {
    try {
      final res = await _post('/duel/answer', {
        'room_id': roomId, 'question_order': questionOrder,
        'chosen_index': chosenIndex, 'answer_ms': answerMs,
      });
      final b = decodeJsonBody('social:duel/answer', res);
      return _ack(b, res, data: b);
    } catch (e, s) { return apiFailure('social:duel/answer', e, s); }
  }

  static Future<ApiResponse<DuelRoomState>> getDuelRoom(String uuid) async {
    try {
      final res = await _get('/duel/room?uuid=$uuid');
      final b   = decodeJsonBody('social:duel/room', res);
      if (res.statusCode == 200)
        return ApiResponse(success: true,
            data: DuelRoomState.fromJson(b), statusCode: 200);
      return ApiResponse(success: false, error: httpErrorMessage(b, res.statusCode), statusCode: res.statusCode);
    } catch (e, s) { return apiFailure('social:duel/room', e, s); }
  }

  static Future<ApiResponse<List<OpenDuelRoom>>> listOpenDuels() async {
    try {
      final res = await _get('/duel/list');
      final b   = decodeJsonBody('social:duel/list', res);
      if (res.statusCode == 200) {
        return ApiResponse(success: true,
            data: (b['rooms'] as List).map((e) => OpenDuelRoom.fromJson(e)).toList(),
            statusCode: 200);
      }
      return ApiResponse(success: false, error: httpErrorMessage(b, res.statusCode), statusCode: res.statusCode);
    } catch (e, s) { return apiFailure('social:duel/list', e, s); }
  }

  // Returns whether the server accepted the forfeit. Callers use this to end a
  // duel (refunding or settling the coin bet); when it silently failed the room
  // stayed active with both players' coins locked and nothing told the user.
  static Future<bool> forfeitDuel(int roomId) async {
    try {
      final res = await _post('/duel/forfeit', {'room_id': roomId});
      final b = decodeJsonBody('social:duel/forfeit', res);
      if (b['success'] == true) return true;
      reportApiError('social:duel/forfeit',
          StateError('forfeit rejected: ${httpErrorMessage(b, res.statusCode)}'),
          StackTrace.current);
      return false;
    } catch (e, s) {
      reportApiError('social:duel/forfeit', e, s);
      return false;
    }
  }

  // ════════════════════════════════════════════════════════════════════════
  // CHALLENGE
  // ════════════════════════════════════════════════════════════════════════

  static Future<ApiResponse<ChallengeEvent?>> getFeaturedChallenge() async {
    try {
      final res = await _get('/challenge/featured');
      final b   = decodeJsonBody('social:challenge/featured', res);
      if (res.statusCode == 200 && b['event'] != null) {
        return ApiResponse(success: true,
            data: ChallengeEvent.fromJson(b['event']), statusCode: 200);
      }
      return ApiResponse(success: true, data: null, statusCode: 200);
    } catch (e, s) { return apiFailure('social:challenge/featured', e, s); }
  }

  static Future<ApiResponse<List<ChallengeEvent>>> listChallenges(String status) async {
    try {
      final res = await _get('/challenge/list?status=$status');
      final b   = decodeJsonBody('social:challenge/list', res);
      if (res.statusCode == 200) {
        return ApiResponse(success: true,
            data: (b['events'] as List).map((e) => ChallengeEvent.fromJson(e)).toList(),
            statusCode: 200);
      }
      return ApiResponse(success: false, error: httpErrorMessage(b, res.statusCode), statusCode: res.statusCode);
    } catch (e, s) { return apiFailure('social:challenge/list', e, s); }
  }

  static Future<ApiResponse<ChallengeEvent>> getChallenge(int eventId) async {
    try {
      final res = await _get('/challenge/get?event_id=$eventId');
      final b   = decodeJsonBody('social:challenge/get', res);
      if (res.statusCode == 200)
        return ApiResponse(success: true,
            data: ChallengeEvent.fromJson(b['event']), statusCode: 200);
      return ApiResponse(success: false, error: httpErrorMessage(b, res.statusCode), statusCode: res.statusCode);
    } catch (e, s) { return apiFailure('social:challenge/get', e, s); }
  }

  static Future<ApiResponse<void>> joinChallenge(int eventId) async {
    try {
      final res = await _post('/challenge/join', {'event_id': eventId});
      final b   = decodeJsonBody('social:challenge/join', res);
      return _ack<void>(b, res);
    } catch (e, s) { return apiFailure('social:challenge/join', e, s); }
  }

  static Future<ApiResponse<void>> submitChallengeResult({
    required int eventId, required List<Map<String, dynamic>> answers,
    required int timeTakenMs,
  }) async {
    try {
      final res = await _post('/challenge/submit-result', {
        'event_id': eventId, 'answers': answers, 'time_taken_ms': timeTakenMs,
      });
      final b = decodeJsonBody('social:challenge/submit-result', res);
      return _ack<void>(b, res);
    } catch (e, s) { return apiFailure('social:challenge/submit-result', e, s); }
  }

  static Future<ApiResponse<List<ChallengeEntry>>> challengeLeaderboard(int eventId) async {
    try {
      final res = await _get('/challenge/leaderboard?event_id=$eventId');
      final b   = decodeJsonBody('social:challenge/leaderboard', res);
      if (res.statusCode == 200) {
        return ApiResponse(success: true,
            data: (b['entries'] as List).map((e) => ChallengeEntry.fromJson(e)).toList(),
            statusCode: 200);
      }
      return ApiResponse(success: false, error: httpErrorMessage(b, res.statusCode), statusCode: res.statusCode);
    } catch (e, s) { return apiFailure('social:challenge/leaderboard', e, s); }
  }

  // ════════════════════════════════════════════════════════════════════════
  // INVITATIONS
  // ════════════════════════════════════════════════════════════════════════

  static Future<ApiResponse<List<Invitation>>> getInvitations() async {
    try {
      final res = await _get('/duel/invitations');
      final b   = decodeJsonBody('social:duel/invitations', res);
      if (res.statusCode == 200) {
        return ApiResponse(success: true,
            data: (b['invitations'] as List).map((e) => Invitation.fromJson(e)).toList(),
            statusCode: 200);
      }
      return ApiResponse(success: false, error: httpErrorMessage(b, res.statusCode), statusCode: res.statusCode);
    } catch (e, s) { return apiFailure('social:duel/invitations', e, s); }
  }

  static Future<ApiResponse<Map<String,dynamic>>> respondInvitation({
    required String invUuid, required String action,
  }) async {
    try {
      final res = await _post('/duel/respond-invite',
          {'invitation_uuid': invUuid, 'action': action});
      final b = decodeJsonBody('social:duel/respond-invite', res);
      return _ack(b, res, data: b);
    } catch (e, s) { return apiFailure('social:duel/respond-invite', e, s); }
  }

  // ════════════════════════════════════════════════════════════════════════
  // REFERRAL
  // ════════════════════════════════════════════════════════════════════════

  static Future<ApiResponse<Map<String,dynamic>>> getMyReferralLink() async {
    try {
      final res = await _get('/referral/my-link');
      final b   = decodeJsonBody('social:referral/my-link', res);
      if (res.statusCode == 200) return ApiResponse(success: true, data: b, statusCode: 200);
      return ApiResponse(success: false, error: httpErrorMessage(b, res.statusCode), statusCode: res.statusCode);
    } catch (e, s) { return apiFailure('social:referral/my-link', e, s); }
  }

  static Future<ApiResponse<Map<String,dynamic>>> claimReferral(String code) async {
    try {
      final res = await _post('/referral/claim', {'referral_code': code});
      final b   = decodeJsonBody('social:referral/claim', res);
      return _ack(b, res, data: b);
    } catch (e, s) { return apiFailure('social:referral/claim', e, s); }
  }

  // ════════════════════════════════════════════════════════════════════════
  // QUIZ PREFERENCES (timer settings)
  // ════════════════════════════════════════════════════════════════════════

  static Future<ApiResponse<void>> updateQuizPreferences({
    required bool timedMode, required int secondsPerQ,
  }) async {
    try {
      final res = await http.put(
        Uri.parse('$_base/user/profile'),
        headers: await _h(),
        body: jsonEncode({
          'quiz_timed_mode': timedMode,
          'quiz_seconds_per_q': secondsPerQ,
        }),
      );
      final b = decodeJsonBody('social:user/profile', res);
      return _ack<void>(b, res);
    } catch (e, s) { return apiFailure('social:user/profile', e, s); }
  }
}
