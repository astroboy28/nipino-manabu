import 'package:flutter_test/flutter_test.dart';
import 'package:nipino_manabu/models/models.dart';

void main() {
  group('User.fromJson', () {
    test('parses is_admin and is_verified from /user/profile-shaped JSON', () {
      // Regression: GET /user/profile previously omitted both fields, so
      // every app restart (checkAuth) silently showed a verified user as
      // unverified and could never surface an admin-only menu entry.
      final u = User.fromJson({
        'id': 1, 'username': 'a', 'email': 'a@example.com',
        'coins': 250, 'streak_days': 0, 'current_level': 'N5',
        'total_score': 0, 'is_verified': true, 'is_admin': true,
        'created_at': '2026-01-01',
      });
      expect(u.isVerified, isTrue);
      expect(u.isAdmin, isTrue);
    });

    test('defaults is_admin/is_verified to false when absent', () {
      final u = User.fromJson({
        'id': 1, 'username': 'a', 'email': 'a@example.com',
      });
      expect(u.isVerified, isFalse);
      expect(u.isAdmin, isFalse);
      expect(u.coins, 0);
      expect(u.currentLevel, 'N5');
    });
  });

  group('QuizQuestion.fromJson', () {
    test('hasImage/hasAudio are false for null or empty URLs', () {
      final q = QuizQuestion.fromJson({
        'id': 1, 'level': 'N5', 'category': 'vocab',
        'question_text': 'x', 'options': ['a', 'b'], 'correct_index': 0,
        'image_url': '', 'audio_url': null,
      });
      expect(q.hasImage, isFalse);
      expect(q.hasAudio, isFalse);
    });

    test('isListening reflects question_type', () {
      final q = QuizQuestion.fromJson({
        'id': 1, 'level': 'N5', 'category': 'listening',
        'question_text': 'x', 'question_type': 'listening',
        'options': ['a', 'b'], 'correct_index': 0,
      });
      expect(q.isListening, isTrue);
      expect(q.isImageBased, isFalse);
    });
  });

  group('QuizSession', () {
    test('scorePercent is 0 for an empty question set (no divide-by-zero)', () {
      final s = QuizSession(questions: const []);
      expect(s.scorePercent, 0);
      expect(s.level, '');
    });

    test('scorePercent reflects correctCount over question count', () {
      final s = QuizSession(questions: [
        QuizQuestion.fromJson({
          'id': 1, 'level': 'N5', 'category': 'vocab',
          'question_text': 'x', 'options': ['a', 'b'], 'correct_index': 0,
        }),
        QuizQuestion.fromJson({
          'id': 2, 'level': 'N5', 'category': 'vocab',
          'question_text': 'y', 'options': ['a', 'b'], 'correct_index': 0,
        }),
      ]);
      s.correctCount = 1;
      expect(s.scorePercent, 0.5);
    });
  });

  group('LevelProgress.fromJson', () {
    test('applies defaults for missing numeric fields', () {
      final p = LevelProgress.fromJson({'level': 'N5'});
      expect(p.percent, 0.0);
      expect(p.completedTopics, 0);
      expect(p.totalTopics, 6);
      expect(p.examUnlocked, isFalse);
    });

    test('parses populated payload and coerces percent to double', () {
      final p = LevelProgress.fromJson({
        'level': 'N4', 'percent': 42, 'completed_topics': 3,
        'total_topics': 8, 'exam_unlocked': true,
      });
      expect(p.level, 'N4');
      expect(p.percent, 42.0);
      expect(p.completedTopics, 3);
      expect(p.totalTopics, 8);
      expect(p.examUnlocked, isTrue);
    });
  });

  group('QuizQuestion image/audio flags', () {
    QuizQuestion build(Map<String, dynamic> extra) => QuizQuestion.fromJson({
      'id': 1, 'level': 'N5', 'category': 'vocab',
      'question_text': 'x', 'options': ['a', 'b'], 'correct_index': 0,
      ...extra,
    });

    test('hasImage/hasAudio are true for non-empty URLs', () {
      final q = build({
        'image_url': 'http://x/i.png', 'audio_url': 'http://x/a.mp3',
      });
      expect(q.hasImage, isTrue);
      expect(q.hasAudio, isTrue);
    });

    test('isImageBased covers both image_reading and image_meaning', () {
      expect(build({'question_type': 'image_reading'}).isImageBased, isTrue);
      expect(build({'question_type': 'image_meaning'}).isImageBased, isTrue);
      expect(build({'question_type': 'reading'}).isImageBased, isFalse);
    });

    test('applies defaults for question_type, point_value and options', () {
      final q = QuizQuestion.fromJson({
        'id': 1, 'level': 'N5', 'category': 'vocab', 'question_text': 'x',
      });
      expect(q.questionType, 'reading');
      expect(q.pointValue, 10);
      expect(q.options, isEmpty);
      expect(q.explanation, '');
      expect(q.memoryTip, isNull);
    });
  });

  group('QuizSession navigation getters', () {
    QuizQuestion q(int id, {String level = 'N5', String category = 'vocab'}) =>
        QuizQuestion.fromJson({
          'id': id, 'level': level, 'category': category,
          'question_text': 'q$id', 'options': ['a', 'b'], 'correct_index': 0,
        });

    test('exposes level/category from the first question', () {
      final s = QuizSession(questions: [q(1, level: 'N3', category: 'grammar')]);
      expect(s.level, 'N3');
      expect(s.category, 'grammar');
    });

    test('progress, isLast and isDone track currentIndex', () {
      final s = QuizSession(questions: [q(1), q(2)]);
      expect(s.currentIndex, 0);
      expect(s.current.id, 1);
      expect(s.isLast, isFalse);
      expect(s.isDone, isFalse);
      expect(s.progress, 0.5);

      s.currentIndex = 1;
      expect(s.current.id, 2);
      expect(s.isLast, isTrue);
      expect(s.isDone, isFalse);
      expect(s.progress, 1.0);

      s.currentIndex = 2;
      expect(s.isDone, isTrue);
    });

    test('progress is 0 for an empty question set', () {
      final s = QuizSession(questions: const []);
      expect(s.progress, 0);
    });

    test('timeTaken converts totalMs to whole seconds', () {
      final s = QuizSession(questions: [q(1)]);
      s.totalMs = 4500;
      expect(s.timeTaken, 4);
    });

    test('chosenIndices starts null-filled and feeds answersPayload', () {
      final s = QuizSession(questions: [q(10), q(20)]);
      expect(s.chosenIndices, [null, null]);
      s.chosenIndices[0] = 1;
      expect(s.answersPayload, [
        {'question_id': 10, 'chosen_index': 1},
        {'question_id': 20, 'chosen_index': null},
      ]);
    });
  });

  group('LeaderboardEntry.fromJson', () {
    test('reads rank/total_score keys and coerces accuracy to double', () {
      final e = LeaderboardEntry.fromJson({
        'rank': 3, 'user_id': 7, 'username': 'led', 'total_score': 1200,
        'streak_days': 5, 'level': 'N4', 'accuracy': 87,
      }, 7);
      expect(e.rank, 3);
      expect(e.score, 1200);
      expect(e.totalScore, 1200);
      expect(e.streakDays, 5);
      expect(e.level, 'N4');
      expect(e.accuracy, 87.0);
      expect(e.isCurrentUser, isTrue);
    });

    test('applies defaults and marks non-matching users', () {
      final e = LeaderboardEntry.fromJson({
        'user_id': 8, 'username': 'other',
      }, 7);
      expect(e.rank, 0);
      expect(e.score, 0);
      expect(e.streakDays, 0);
      expect(e.level, '');
      expect(e.accuracy, 0.0);
      expect(e.isCurrentUser, isFalse);
    });
  });

  group('AppBadge.fromJson', () {
    test('parses populated payload', () {
      final b = AppBadge.fromJson({
        'id': 1, 'name': 'Streak', 'description': '7-day streak',
        'icon_emoji': '🔥', 'earned': true, 'earned_at': '2026-01-01',
      });
      expect(b.name, 'Streak');
      expect(b.description, '7-day streak');
      expect(b.iconEmoji, '🔥');
      expect(b.earned, isTrue);
      expect(b.earnedAt, '2026-01-01');
    });

    test('defaults description/icon and treats missing earned as false', () {
      final b = AppBadge.fromJson({'id': 1, 'name': 'X'});
      expect(b.description, '');
      expect(b.iconEmoji, '🏅');
      expect(b.earned, isFalse);
      expect(b.earnedAt, isNull);
    });
  });
}
