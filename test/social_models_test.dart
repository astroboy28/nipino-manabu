import 'package:flutter_test/flutter_test.dart';
import 'package:nipino_manabu/models/social_models.dart';

void main() {
  group('DuelRoom.fromJson', () {
    test('parses all fields from a fully-populated payload', () {
      final r = DuelRoom.fromJson({
        'id': 7, 'uuid': 'abc', 'host_username': 'led', 'level': 'N4',
        'category': 'grammar', 'coin_bet': 50, 'timed_mode': false,
        'seconds_per_q': 30, 'question_count': 20, 'max_players': 4,
        'status': 'active', 'prize_coins': 200,
        'expires_at': '2026-01-01T00:00:00Z',
        'started_at': '2026-01-01T00:05:00Z',
        'finished_at': '2026-01-01T00:15:00Z',
      });
      expect(r.id, 7);
      expect(r.uuid, 'abc');
      expect(r.hostUsername, 'led');
      expect(r.timedMode, isFalse);
      expect(r.secondsPerQ, 30);
      expect(r.questionCount, 20);
      expect(r.maxPlayers, 4);
      expect(r.prizeCoins, 200);
      expect(r.expiresAt, '2026-01-01T00:00:00Z');
      expect(r.startedAt, '2026-01-01T00:05:00Z');
      expect(r.finishedAt, '2026-01-01T00:15:00Z');
    });

    test('applies defaults for optional/absent fields', () {
      final r = DuelRoom.fromJson({
        'id': 1, 'uuid': 'u', 'level': 'N5', 'category': 'vocab',
        'coin_bet': 10, 'status': 'waiting',
      });
      expect(r.hostUsername, '');
      expect(r.timedMode, isTrue);
      expect(r.secondsPerQ, 15);
      expect(r.questionCount, 10);
      expect(r.maxPlayers, 2);
      expect(r.prizeCoins, 0);
      expect(r.expiresAt, isNull);
      expect(r.startedAt, isNull);
      expect(r.finishedAt, isNull);
    });
  });

  group('DuelParticipant.fromJson', () {
    test('parses populated payload', () {
      final p = DuelParticipant.fromJson({
        'user_id': 3, 'username': 'mika', 'status': 'ready',
        'score': 80, 'correct_count': 8, 'time_taken_ms': 12000,
        'coins_wagered': 50,
      });
      expect(p.userId, 3);
      expect(p.username, 'mika');
      expect(p.status, 'ready');
      expect(p.score, 80);
      expect(p.correctCount, 8);
      expect(p.timeTakenMs, 12000);
      expect(p.coinsWagered, 50);
    });

    test('defaults numeric fields to 0 when absent', () {
      final p = DuelParticipant.fromJson({
        'user_id': 3, 'username': 'mika', 'status': 'joined',
      });
      expect(p.score, 0);
      expect(p.correctCount, 0);
      expect(p.timeTakenMs, 0);
      expect(p.coinsWagered, 0);
    });
  });

  group('DuelRoomState.fromJson', () {
    test('parses nested room and participant list', () {
      final s = DuelRoomState.fromJson({
        'room': {
          'id': 1, 'uuid': 'u', 'level': 'N5', 'category': 'vocab',
          'coin_bet': 10, 'status': 'active',
        },
        'participants': [
          {'user_id': 1, 'username': 'a', 'status': 'ready'},
          {'user_id': 2, 'username': 'b', 'status': 'ready'},
        ],
        'questions': [
          {'id': 1},
          {'id': 2},
        ],
        'winner': {'user_id': 1, 'username': 'a'},
      });
      expect(s.room.uuid, 'u');
      expect(s.participants, hasLength(2));
      expect(s.participants.first.username, 'a');
      expect(s.questions, hasLength(2));
      expect(s.winner, isNotNull);
      expect(s.winner!['username'], 'a');
    });

    test('tolerates missing participants/questions/winner', () {
      final s = DuelRoomState.fromJson({
        'room': {
          'id': 1, 'uuid': 'u', 'level': 'N5', 'category': 'vocab',
          'coin_bet': 10, 'status': 'waiting',
        },
      });
      expect(s.participants, isEmpty);
      expect(s.questions, isEmpty);
      expect(s.winner, isNull);
    });
  });

  group('ChallengeEvent.fromJson', () {
    test('parses fields and derives userJoined/userCompleted', () {
      final e = ChallengeEvent.fromJson({
        'id': 1, 'uuid': 'ce', 'title': 'Weekly', 'description': 'desc',
        'level': 'N3', 'category': 'reading', 'prize_coins': 500,
        'prize_badge_emoji': '🏆', 'seconds_per_q': 25, 'question_count': 12,
        'status': 'active', 'featured': true,
        'starts_at': '2026-01-01T00:00:00Z', 'ends_at': '2026-01-02T00:00:00Z',
        'joined_count': 5, 'max_participants': 50,
        'winner_username': null,
        'user_joined': {'joined_at': 'x'}, 'user_completed': true,
      });
      expect(e.title, 'Weekly');
      expect(e.featured, isTrue);
      expect(e.prizeBadgeEmoji, '🏆');
      expect(e.joinedCount, 5);
      expect(e.userJoined, isTrue);
      expect(e.userCompleted, isTrue);
    });

    test('userJoined is false when user_joined is null; defaults applied', () {
      final e = ChallengeEvent.fromJson({
        'id': 1, 'title': 'X', 'level': 'N5', 'prize_coins': 0,
        'status': 'upcoming',
      });
      expect(e.uuid, '');
      expect(e.description, '');
      expect(e.category, '');
      expect(e.secondsPerQ, 20);
      expect(e.questionCount, 15);
      expect(e.featured, isFalse);
      expect(e.joinedCount, 0);
      expect(e.maxParticipants, 100);
      expect(e.userJoined, isFalse);
      expect(e.userCompleted, isFalse);
    });

    ChallengeEvent build(String start, String end) => ChallengeEvent.fromJson({
      'id': 1, 'title': 'X', 'level': 'N5', 'prize_coins': 0,
      'status': 'active', 'starts_at': start, 'ends_at': end,
    });

    test('isLive is true only inside the [starts_at, ends_at] window', () {
      final now = DateTime.now();
      final live = build(
        now.subtract(const Duration(hours: 1)).toIso8601String(),
        now.add(const Duration(hours: 1)).toIso8601String(),
      );
      expect(live.isLive, isTrue);
      expect(live.isUpcoming, isFalse);
    });

    test('isUpcoming is true before starts_at', () {
      final now = DateTime.now();
      final future = build(
        now.add(const Duration(hours: 1)).toIso8601String(),
        now.add(const Duration(hours: 2)).toIso8601String(),
      );
      expect(future.isUpcoming, isTrue);
      expect(future.isLive, isFalse);
    });

    test('isLive is false after ends_at', () {
      final now = DateTime.now();
      final past = build(
        now.subtract(const Duration(hours: 2)).toIso8601String(),
        now.subtract(const Duration(hours: 1)).toIso8601String(),
      );
      expect(past.isLive, isFalse);
      expect(past.isUpcoming, isFalse);
    });

    test('isLive/isUpcoming are false for unparseable timestamps', () {
      final bad = build('', '');
      expect(bad.isLive, isFalse);
      expect(bad.isUpcoming, isFalse);
    });
  });

  group('Invitation.fromJson', () {
    test('parses populated payload', () {
      final i = Invitation.fromJson({
        'id': 9, 'uuid': 'inv', 'type': 'duel', 'from_username': 'led',
        'reference_id': 42, 'status': 'pending', 'message': 'join me',
        'expires_at': '2026-01-01T00:00:00Z',
        'details': {'level': 'N5'},
      });
      expect(i.type, 'duel');
      expect(i.fromUsername, 'led');
      expect(i.referenceId, 42);
      expect(i.message, 'join me');
      expect(i.details, isNotNull);
      expect(i.details!['level'], 'N5');
    });

    test('defaults expires_at to empty and allows null optionals', () {
      final i = Invitation.fromJson({
        'id': 9, 'uuid': 'inv', 'type': 'challenge',
        'reference_id': 1, 'status': 'pending',
      });
      expect(i.fromUsername, isNull);
      expect(i.message, isNull);
      expect(i.details, isNull);
      expect(i.expiresAt, '');
    });
  });

  group('ChallengeEntry.fromJson', () {
    test('maps rank_pos to rank and derives isCurrentUser', () {
      final e = ChallengeEntry.fromJson({
        'rank_pos': 2, 'user_id': 5, 'username': 'led', 'score': 90,
        'correct_count': 9, 'time_taken_ms': 8000, 'coins_awarded': 100,
        'is_current_user': true,
      });
      expect(e.rank, 2);
      expect(e.score, 90);
      expect(e.coinsAwarded, 100);
      expect(e.isCurrentUser, isTrue);
    });

    test('rank is null when rank_pos absent; numeric defaults applied', () {
      final e = ChallengeEntry.fromJson({
        'user_id': 5, 'username': 'led',
      });
      expect(e.rank, isNull);
      expect(e.score, 0);
      expect(e.correctCount, 0);
      expect(e.timeTakenMs, 0);
      expect(e.coinsAwarded, 0);
      expect(e.isCurrentUser, isFalse);
    });
  });

  group('UserSearchResult.fromJson', () {
    test('parses id/username and nullable avatar', () {
      final u = UserSearchResult.fromJson({
        'id': 1, 'username': 'led', 'avatar_url': 'http://x/a.png',
      });
      expect(u.id, 1);
      expect(u.username, 'led');
      expect(u.avatarUrl, 'http://x/a.png');
    });

    test('avatarUrl is null when absent', () {
      final u = UserSearchResult.fromJson({'id': 1, 'username': 'led'});
      expect(u.avatarUrl, isNull);
    });
  });

  group('OpenDuelRoom.fromJson', () {
    test('parses populated payload', () {
      final r = OpenDuelRoom.fromJson({
        'uuid': 'u', 'level': 'N2', 'category': 'kanji', 'coin_bet': 25,
        'timed_mode': false, 'seconds_per_q': 20, 'max_players': 4,
        'joined': 3, 'host': 'led', 'expires_at': '2026-01-01T00:00:00Z',
      });
      expect(r.uuid, 'u');
      expect(r.timedMode, isFalse);
      expect(r.secondsPerQ, 20);
      expect(r.maxPlayers, 4);
      expect(r.joined, 3);
      expect(r.host, 'led');
    });

    test('applies defaults for absent optional fields', () {
      final r = OpenDuelRoom.fromJson({
        'uuid': 'u', 'level': 'N5', 'category': 'vocab', 'coin_bet': 10,
      });
      expect(r.timedMode, isTrue);
      expect(r.secondsPerQ, 15);
      expect(r.maxPlayers, 2);
      expect(r.joined, 1);
      expect(r.host, '');
      expect(r.expiresAt, '');
    });
  });
}
