import 'dart:math' as math;

import '../models/workout_session.dart';

/// STRIVE SCOREの計算結果。本人の記録の変化を把握するためのアプリ独自の指標。健康・体力の検査を目的としない。
class StriveScoreResult {
  const StriveScoreResult({
    required this.version,
    required this.value,
    required this.components,
    required this.change,
    required this.weeklyValues,
    required this.improvedExercises,
  });
  // 計算式のバージョンと0〜100の総合値、各評価項目を保持する。
  final int version;
  final int value;
  final Map<String, int> components;
  // 前期間との差分と過去4週間分の推移。比較履歴が不足する点はnullになる。
  final int? change;
  final List<int?> weeklyValues;
  final List<String> improvedExercises;
}

/// 直近28日間の実績を前の28日間と比較し、本人のトレーニングの変化を数値化する。
class StriveScoreService {
  static const version = 1;
  static const int periodDays = 28;

  /// 指定日時を基準にスコアを計算する。比較に必要な記録が足りない場合はnullを返す。
  static StriveScoreResult? calculate(
    List<WorkoutSession> history, {
    required DateTime now,
  }) {
    // IDで重複を排除し、未来の記録や完了セットを含まないセッションを除外する。
    final seen = <String>{};
    final valid = [...history]..sort((a, b) => b.date.compareTo(a.date));
    final sessions = valid
        .where(
          (session) =>
              seen.add(session.id) &&
              !session.date.toLocal().isAfter(now.toLocal()) &&
              session.exercises.any(
                (exercise) => exercise.sets.any((set) => set.isDone),
              ),
        )
        .toList();
    final localNow = now.toLocal();
    final today = DateTime(localNow.year, localNow.month, localNow.day);
    // 端末のローカル日付で、終了日をoffset日ずらした28日間の集計範囲を作る。
    _Window window(int offset) {
      final end = DateTime(today.year, today.month, today.day - offset);
      final start = DateTime(end.year, end.month, end.day - periodDays + 1);
      return _Window(
        sessions.where((session) {
          final local = session.date.toLocal();
          final day = DateTime(local.year, local.month, local.day);
          return !day.isBefore(start) && !day.isAfter(end);
        }).toList(),
      );
    }

    // 現在・直前・その前の3期間を用意し、スコアとその変化を計算する。
    final current = window(0);
    final previous = window(periodDays);
    final before = window(periodDays * 2);
    final main = _score(current, previous);
    if (main == null) return null;
    final old = _score(previous, before);
    // 1週間ずつ基準日をずらした4件の値を、古い順に並べて推移表示に使う。
    final weekly = <int?>[];
    for (var i = 3; i >= 0; i--) {
      weekly.add(_score(window(i * 7), window(i * 7 + periodDays))?.value);
    }
    return StriveScoreResult(
      version: version,
      value: main.value,
      components: main.components,
      change: old == null ? null : main.value - old.value,
      weeklyValues: weekly,
      improvedExercises: main.improvedExercises,
    );
  }

  // 同一の計算式で2期間を比較する。各期間に2回以上の記録が必要。
  static _Score? _score(_Window current, _Window previous) {
    if (current.sessions.length < 2 || previous.sessions.length < 2) {
      return null;
    }
    // 期間間で比較可能な、両方に推定1RMがある種目だけを対象とする。
    final shared = current.best1rm.keys.toSet().intersection(
      previous.best1rm.keys.toSet(),
    );
    if (shared.isEmpty) return null;
    final changes = shared.map((name) {
      final old = previous.best1rm[name]!;
      return old <= 0 ? 0.0 : (current.best1rm[name]! - old) / old;
    }).toList();

    // 筋力点：種目ごとの推定1RM変化率を平均し、±25%の範囲で50点を中心に換算する。
    final averageChange = changes.reduce((a, b) => a + b) / changes.length;
    final strength = (50 + averageChange.clamp(-.25, .25) * 200).round().clamp(
      0,
      100,
    );
    // 継続点：28日間に8日以上のトレーニング記録があれば100点になる。
    final consistency = (current.trainingDays / 8 * 100).round().clamp(0, 100);
    // 負荷量点：セッション当たりの平均負荷量を比較し、±50%の変化を0〜100点に換算する。
    final oldAverage = previous.averageVolume;
    final volumeDelta = oldAverage <= 0
        ? 0.0
        : (current.averageVolume - oldAverage) / oldAverage;
    final volume = (50 + volumeDelta.clamp(-.5, .5) * 100).round().clamp(
      0,
      100,
    );
    // PR点：推定1RMが前期間から0.5%を超えて向上した種目の割合を求める。
    final improved =
        shared
            .where(
              (name) =>
                  current.best1rm[name]! > previous.best1rm[name]! * 1.005,
            )
            .toList()
          ..sort();
    final prs = (improved.length / shared.length * 100).round().clamp(0, 100);
    // 4項目を筋力35%・継続30%・負荷量20%・PR15%で加重平均する。
    final score =
        (strength * .35 + consistency * .30 + volume * .20 + prs * .15)
            .round()
            .clamp(0, 100);
    return _Score(score, {
      'strength': strength,
      'consistency': consistency,
      'volume': volume,
      'pr': prs,
    }, improved);
  }
}

// 1期間の計算結果をまとめる内部モデル。
class _Score {
  const _Score(this.value, this.components, this.improvedExercises);
  final int value;
  final Map<String, int> components;
  final List<String> improvedExercises;
}

// 期間内の有効なワークアウトから評価に必要な集計値を取り出す。
class _Window {
  _Window(this.sessions);
  final List<WorkoutSession> sessions;
  // 同一日に複数回記録しても、継続点の計算では1日として数える。
  int get trainingDays => sessions
      .map((session) {
        final local = session.date.toLocal();
        return DateTime(local.year, local.month, local.day);
      })
      .toSet()
      .length;
  // 完了済みで重量・回数が正のセットを合算し、負荷量があるセッション数で割る。
  double get averageVolume {
    if (sessions.isEmpty) return 0;
    var sum = 0.0;
    var weightSessions = 0;
    for (final session in sessions) {
      final volume = session.exercises
          .expand((exercise) => exercise.sets)
          .where((set) => set.isDone && set.weight > 0 && set.reps > 0)
          .fold<double>(0, (value, set) => value + set.weight * set.reps);
      if (volume > 0) {
        sum += volume;
        weightSessions++;
      }
    }
    return weightSessions == 0 ? 0 : sum / weightSessions;
  }

  // 種目ごとの推定1RMの最大値を算出する。30回超や無効な値は比較に含めない。
  Map<String, double> get best1rm {
    final result = <String, double>{};
    for (final session in sessions) {
      for (final exercise in session.exercises) {
        for (final set in exercise.sets) {
          if (!set.isDone ||
              set.weight <= 0 ||
              set.reps <= 0 ||
              set.reps > 30) {
            continue;
          }
          final estimate = set.estimated1RM;
          if (estimate.isFinite) {
            result[exercise.name] = math.max(
              result[exercise.name] ?? 0,
              estimate,
            );
          }
        }
      }
    }
    return result;
  }
}
