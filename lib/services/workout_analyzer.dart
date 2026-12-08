import '../models/exercise.dart';
import '../models/workout_session.dart';
import '../models/workout_set.dart';
import 'app_logger.dart';

import 'package:flutter/foundation.dart' show visibleForTesting;

class WorkoutAnalyzer {
  final List<WorkoutSession> history;

  /// Analytics must never include a session that is in the future.  Capture
  /// the reference clock once per analyzer so every derived metric uses the
  /// same boundary (and so a clock tick cannot move a session between cards).
  WorkoutAnalyzer(List<WorkoutSession> sessions)
    : this._withNow(sessions, DateTime.now());

  WorkoutAnalyzer._withNow(List<WorkoutSession> sessions, DateTime now)
    : history = List<WorkoutSession>.unmodifiable(
        sessions.where((session) => !session.date.isAfter(now)),
      );

  @visibleForTesting
  factory WorkoutAnalyzer.forTesting(
    List<WorkoutSession> sessions,
    DateTime now,
  ) {
    return WorkoutAnalyzer._withNow(sessions, now);
  }

  static const double truckCapacityKg = 2000;
  static const List<String> _repyBodyParts = ['胸', '背中', '脚', '肩', '腕', '腹'];

  static const Map<String, List<String>> _repyMenus = {
    '胸': ['ベンチプレス', 'インクラインプレス', 'ダンベルフライ'],
    '背中': ['ラットプルダウン', 'シーテッドロウ', 'デッドリフト'],
    '脚': ['スクワット', 'レッグプレス', 'レッグカール'],
    '肩': ['ショルダープレス', 'サイドレイズ', 'リアレイズ'],
    '腕': ['バーベルカール', 'トライセプスプレスダウン'],
    '腹': ['アブローラー', 'レッグレイズ', 'プランク'],
    '全身': ['ベンチプレス', 'ラットプルダウン', 'スクワット'],
  };

  WorkoutSet? previousBestSet(String exerciseName) {
    for (final session in history) {
      for (final exercise in session.exercises) {
        if (exercise.name == exerciseName) {
          final doneSets = exercise.sets.where((s) => s.isDone).toList();
          if (doneSets.isEmpty) continue;

          doneSets.sort((a, b) => b.estimated1RM.compareTo(a.estimated1RM));
          return doneSets.first;
        }
      }
    }

    return null;
  }

  List<WorkoutSet> previousSets(String exerciseName) {
    for (final session in history) {
      for (final exercise in session.exercises) {
        if (exercise.name == exerciseName) {
          final doneSets = exercise.sets.where((s) => s.isDone).toList();
          if (doneSets.isNotEmpty) {
            return doneSets
                .map(
                  (s) => WorkoutSet(
                    weight: s.weight,
                    reps: s.reps,
                    durationSeconds: s.durationSeconds,
                    isDone: s.isDone,
                    memo: s.memo,
                    setType: s.setType,
                  ),
                )
                .toList();
          }
        }
      }
    }

    return [];
  }

  WorkoutSession? previousSessionForExercise(String exerciseName) {
    for (final session in history) {
      final hasExercise = session.exercises.any((exercise) {
        if (exercise.name != exerciseName) return false;
        return exercise.sets.any((set) => set.isDone);
      });

      if (hasExercise) return session;
    }

    return null;
  }

  /// Number of past sessions containing done sets for [exerciseName] (capped at [limit]).
  int pastSessionCount(String exerciseName, {int limit = 5}) {
    int count = 0;
    for (final session in history) {
      for (final exercise in session.exercises) {
        if (exercise.name == exerciseName &&
            exercise.sets.any((s) => s.isDone)) {
          count++;
          break;
        }
      }
      if (count >= limit) break;
    }
    return count;
  }

