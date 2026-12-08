import 'dart:math' as math;

import '../models/workout_session.dart';

/// A personal, versioned Strive indicator. It is not a health or fitness test.
class StriveScoreResult {
  const StriveScoreResult({
    required this.version,
    required this.value,
    required this.components,
    required this.change,
    required this.weeklyValues,
    required this.improvedExercises,
  });
  final int version;
  final int value;
  final Map<String, int> components;
  final int? change;
  final List<int?> weeklyValues;
  final List<String> improvedExercises;
}

class StriveScoreService {
  static const version = 1;
  static const int periodDays = 28;

  static StriveScoreResult? calculate(
    List<WorkoutSession> history, {
    required DateTime now,
  }) {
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

    final current = window(0);
    final previous = window(periodDays);
    final before = window(periodDays * 2);
    final main = _score(current, previous);
    if (main == null) return null;
    final old = _score(previous, before);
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

  static _Score? _score(_Window current, _Window previous) {
    if (current.sessions.length < 2 || previous.sessions.length < 2) {
      return null;
    }
    final shared = current.best1rm.keys.toSet().intersection(
      previous.best1rm.keys.toSet(),
    );
    if (shared.isEmpty) return null;
    final changes = shared.map((name) {
      final old = previous.best1rm[name]!;
      return old <= 0 ? 0.0 : (current.best1rm[name]! - old) / old;
    }).toList();
    final averageChange = changes.reduce((a, b) => a + b) / changes.length;
    final strength = (50 + averageChange.clamp(-.25, .25) * 200).round().clamp(
      0,
      100,
    );
    // Eight distinct workout days in 28 days reaches the continuity ceiling.
    final consistency = (current.trainingDays / 8 * 100).round().clamp(0, 100);
    // Compare per-session volume; extra sets alone do not inflate this term.
    final oldAverage = previous.averageVolume;
    final volumeDelta = oldAverage <= 0
        ? 0.0
        : (current.averageVolume - oldAverage) / oldAverage;
    final volume = (50 + volumeDelta.clamp(-.5, .5) * 100).round().clamp(
      0,
      100,
    );
    final improved =
        shared
            .where(
              (name) =>
                  current.best1rm[name]! > previous.best1rm[name]! * 1.005,
            )
            .toList()
          ..sort();
    final prs = (improved.length / shared.length * 100).round().clamp(0, 100);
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

class _Score {
  const _Score(this.value, this.components, this.improvedExercises);
  final int value;
  final Map<String, int> components;
  final List<String> improvedExercises;
}

class _Window {
  _Window(this.sessions);
  final List<WorkoutSession> sessions;
  int get trainingDays => sessions
      .map((session) {
        final local = session.date.toLocal();
        return DateTime(local.year, local.month, local.day);
      })
      .toSet()
      .length;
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
