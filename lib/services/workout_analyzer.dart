import '../models/exercise.dart';
import '../models/workout_session.dart';
import '../models/workout_set.dart';
import 'app_logger.dart';

import 'package:flutter/foundation.dart' show visibleForTesting;

/// 保存済みワークアウトから前回情報、自己ベスト、期間集計、部位の傾向などを計算する。
/// 「前回」を参照する処理では、渡された履歴が新しい順に並んでいることを前提とする。
class WorkoutAnalyzer {
  final List<WorkoutSession> history;

  /// 未来の記録を分析に混ぜないため、コンストラクタで現在時刻を一度取得する。
  /// すべての集計が同じ履歴スナップショットを参照できる。
  WorkoutAnalyzer(List<WorkoutSession> sessions)
    : this._withNow(sessions, DateTime.now());

  // 未来のセッションを除外し、分析中に履歴リスト自体が変更されないようにする。
  WorkoutAnalyzer._withNow(List<WorkoutSession> sessions, DateTime now)
    : history = List<WorkoutSession>.unmodifiable(
        sessions.where((session) => !session.date.isAfter(now)),
      );

  /// 日時境界のテストを再現できるように、基準時刻を外から指定できる生成方法。
  @visibleForTesting
  factory WorkoutAnalyzer.forTesting(
    List<WorkoutSession> sessions,
    DateTime now,
  ) {
    return WorkoutAnalyzer._withNow(sessions, now);
  }

  // 負荷量の可視化に使うトラック1台分の重量（2,000kg）。
  static const double truckCapacityKg = 2000;
  // Repyの提案対象となる部位。日数が同じ場合の優先順にも使用する。
  static const List<String> _repyBodyParts = ['胸', '背中', '脚', '肩', '腕', '腹'];

  // おすすめ部位に応じて表示する種目の候補。
  static const Map<String, List<String>> _repyMenus = {
    '胸': ['ベンチプレス', 'インクラインプレス', 'ダンベルフライ'],
    '背中': ['ラットプルダウン', 'シーテッドロウ', 'デッドリフト'],
    '脚': ['スクワット', 'レッグプレス', 'レッグカール'],
    '肩': ['ショルダープレス', 'サイドレイズ', 'リアレイズ'],
    '腕': ['バーベルカール', 'トライセプスプレスダウン'],
    '腹': ['アブローラー', 'レッグレイズ', 'プランク'],
    '全身': ['ベンチプレス', 'ラットプルダウン', 'スクワット'],
  };

  /// 最初に見つかった過去の対象種目から、推定1RMが最大の完了セットを返す。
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

  /// 前回実施した対象種目の完了セットを取得する。各セットをコピーして呼び出し側で編集できるようにする。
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

  /// 対象種目に完了セットがある最初のセッションを返す。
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

  /// 対象種目の完了セットを含む過去セッション数。最大で[limit]件まで数える。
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

  /// 対象種目の過去[index]番目（0が直近）のセッションに含まれる完了セットをコピーして返す。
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

  /// 対象種目の過去[index]番目（0が直近）の実施日を返す。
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

  /// 前回実施したセット一覧の指定位置を参照する。
  WorkoutSet? previousSetByIndex(String exerciseName, int setIndex) {
    final sets = previousSets(exerciseName);

    if (sets.isNotEmpty && sets.length > setIndex) {
      return sets[setIndex];
    }

    return null;
  }

  /// 前回の対象種目について、完了セットの総負荷量（kg × 回数）を合計する。
  double previousVolume(String exerciseName) {
    final sets = previousSets(exerciseName);
    double total = 0;

    for (final set in sets) {
      if (set.isDone) total += set.volume;
    }

    return total;
  }

  /// 前回に使った最大重量を取得する。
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

  /// 過去の完了セットの最大重量を、今回の完了セットが上回ったか判定する。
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

  /// 最大重量に加えて回数も反映する推定1RMで、自己ベストを更新したか判定する。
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

  /// 前回の推定1RMが最大のセットに基づき、重量や回数の簡易提案文を作る。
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