  /// Sets from the [index]-th past session (0 = most recent) for [exerciseName].
  List<WorkoutSet> setsForPastSession(String exerciseName, int index) {
    int count = 0;
    for (final session in history) {
      for (final exercise in session.exercises) {
        if (exercise.name == exerciseName) {
          final doneSets = exercise.sets.where((s) => s.isDone).toList();
          if (doneSets.isNotEmpty) {
            if (count == index) {
              return doneSets
                  .map(
                    (s) => WorkoutSet(
                      weight: s.weight,
                      reps: s.reps,
                      durationSeconds: s.durationSeconds,
                      isDone: s.isDone,
                      memo: s.memo,
                      setType: s.setType,
                    ),
                  )
                  .toList();
            }
            count++;
            break;
          }
        }
      }
    }
    return [];
  }

  /// Date of the [index]-th past session (0 = most recent) for [exerciseName].
  DateTime? dateForPastSession(String exerciseName, int index) {
    int count = 0;
    for (final session in history) {
      for (final exercise in session.exercises) {
        if (exercise.name == exerciseName &&
            exercise.sets.any((s) => s.isDone)) {
          if (count == index) return session.date;
          count++;
          break;
        }
      }
    }
    return null;
  }

  WorkoutSet? previousSetByIndex(String exerciseName, int setIndex) {
    final sets = previousSets(exerciseName);

    if (sets.isNotEmpty && sets.length > setIndex) {
      return sets[setIndex];
    }

    return null;
  }

  double previousVolume(String exerciseName) {
    final sets = previousSets(exerciseName);
    double total = 0;

    for (final set in sets) {
      if (set.isDone) total += set.volume;
    }

    return total;
  }

  double previousMaxWeight(String exerciseName) {
    final sets = previousSets(exerciseName);
    double max = 0;

    for (final set in sets) {
      if (set.isDone && set.weight > max) {
        max = set.weight;
      }
    }

    return max;
  }

  bool isWeightPR(String exerciseName, WorkoutSet currentSet) {
    double maxWeight = 0;

    for (final session in history) {
      for (final exercise in session.exercises) {
        if (exercise.name == exerciseName) {
          for (final set in exercise.sets) {
            if (set.isDone && set.weight > maxWeight) {
              maxWeight = set.weight;
            }
          }
        }
      }
    }

    return currentSet.isDone &&
        currentSet.weight > 0 &&
        currentSet.weight > maxWeight;
  }

  bool isOneRepMaxPR(String exerciseName, WorkoutSet currentSet) {
    double max1RM = 0;

    for (final session in history) {
      for (final exercise in session.exercises) {
        if (exercise.name == exerciseName) {
          for (final set in exercise.sets) {
            if (set.isDone && set.estimated1RM > max1RM) {
              max1RM = set.estimated1RM;
            }
          }
        }
      }
    }

    return currentSet.isDone &&
        currentSet.estimated1RM > 0 &&
        currentSet.estimated1RM > max1RM;
  }

  String suggestion(String exerciseName) {
    final prev = previousBestSet(exerciseName);

    if (prev == null) {
      return 'おすすめ：まずは無理ない重量で記録';
    }

    if (prev.reps >= 10) {
      return 'おすすめ：${(prev.weight + 2.5).toStringAsFixed(1)}kg × 6-8回';
    }

    if (prev.reps >= 6) {
      return 'おすすめ：${(prev.weight + 2.5).toStringAsFixed(1)}kg × ${prev.reps}回';
    }

    return 'おすすめ：${prev.weight.toStringAsFixed(1)}kgで回数更新';
  }

  int streakDays() {
    if (history.isEmpty) return 0;

    final dates =
        history
            .map((e) => DateTime(e.date.year, e.date.month, e.date.day))
            .toSet()
            .toList()
          ..sort((a, b) => b.compareTo(a));

    int streak = 0;
    DateTime cursor = DateTime.now();
    cursor = DateTime(cursor.year, cursor.month, cursor.day);

    for (final date in dates) {
      if (_sameDay(date, cursor)) {
        streak++;
        cursor = cursor.subtract(const Duration(days: 1));
      } else if (date.isBefore(cursor)) {
        break;
      }
    }

    return streak;
  }

  double monthlyVolume() {
    final now = DateTime.now();
    double total = 0;

    for (final session in history) {
      if (session.date.year == now.year && session.date.month == now.month) {
        total += session.totalVolume;
      }
    }

    return total;
  }

