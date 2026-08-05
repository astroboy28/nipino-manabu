// lib/services/api_service.dart — FINAL: adds account deletion + GDPR export
// (appended methods only — full file replaces previous version)
// NOTE: This is the complete file. Replace lib/services/api_service.dart entirely.
import 'dart:convert';
import 'package:flutter/foundation.dart' show VoidCallback;
import 'package:http/http.dart' as http;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../models/models.dart';
import '../models/social_models.dart';
import 'api_error.dart';

class ApiService {
  static const _base = 'https://api.nipino-manabu.com/v1';
  static const _storage = FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
    iOptions: IOSOptions(accessibility: KeychainAccessibility.first_unlock),
  );
  static const _tokenKey   = 'jwt_access_token';
  static const _refreshKey = 'jwt_refresh_token';
  static const _pendingReferralKey = 'pending_referral_code';

  // A referral deep link (nipinomanabu://invite/{code}) is usually tapped by
  // someone who doesn't have an account yet, so claiming it right away 401s
  // (referral/claim requires auth) and the code was previously just dropped
  // on the floor — the entire "install via my link" flow could never work
  // for its actual target audience. Persist it and retry after the user
  // finishes registering/logging in (see AuthProvider).
  static Future<void> savePendingReferralCode(String code) =>
      _storage.write(key: _pendingReferralKey, value: code);
  static Future<String?> getPendingReferralCode() =>
      _storage.read(key: _pendingReferralKey);
  static Future<void> clearPendingReferralCode() =>
      _storage.delete(key: _pendingReferralKey);

  // Set once at app startup (see main.dart) so a hard-401 (refresh token
  // also expired/invalid) can route back to the login screen instead of
  // leaving every screen stuck on a generic "failed to load" forever, since
  // subsequent requests keep going out unauthenticated after tokens clear.
  static VoidCallback? onSessionExpired;
  static bool _sessionExpiredFired = false;

  static Future<String?> getToken()   => _storage.read(key: _tokenKey);
  static Future<String?> getRefresh() => _storage.read(key: _refreshKey);
  static Future<void> saveTokens(String a, String r) async {
    await _storage.write(key: _tokenKey,   value: a);
    await _storage.write(key: _refreshKey, value: r);
    _sessionExpiredFired = false; // fresh session — ready to fire again later
  }
  static Future<void> clearTokens() async => _storage.deleteAll();

  static void _notifySessionExpired() {
    if (_sessionExpiredFired) return; // avoid re-firing for every concurrent 401
    _sessionExpiredFired = true;
    onSessionExpired?.call();
  }

  static Future<Map<String,String>> _h({bool auth=true}) async {
    final h = {'Content-Type':'application/json','Accept':'application/json','X-App-Version':'1.0.0'};
    if (auth) { final t = await getToken(); if (t!=null) h['Authorization']='Bearer $t'; }
    return h;
  }
  // Only a definitive answer from the server ("this refresh token is no
  // good") may destroy the session. A dropped connection or an unparseable
  // body used to land in the same silent `catch(_){}` and log the user out,
  // wiping a still-valid refresh token because their train went into a
  // tunnel mid-request.
  static Future<bool> _refresh() async {
    final r = await getRefresh();
    if (r==null) { _notifySessionExpired(); return false; }
    final http.Response res;
    try {
      res = await http.post(Uri.parse('$_base/auth/refresh'),
          headers: {'Content-Type':'application/json'}, body: jsonEncode({'refresh_token':r}));
    } catch (e, s) {
      reportApiError('auth/refresh', e, s);
      return false; // keep tokens: retry on the next request
    }
    final b = decodeJsonBody('auth/refresh', res);
    if (res.statusCode==200) {
      final access = b['access_token'], refresh = b['refresh_token'];
      if (access is String && refresh is String) {
        await saveTokens(access, refresh);
        return true;
      }
      reportApiError('auth/refresh',
          StateError('200 without access/refresh token'), StackTrace.current);
      return false;
    }
    if (res.statusCode >= 500) {
      reportApiError('auth/refresh',
          StateError('refresh failed with ${res.statusCode}'), StackTrace.current);
      return false; // server-side problem — not a rejected token
    }
    await clearTokens();
    _notifySessionExpired();
    return false;
  }
  static Future<http.Response> _get(String p) async {
    var r=await http.get(Uri.parse('$_base$p'),headers:await _h());
    if(r.statusCode==401&&await _refresh()) r=await http.get(Uri.parse('$_base$p'),headers:await _h());
    return r;
  }
  static Future<http.Response> _post(String p,Map<String,dynamic> b,{bool auth=true}) async {
    var r=await http.post(Uri.parse('$_base$p'),headers:await _h(auth:auth),body:jsonEncode(b));
    if(r.statusCode==401&&auth&&await _refresh()) r=await http.post(Uri.parse('$_base$p'),headers:await _h(),body:jsonEncode(b));
    return r;
  }
  static Future<http.Response> _put(String p,Map<String,dynamic> b) async {
    var r=await http.put(Uri.parse('$_base$p'),headers:await _h(),body:jsonEncode(b));
    if(r.statusCode==401&&await _refresh()) r=await http.put(Uri.parse('$_base$p'),headers:await _h(),body:jsonEncode(b));
    return r;
  }
  static Future<http.Response> _delete(String p,{Map<String,dynamic>? b}) async {
    var r=await http.delete(Uri.parse('$_base$p'),headers:await _h(),body:b!=null?jsonEncode(b):null);
    if(r.statusCode==401&&await _refresh()) r=await http.delete(Uri.parse('$_base$p'),headers:await _h(),body:b!=null?jsonEncode(b):null);
    return r;
  }

  static ApiResponse<T> _err<T>(Object e, StackTrace s, String context) =>
      apiFailure<T>('api:$context', e, s);

  // Failure response for a non-2xx status: surfaces the server's own message
  // when there is one and the status code when there isn't, instead of a null
  // `error` that leaves the UI with nothing to show.
  static ApiResponse<T> _fail<T>(Map<String,dynamic> b, http.Response res) =>
      ApiResponse(success:false,
          error:httpErrorMessage(b,res.statusCode), statusCode:res.statusCode);

  // For endpoints whose body is a `{success: bool}` acknowledgement.
  static ApiResponse<T> _ack<T>(Map<String,dynamic> b, http.Response res, {T? data}) {
    final ok = b['success'] == true;
    return ApiResponse(success:ok, data:data,
        error:ok ? null : httpErrorMessage(b,res.statusCode),
        statusCode:res.statusCode);
  }

  // AUTH
  static Future<ApiResponse<User>> register({required String username,required String email,required String password}) async {
    try { final res=await _post('/auth/register',{'username':username,'email':email,'password':password},auth:false);
      final b=decodeJsonBody('auth/register',res);
      if(res.statusCode==201){ await saveTokens(b['access_token'],b['refresh_token']); return ApiResponse(success:true,data:User.fromJson(b['user']),statusCode:201); }
      return _fail(b,res); } catch(e,s){return _err(e,s,'auth/register');}
  }
  static Future<ApiResponse<User>> login({required String email,required String password}) async {
    try { final res=await _post('/auth/login',{'email':email,'password':password},auth:false);
      final b=decodeJsonBody('auth/login',res);
      if(res.statusCode==200){ await saveTokens(b['access_token'],b['refresh_token']); return ApiResponse(success:true,data:User.fromJson(b['user']),statusCode:200); }
      return _fail(b,res); } catch(e,s){return _err(e,s,'auth/login');}
  }
  // The local session is cleared either way, but a server-side logout that
  // never happened leaves the refresh token valid until it expires — worth
  // knowing about rather than discarding.
  static Future<void> logout() async {
    try { await _post('/auth/logout',{}); }
    catch(e,s){ reportApiError('api:auth/logout', e, s); }
    await clearTokens();
  }
  static Future<ApiResponse<void>> forgotPassword(String email) async {
    try { final res=await _post('/auth/forgot-password',{'email':email},auth:false);
      return _ack<void>(decodeJsonBody('auth/forgot-password',res),res); } catch(e,s){return _err(e,s,'auth/forgot-password');}
  }
  static Future<ApiResponse<void>> resendVerification(String email) async {
    try { final res=await _post('/auth/resend-verification',{'email':email},auth:false);
      return _ack<void>(decodeJsonBody('auth/resend-verification',res),res); } catch(e,s){return _err(e,s,'auth/resend-verification');}
  }
  static Future<ApiResponse<void>> resetPassword({required String token,required String newPassword}) async {
    try { final res=await _post('/auth/reset-password',{'token':token,'password':newPassword},auth:false);
      return _ack<void>(decodeJsonBody('auth/reset-password',res),res); } catch(e,s){return _err(e,s,'auth/reset-password');}
  }

  // USER
  static Future<ApiResponse<User>> getProfile() async {
    try { final res=await _get('/user/profile'); final b=decodeJsonBody('user/profile',res);
      if(res.statusCode==200) return ApiResponse(success:true,data:User.fromJson(b['user']),statusCode:200);
      return _fail(b,res); } catch(e,s){return _err(e,s,'user/profile');}
  }
  static Future<ApiResponse<List<LevelProgress>>> getProgress() async {
    try { final res=await _get('/user/progress'); final b=decodeJsonBody('user/progress',res);
      if(res.statusCode==200) return ApiResponse(success:true,data:(b['progress'] as List).map((e)=>LevelProgress.fromJson(e)).toList(),statusCode:200);
      return _fail(b,res); } catch(e,s){return _err(e,s,'user/progress');}
  }
  // Returns whether the backend actually stored the token: a silent failure
  // here means push notifications stay broken (or keep arriving after the
  // user turned them off) with nothing in the UI saying so.
  static Future<bool> updateFcmToken(String token) async {
    try {
      final res = await _put('/user/profile',{'fcm_token':token});
      if (res.statusCode==200) return true;
      reportApiError('api:user/profile:fcm_token',
          StateError('HTTP ${res.statusCode}'), StackTrace.current);
      return false;
    } catch(e,s){ reportApiError('api:user/profile:fcm_token', e, s); return false; }
  }
  static Future<ApiResponse<Map<String,dynamic>>> claimDailyBonus() async {
    try { final res=await _post('/user/daily-bonus',{}); final b=decodeJsonBody('user/daily-bonus',res);
      if(res.statusCode==200) return ApiResponse(success:true,data:b,statusCode:200);
      return _fail(b,res); } catch(e,s){return _err(e,s,'user/daily-bonus');}
  }
  static Future<ApiResponse<List<UserSearchResult>>> searchUsers(String query) async {
    try { final res=await _get('/user/search?q=${Uri.encodeQueryComponent(query)}'); final b=decodeJsonBody('user/search',res);
      if(res.statusCode==200) return ApiResponse(success:true,data:(b['users'] as List).map((e)=>UserSearchResult.fromJson(e)).toList(),statusCode:200);
      return _fail(b,res); } catch(e,s){return _err(e,s,'user/search');}
  }
  static Future<ApiResponse<List<AppBadge>>> getBadges() async {
    try { final res=await _get('/user/badges'); final b=decodeJsonBody('user/badges',res);
      if(res.statusCode==200) return ApiResponse(success:true,data:(b['badges'] as List).map((e)=>AppBadge.fromJson(e)).toList(),statusCode:200);
      return _fail(b,res); } catch(e,s){return _err(e,s,'user/badges');}
  }

  // ACCOUNT DELETION
  static Future<ApiResponse<void>> requestAccountDeletion(String password) async {
    try { final res=await _post('/account/request-deletion',{'password':password});
      return _ack<void>(decodeJsonBody('account/request-deletion',res),res); } catch(e,s){return _err(e,s,'account/request-deletion');}
  }
  static Future<ApiResponse<void>> cancelAccountDeletion() async {
    try { final res=await _delete('/account/cancel-deletion');
      return _ack<void>(decodeJsonBody('account/cancel-deletion',res),res); } catch(e,s){return _err(e,s,'account/cancel-deletion');}
  }

  // GDPR EXPORT
  static Future<ApiResponse<Map<String,dynamic>>> exportData() async {
    try { final res=await _get('/account/export');
      final b=decodeJsonBody('account/export',res);
      if(res.statusCode==200) return ApiResponse(success:true,data:b,statusCode:200);
      return _fail(b,res); } catch(e,s){return _err(e,s,'account/export');}
  }

  // QUIZ
  static Future<ApiResponse<List<QuizQuestion>>> getQuestions({required String level,required String category,int count=10}) async {
    try { final res=await _get('/quiz/questions?level=$level&category=$category&count=${count.clamp(1,20)}'); final b=decodeJsonBody('quiz/questions',res);
      if(res.statusCode==200) return ApiResponse(success:true,data:(b['questions'] as List).map((e)=>QuizQuestion.fromJson(e)).toList(),statusCode:200);
      return _fail(b,res); } catch(e,s){return _err(e,s,'quiz/questions');}
  }
  static Future<ApiResponse<Map<String,dynamic>>> submitQuizResult({required String level,required String category,required List<Map<String,dynamic>> answers,required int timeTakenSeconds}) async {
    try { final res=await _post('/quiz/submit',{'level':level,'category':category,'answers':answers,'time_taken_seconds':timeTakenSeconds});
      final b=decodeJsonBody('quiz/submit',res);
      if(res.statusCode==200) return ApiResponse(success:true,data:b,statusCode:200);
      return _fail(b,res); } catch(e,s){return _err(e,s,'quiz/submit');}
  }

  // LEADERBOARD
  static Future<ApiResponse<List<LeaderboardEntry>>> getLeaderboard({String period='weekly',String? level,int currentUserId=0}) async {
    try { final q=level!=null?'/leaderboard/list?period=$period&level=$level':'/leaderboard/list?period=$period';
      final res=await _get(q); final b=decodeJsonBody('leaderboard/list',res);
      if(res.statusCode==200) return ApiResponse(success:true,data:(b['entries'] as List).map((e)=>LeaderboardEntry.fromJson(e,currentUserId)).toList(),statusCode:200);
      return _fail(b,res); } catch(e,s){return _err(e,s,'leaderboard/list');}
  }

  // IAP
  static Future<ApiResponse<Map<String,dynamic>>> validateIAPPurchase({required String productId,required String receiptData,required String platform}) async {
    try { final res=await _post('/store/validate-purchase',{'product_id':productId,'receipt_data':receiptData,'platform':platform});
      final b=decodeJsonBody('store/validate-purchase',res);
      if(res.statusCode==200) return ApiResponse(success:true,data:b,statusCode:200);
      return _fail(b,res); } catch(e,s){return _err(e,s,'store/validate-purchase');}
  }
  static Future<ApiResponse<Map<String,dynamic>>> getSubscriptionStatus() async {
    try { final res=await _get('/store/subscription-status');
      final b=decodeJsonBody('store/subscription-status',res);
      if(res.statusCode==200) return ApiResponse(success:true,data:b,statusCode:200);
      return _fail(b,res); } catch(e,s){return _err(e,s,'store/subscription-status');}
  }
  static Future<ApiResponse<void>> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    try {
      final res = await _post('/auth/change-password', {
        'current_password': currentPassword,
        'new_password': newPassword,
      });
      final b = decodeJsonBody('auth/change-password', res);
      if (res.statusCode == 200) return ApiResponse(success: true, statusCode: 200);
      return _fail(b, res);
    } catch (e, s) { return _err(e, s, 'auth/change-password'); }
  }
}