  /// 今日から過去に向かって、ワークアウト記録が連続して存在する日数を数える。
  int streakDays() {
    if (history.isEmpty) return 0;

    final dates =
        history
            .map((e) => DateTime(e.date.year, e.date.month, e.date.day))
            .toSet()
            .toList()
          ..sort((a, b) => b.compareTo(a));

    // 日付は重複を除いて降順に並べており、1日でも記録が途切れたら終了する。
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

  /// 現在の暦月に記録された総負荷量を合計する。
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

  /// 現在時刻の7日前と同じ日以降に記録された総負荷量を合計する。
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

  /// 全履歴に保存された総負荷量を合計する。
  double totalVolume() {
    double total = 0;

    for (final session in history) {
      total += session.totalVolume;
    }

    return total;
  }

  /// 指定期間のセッション件数を返す。
  int workoutCount({String period = 'all'}) {
    return _sessionsInPeriod(period).length;
  }

  /// 指定期間のセッションに保存されている負荷量の合計値。
  double volumeForPeriod(String period) {
    return _sessionsInPeriod(period)
        .fold<double>(0, (sum, session) => sum + session.totalVolume);
  }

  /// 全履歴から算出したPR更新のうち、更新を記録したセッションが指定期間に属する件数。
  int prCount({String period = 'all'}) {
    // 期間内の記録が空なら0件を返す。過去のPRを期間内のPRとして数えない。
    final sessions = _sessionsInPeriod(period).map((s) => s.id).toSet();
    if (sessions.isEmpty) return 0;
    return personalRecordHistory()
        .where((record) => sessions.contains(record.sessionId))
        .length;
  }

  /// 同期が保留中または失敗しているローカル記録の数。
  int unsyncedCount() {
    return history
        .where(
          (session) =>
              session.syncStatus == 'pending' || session.syncStatus == 'failed',
        )
        .length;
  }

  // weekは今週の月曜日以降、monthは月初以降、allは全履歴を返す。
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

  /// 今月の総負荷量をトラック台数に換算する表示用の値。
  double monthlyTruckCount() {
    return monthlyVolume() / truckCapacityKg;
  }

  /// 現在の暦月のトレーニング時間（分）を合計する。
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

  /// 現在の暦月にワークアウトを行った日数。同日の複数回記録は1日と数える。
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

  /// BIG3の各種目について、保存済みの完了セットから最大の推定挙上重量を取得する。
  double big3BenchMax() => _big3Max('bench');
  double big3SquatMax() => _big3Max('squat');
  double big3DeadliftMax() => _big3Max('deadlift');

  /// ベンチプレス・スクワット・デッドリフトの最大値を合計する。
  double big3Total() {
    return big3BenchMax() + big3SquatMax() + big3DeadliftMax();
  }

  /// BIG3、今月の負荷量、連続日数、今月のPR件数から算出する独自の集計値。
  /// bodyWeightは有限値かの確認に使用され、この計算式自体には入らない。
  double strengthScore(double bodyWeight) {
    if (!bodyWeight.isFinite) return 0;

    final total = big3Total();

    if (total <= 0 && monthlyVolume() <= 0) return 0;

    final volumeScore = monthlyVolume() / 1000;
    final streakScore = streakDays() * 2;
    final prScore = prCount(period: 'month') * 8;

    return total + volumeScore + streakScore + prScore;
  }

  // 日本語・英語の種目名からBIG3を抽出し、推定1RMが正ならそれを、そうでなければ重量を比較する。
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

  // 種目名に含まれる日英のキーワードでBIG3の種別を判別する。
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

  /// 完了セットの負荷量を種目の部位ごとに集計する。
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

  /// 過去に記録された種目名を重複なしの一覧として返す。
  List<String> exerciseNames() {
    final names = <String>{};

    for (final session in history) {
      for (final exercise in session.exercises) {
        names.add(exercise.name);
      }
    }

    return names.toList()..sort();
  }

  /// 対象種目について、各セッションの最大推定1RMを日付単位のグラフ用データに変換する。
  /// 同日に複数のセッションがある場合は、履歴の後の値で上書きする。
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

  /// 各種目の完了セットにおける最大推定1RMと、その際の記録を取り出す。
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

  /// 全期間の推定1RM更新履歴を、更新日が新しい順に返す。
  List<ExercisePrRecord> personalRecordHistory() {
    final stopwatch = Stopwatch()..start();
    // 古い記録から順に走査しないと、当時の自己ベスト更新を正しく追跡できない。
    final sorted = history.toList()..sort((a, b) => a.date.compareTo(b.date));
    final bestByExercise = <String, double>{};
    final records = <ExercisePrRecord>[];

    for (final session in sorted) {
      for (final exercise in session.exercises) {
        for (final set in exercise.sets) {
          if (!set.isDone || set.weight <= 0 || set.reps <= 0) continue;

          // その時点までの種目別ベストを保持し、上回ったセットを更新履歴に追加する。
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

  /// 総負荷量が最も多い部位を返す。実績がなければ「まだなし」を返す。
  String strongestBodyPart() {
    final parts = bodyPartVolume().entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));

    if (parts.isEmpty || parts.first.value == 0) return 'まだなし';
    return parts.first.key;
  }

  /// 直近の部位別記録から、今日取り組みやすい部位と種目候補を提案する。
  RepyRecommendation repyRecommendation({DateTime? now}) {
    final today = _dateOnly(now ?? DateTime.now());
    final yesterday = today.subtract(const Duration(days: 1));
    final since = today.subtract(const Duration(days: 14));

    // 部位ごとの最終記録日、登場回数、昨日実施した部位を収集する。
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
    // 記録が少ない場合は胸、昨日すでに胸を行っていれば全身の軽いメニューを提案する。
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

    // 昨日実施した部位を候補から外し、候補がなければ全身を提案する。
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

    // 最後の実施から日数が空いている部位を優先する。未記録の部位は最優先、同日数なら定義順。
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

  // 決定した部位の表示文と、定義済み種目メニューを1つの結果にまとめる。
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

  // 部位と記録の有無に応じてRepyのコメントを切り替える。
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

  // Repyでは完了セットに加え、重量・回数・メモの入力がある種目も記録済みとみなす。
  bool _exerciseHasInput(Exercise exercise) {
    return exercise.sets.any((set) {
      return set.isDone ||
          set.weight > 0 ||
          set.reps > 0 ||
          set.memo.trim().isNotEmpty;
    });
  }

  /// 種目名から部位を分類する。明示的な対応表を優先し、既存種目名は日英の部分一致で判定する。
  String bodyPart(String name) {
    // 新しい種目ガイドは日本語名と英語名の両方を明示的に分類する。
    // 既存の履歴に保存されている名前はそのままにし、分類時のみ変換表を参照する。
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

    // 既存種目や任意入力の名前にも対応するため、部位ごとのキーワードを定義する。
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

    // 大文字小文字を区別せず部分一致で判定し、最初に一致した部位を採用する。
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

  // 時刻を除いて年月日のみのDateTimeを生成する。
  DateTime _dateOnly(DateTime date) {
    return DateTime(date.year, date.month, date.day);
  }

  // 時刻を考慮せず、年月日が同一か比較する。
  bool _sameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }
}

/// 自己ベスト判定結果。どの種目・セット・セッションで記録したかを保持する。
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

/// Repyによる部位提案の結果。理由、表示文、種目候補、最後の記録からの経過日数をまとめる。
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