  double weeklyVolume() {
    final now = DateTime.now();
    final weekAgo = now.subtract(const Duration(days: 7));

    double total = 0;

    for (final session in history) {
      if (session.date.isAfter(weekAgo) || _sameDay(session.date, weekAgo)) {
        total += session.totalVolume;
      }
    }

    return total;
  }

  double totalVolume() {
    double total = 0;

    for (final session in history) {
      total += session.totalVolume;
    }

    return total;
  }

  int workoutCount({String period = 'all'}) {
    return _sessionsInPeriod(period).length;
  }

  double volumeForPeriod(String period) {
    return _sessionsInPeriod(period)
        .fold<double>(0, (sum, session) => sum + session.totalVolume);
  }

  int prCount({String period = 'all'}) {
    final sessions = _sessionsInPeriod(period).map((s) => s.id).toSet();
    if (sessions.isEmpty) return 0;
    return personalRecordHistory()
        .where((record) => sessions.contains(record.sessionId))
        .length;
  }

  int unsyncedCount() {
    return history
        .where(
          (session) =>
              session.syncStatus == 'pending' || session.syncStatus == 'failed',
        )
        .length;
  }

  List<WorkoutSession> _sessionsInPeriod(String period) {
    final now = DateTime.now();
    final today = _dateOnly(now);
    DateTime start;
    switch (period) {
      case 'week':
        start = today.subtract(Duration(days: today.weekday - 1));
        break;
      case 'month':
        start = DateTime(now.year, now.month);
        break;
      case 'all':
      default:
        return history;
    }
    return history.where((session) {
      final date = _dateOnly(session.date);
      return date.isAtSameMomentAs(start) || date.isAfter(start);
    }).toList();
  }

  double monthlyTruckCount() {
    return monthlyVolume() / truckCapacityKg;
  }

  int monthlyWorkoutMinutes() {
    final now = DateTime.now();
    int total = 0;

    for (final session in history) {
      if (session.date.year == now.year && session.date.month == now.month) {
        total += session.totalMinutes;
      }
    }

    return total;
  }

  int monthlyGymDays() {
    final now = DateTime.now();
    final days = <DateTime>{};

    for (final session in history) {
      if (session.date.year == now.year && session.date.month == now.month) {
        days.add(
          DateTime(session.date.year, session.date.month, session.date.day),
        );
      }
    }

    return days.length;
  }

  double big3BenchMax() => _big3Max('bench');
  double big3SquatMax() => _big3Max('squat');
  double big3DeadliftMax() => _big3Max('deadlift');

  double big3Total() {
    return big3BenchMax() + big3SquatMax() + big3DeadliftMax();
  }

  double strengthScore(double bodyWeight) {
    if (!bodyWeight.isFinite) return 0;

    final total = big3Total();

    if (total <= 0 && monthlyVolume() <= 0) return 0;

    final volumeScore = monthlyVolume() / 1000;
    final streakScore = streakDays() * 2;
    final prScore = prCount(period: 'month') * 8;

    return total + volumeScore + streakScore + prScore;
  }

  double _big3Max(String type) {
    double max = 0;

    for (final session in history) {
      for (final exercise in session.exercises) {
        if (!_isBig3Exercise(exercise.name, type)) continue;

        for (final set in exercise.sets) {
          if (!set.isDone) continue;

          final value = set.estimated1RM > 0 ? set.estimated1RM : set.weight;
          if (value > max) max = value;
        }
      }
    }

    return max;
  }

  bool _isBig3Exercise(String name, String type) {
    final lower = name.toLowerCase();

    if (type == 'bench') {
      return lower.contains('bench') ||
          lower.contains('ベンチ') ||
          lower.contains('ベンチプレス');
    }

    if (type == 'squat') {
      return lower.contains('squat') ||
          lower.contains('スクワット') ||
          lower.contains('バーベルスクワット');
    }

    if (type == 'deadlift') {
      return lower.contains('deadlift') ||
          lower.contains('デッドリフト') ||
          lower.contains('デッド');
    }

    return false;
  }

  Map<String, double> bodyPartVolume() {
    final Map<String, double> result = {
      '胸': 0,
      '背中': 0,
      '肩': 0,
      '脚': 0,
      '腕': 0,
      '腹': 0,
      'その他': 0,
    };

    for (final session in history) {
      for (final exercise in session.exercises) {
        final part = bodyPart(exercise.name);

        for (final set in exercise.sets) {
          if (set.isDone) {
            result[part] = (result[part] ?? 0) + set.volume;
          }
        }
      }
    }

    return result;
  }

  List<String> exerciseNames() {
    final names = <String>{};

    for (final session in history) {
      for (final exercise in session.exercises) {
        names.add(exercise.name);
      }
    }

    return names.toList()..sort();
  }

  Map<DateTime, double> exerciseTrend(String exerciseName) {
    final Map<DateTime, double> result = {};

    for (final session in history) {
      double best1RM = 0;

      for (final exercise in session.exercises) {
        if (exercise.name == exerciseName) {
          for (final set in exercise.sets) {
            if (set.isDone && set.estimated1RM > best1RM) {
              best1RM = set.estimated1RM;
            }
          }
        }
      }

      if (best1RM > 0) {
        final date = DateTime(
          session.date.year,
          session.date.month,
          session.date.day,
        );
        result[date] = best1RM;
      }
    }

    return result;
  }

  List<ExercisePrRecord> personalRecords() {
    final Map<String, ExercisePrRecord> records = {};

    for (final session in history) {
      for (final exercise in session.exercises) {
        for (final set in exercise.sets) {
          if (!set.isDone) continue;

          final current = records[exercise.name];

          if (current == null || set.estimated1RM > current.oneRepMax) {
            records[exercise.name] = ExercisePrRecord(
              exerciseName: exercise.name,
              weight: set.weight,
              reps: set.reps,
              oneRepMax: set.estimated1RM,
              date: session.date,
              sessionId: session.id,
            );
          }
        }
      }
    }

    final list = records.values.toList()
      ..sort((a, b) => b.oneRepMax.compareTo(a.oneRepMax));

    return list;
  }

  List<ExercisePrRecord> personalRecordHistory() {
    final stopwatch = Stopwatch()..start();
    final sorted = history.toList()..sort((a, b) => a.date.compareTo(b.date));
    final bestByExercise = <String, double>{};
    final records = <ExercisePrRecord>[];

    for (final session in sorted) {
      for (final exercise in session.exercises) {
        for (final set in exercise.sets) {
          if (!set.isDone || set.weight <= 0 || set.reps <= 0) continue;

          final previousBest = bestByExercise[exercise.name] ?? 0;
          if (set.estimated1RM > previousBest) {
            bestByExercise[exercise.name] = set.estimated1RM;
            records.add(
              ExercisePrRecord(
                exerciseName: exercise.name,
                weight: set.weight,
                reps: set.reps,
                oneRepMax: set.estimated1RM,
                date: session.date,
                sessionId: session.id,
              ),
            );
          }
        }
      }
    }

    records.sort((a, b) => b.date.compareTo(a.date));
    stopwatch.stop();
    AppLogger.info(
      '[Perf][PR calculation] elapsed=${stopwatch.elapsedMilliseconds}ms '
      'sessions=${history.length} records=${records.length}',
    );
    return records;
  }

  String strongestBodyPart() {
    final parts = bodyPartVolume().entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    if (parts.isEmpty || parts.first.value == 0) return 'まだなし';
    return parts.first.key;
  }

  RepyRecommendation repyRecommendation({DateTime? now}) {
    final today = _dateOnly(now ?? DateTime.now());
    final yesterday = today.subtract(const Duration(days: 1));
    final since = today.subtract(const Duration(days: 14));

    final lastDoneByPart = <String, DateTime?>{
      for (final part in _repyBodyParts) part: null,
    };
    final touchedCountByPart = <String, int>{
      for (final part in _repyBodyParts) part: 0,
    };
    final yesterdayParts = <String>{};

    for (final session in history) {
      final sessionDate = _dateOnly(session.date);
      if (sessionDate.isBefore(since) || sessionDate.isAfter(today)) {
        continue;
      }

      for (final exercise in session.exercises) {
        final part = bodyPart(exercise.name);
        if (!_repyBodyParts.contains(part) || !_exerciseHasInput(exercise)) {
          continue;
        }

        touchedCountByPart[part] = (touchedCountByPart[part] ?? 0) + 1;
        final lastDone = lastDoneByPart[part];
        if (lastDone == null || sessionDate.isAfter(lastDone)) {
          lastDoneByPart[part] = sessionDate;
        }
        if (_sameDay(sessionDate, yesterday)) {
          yesterdayParts.add(part);
        }
      }
    }

    final touchedTotal = touchedCountByPart.values.fold<int>(
      0,
      (sum, count) => sum + count,
    );
    if (touchedTotal <= 1) {
      final fallbackPart = yesterdayParts.contains('胸') ? '全身' : '胸';
      return _buildRepyRecommendation(
        part: fallbackPart,
        daysSinceLast: null,
        reason: fallbackPart == '全身'
            ? '記録が少ないので、今日は全身を軽く整える提案です'
            : '記録が少ないので、まずは基本の押す種目から始めやすいです',
      );
    }

    final candidates = _repyBodyParts
        .where((part) => !yesterdayParts.contains(part))
        .toList();

    if (candidates.isEmpty) {
      return _buildRepyRecommendation(
        part: '全身',
        daysSinceLast: null,
        reason: '昨日の部位は避けて、今日は軽めに整えるメニューです',
      );
    }

    candidates.sort((a, b) {
      final aLast = lastDoneByPart[a];
      final bLast = lastDoneByPart[b];
      final aGap = aLast == null ? 999 : today.difference(aLast).inDays;
      final bGap = bLast == null ? 999 : today.difference(bLast).inDays;
      final gapCompare = bGap.compareTo(aGap);
      if (gapCompare != 0) return gapCompare;
      return _repyBodyParts.indexOf(a).compareTo(_repyBodyParts.indexOf(b));
    });

    final part = candidates.first;
    final lastDone = lastDoneByPart[part];
    final daysSinceLast = lastDone == null
        ? null
        : today.difference(lastDone).inDays;
    final reason = daysSinceLast == null
        ? '$partは直近14日の記録が薄いので、今日は入れどころです'
        : '$partは$daysSinceLast日空いています';

    return _buildRepyRecommendation(
      part: part,
      daysSinceLast: daysSinceLast,
      reason: reason,
    );
  }

  RepyRecommendation _buildRepyRecommendation({
    required String part,
    required int? daysSinceLast,
    required String reason,
  }) {
    return RepyRecommendation(
      bodyPart: part,
      comment: _repyComment(part, daysSinceLast),
      reason: reason,
      exercises: List.unmodifiable(_repyMenus[part] ?? _repyMenus['胸']!),
      daysSinceLast: daysSinceLast,
    );
  }

  String _repyComment(String part, int? daysSinceLast) {
    switch (part) {
      case '胸':
        return daysSinceLast == null
            ? '胸から入ると流れを作りやすい。今日は押す日かも'
            : '胸は少し回復できてる。今日は押す日かも';
      case '背中':
        return daysSinceLast == null
            ? '背中の記録が薄い。今日は引く日によさそう'
            : '背中は$daysSinceLast日空いてる。引く日によさそう';
      case '脚':
        return daysSinceLast == null
            ? '脚を入れると全体の土台が締まる。軽めでもあり'
            : '脚、そろそろ入れてもいい頃かも';
      case '肩':
        return '肩は回復できてそう。今日は丁寧に積める日かも';
      case '腕':
        return '今日は腕を軽めに触るのもあり。小さく積んでいこう';
      case '腹':
        return '体幹を入れると次のメイン種目も安定しやすい';
      case '全身':
        return '今日は回復優先でもOK。動くなら全身を軽めに整えよう';
      default:
        return '軽めでも継続は強い。今日は無理なくいこう';
    }
  }

  bool _exerciseHasInput(Exercise exercise) {
    return exercise.sets.any((set) {
      return set.isDone ||
          set.weight > 0 ||
          set.reps > 0 ||
          set.memo.trim().isNotEmpty;
    });
  }

  String bodyPart(String name) {
    // New Exercise Guide entries use explicit categories in both locales.
    // Keep historical exercise names untouched; these are lookup-only aliases.
    const guideBodyParts = <String, String>{
      'デクラインベンチプレス': '胸',
      'Decline Bench Press': '胸',
      'ダンベルフライ': '胸',
      'Dumbbell Fly': '胸',
      'ストレートアームプルダウン': '背中',
      'Straight-Arm Pulldown': '背中',
      'バーベルショルダープレス': '肩',
      'Barbell Overhead Press': '肩',
      'ケーブルサイドレイズ': '肩',
      'Cable Lateral Raise': '肩',
      'シュラッグ': '肩',
      'Shrug': '肩',
      'プリーチャーカール': '腕',
      'Preacher Curl': '腕',
      'シットアップ': '腹',
      'Sit-Up': '腹',
      'ステアクライマー': '有酸素',
      'Stair Climber': '有酸素',
      'ジャンピングジャック': '有酸素',
      'Jumping Jack': '有酸素',
      'バーピー': 'その他',
      'Burpee': 'その他',
      'ボックスジャンプ': 'その他',
      'Box Jump': 'その他',
      'バトルロープ': 'その他',
      'Battle Rope': 'その他',
    };
    final guidePart = guideBodyParts[name];
    if (guidePart != null) return guidePart;
    final lower = name.toLowerCase();

    final chest = [
      'bench press',
      'incline press',
      'dumbbell press',
      'dumbbell fly',
      'cable fly',
      'ベンチプレス',
      'インクラインプレス',
      'ダンベルプレス',
      'ダンベルフライ',
      'ケーブルフライ',
      'チェストプレス',
      '胸',
    ];

    final back = [
      'deadlift',
      'lat pulldown',
      'bent over row',
      'seated row',
      'pull up',
      'デッドリフト',
      'ラットプルダウン',
      'ベントオーバーロウ',
      'シーテッドロウ',
      '懸垂',
      'チンニング',
      '背中',
    ];

    final shoulder = [
      'shoulder press',
      'side raise',
      'rear delt fly',
      'front raise',
      'ショルダープレス',
      'サイドレイズ',
      'リアレイズ',
      'フロントレイズ',
      '肩',
    ];

    final legs = [
      'squat',
      'leg press',
      'leg extension',
      'leg curl',
      'calf raise',
      'スクワット',
      'レッグプレス',
      'レッグエクステンション',
      'レッグカール',
      'カーフレイズ',
      '脚',
      '足',
    ];

    final arms = [
      'barbell curl',
      'dumbbell curl',
      'triceps pushdown',
      'skull crusher',
      'バーベルカール',
      'ダンベルカール',
      'アームカール',
      'トライセプス',
      'プッシュダウン',
      'スカルクラッシャー',
      '腕',
      '二頭',
      '三頭',
    ];

    final abs = [
      'ab roller',
      'leg raise',
      'plank',
      'crunch',
      'sit up',
      'アブローラー',
      'レッグレイズ',
      'プランク',
      'クランチ',
      'シットアップ',
      '腹筋',
      '腹',
    ];

    bool containsAny(List<String> words) {
      return words.any((word) => lower.contains(word.toLowerCase()));
    }

    if (containsAny(chest)) return '胸';
    if (containsAny(back)) return '背中';
    if (containsAny(shoulder)) return '肩';
    if (containsAny(legs)) return '脚';
    if (containsAny(arms)) return '腕';
    if (containsAny(abs)) return '腹';

    return 'その他';
  }

  DateTime _dateOnly(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  bool _sameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }
}

class ExercisePrRecord {
  final String exerciseName;
  final double weight;
  final int reps;
  final double oneRepMax;
  final DateTime date;
  final String? sessionId;

  const ExercisePrRecord({
    required this.exerciseName,
    required this.weight,
    required this.reps,
    required this.oneRepMax,
    required this.date,
    this.sessionId,
  });
}

class RepyRecommendation {
  final String bodyPart;
  final String comment;
  final String reason;
  final List<String> exercises;
  final int? daysSinceLast;

  const RepyRecommendation({
    required this.bodyPart,
    required this.comment,
    required this.reason,
    required this.exercises,
    required this.daysSinceLast,
  });
}
