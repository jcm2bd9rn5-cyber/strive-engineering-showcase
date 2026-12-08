import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/exercise.dart';
import '../models/workout_session.dart';
import '../models/workout_set.dart';

enum ProgressionKind { insufficient, maintain, increase, adjust }

enum WeightUnit { kg, lb }

extension WeightUnitConversion on WeightUnit {
  double fromKilograms(double value) =>
      this == WeightUnit.lb ? value * 2.20462262 : value;
  double toKilograms(double value) => this == WeightUnit.lb
      ? double.parse((value / 2.20462262).toStringAsFixed(3))
      : value;
}

class ProgressionSettings {
  const ProgressionSettings({
    this.enabled = true,
    this.minReps = 8,
    this.maxReps = 12,
    this.incrementKg = 2.5,
    this.unit = WeightUnit.kg,
  });
  final bool enabled;
  final int minReps;
  final int maxReps;
  final double incrementKg;
  final WeightUnit unit;

  ProgressionSettings copyWith({
    bool? enabled,
    int? minReps,
    int? maxReps,
    double? incrementKg,
    WeightUnit? unit,
  }) => ProgressionSettings(
    enabled: enabled ?? this.enabled,
    minReps: minReps ?? this.minReps,
    maxReps: maxReps ?? this.maxReps,
    incrementKg: incrementKg ?? this.incrementKg,
    unit: unit ?? this.unit,
  );

  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'minReps': minReps,
    'maxReps': maxReps,
    'incrementKg': incrementKg,
    'unit': unit.name,
  };
  factory ProgressionSettings.fromJson(Map<String, dynamic> json) =>
      ProgressionSettings(
        enabled: json['enabled'] != false,
        minReps: (json['minReps'] as num?)?.toInt() ?? 8,
        maxReps: (json['maxReps'] as num?)?.toInt() ?? 12,
        incrementKg: (json['incrementKg'] as num?)?.toDouble() ?? 2.5,
        unit: json['unit'] == 'lb' ? WeightUnit.lb : WeightUnit.kg,
      );
}

class ProgressionSettingsStore {
  static const _key = 'strive_progression_settings_v1';
  static Future<Map<String, ProgressionSettings>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    if (raw == null) return {};
    try {
      final map = jsonDecode(raw) as Map<String, dynamic>;
      return map.map(
        (key, value) => MapEntry(
          key,
          ProgressionSettings.fromJson(value as Map<String, dynamic>),
        ),
      );
    } catch (_) {
      return {};
    }
  }

  static Future<void> save(Map<String, ProgressionSettings> values) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode(values.map((key, value) => MapEntry(key, value.toJson()))),
    );
  }
}

class ProgressionAdvice {
  const ProgressionAdvice(this.kind, {this.weightKg, this.reps, this.seconds});
  final ProgressionKind kind;
  final double? weightKg;
  final int? reps;
  final int? seconds;

  String label(bool english, WeightUnit unit) {
    if (kind == ProgressionKind.insufficient) {
      return english
          ? 'Log more sessions to see a next target'
          : '記録が増えると次回の目安を表示します';
    }
    final weight = weightKg == null
        ? ''
        : '${unit.fromKilograms(weightKg!).toStringAsFixed(1)}${unit.name} · ';
    final target = seconds != null
        ? '${seconds}s'
        : '${reps ?? 0}${english ? ' reps' : '回'}';
    final prefix = switch (kind) {
      ProgressionKind.maintain => english ? 'Next target' : '次回の目安',
      ProgressionKind.increase => english ? 'Consider trying' : '増量を検討',
      ProgressionKind.adjust =>
        english ? 'Consider maintaining or lowering' : '維持または調整を検討',
      _ => '',
    };
    return '$prefix: $weight$target';
  }
}

class ProgressionService {
  static ProgressionSettings defaultFor(Exercise exercise) {
    final name = exercise.name.toLowerCase();
    final increment = name.contains('ダンベル') || name.contains('dumbbell')
        ? 1.0
        : name.contains('マシン') ||
              name.contains('machine') ||
              name.contains('プレス') && name.contains('レッグ')
        ? 5.0
        : 2.5;
    return ProgressionSettings(incrementKg: increment);
  }

  static ProgressionAdvice suggest({
    required String exerciseName,
    required String inputType,
    required List<WorkoutSession> history,
    required ProgressionSettings settings,
  }) {
    if (!settings.enabled ||
        settings.minReps < 1 ||
        settings.maxReps < settings.minReps ||
        settings.incrementKg <= 0) {
      return const ProgressionAdvice(ProgressionKind.insufficient);
    }
    final seen = <String>{};
    final sessions = <List<WorkoutSet>>[];
    final ordered = [...history]..sort((a, b) => b.date.compareTo(a.date));
    for (final session in ordered) {
      if (!seen.add(session.id)) continue;
      final sets = session.exercises
          .where((e) => e.name == exerciseName)
          .expand((e) => e.sets)
          .where(
            (s) =>
                s.isDone &&
                (inputType == 'time_only' ? s.durationSeconds > 0 : s.reps > 0),
          )
          .toList();
      if (sets.isNotEmpty) sessions.add(sets);
      if (sessions.length == 5) break;
    }
    if (sessions.length < 2) {
      return const ProgressionAdvice(ProgressionKind.insufficient);
    }
    final latest = sessions[0];
    final previous = sessions[1];
    if (inputType == 'time_only') {
      final latestBest = latest
          .map((s) => s.durationSeconds)
          .reduce((a, b) => a > b ? a : b);
      final oldBest = previous
          .map((s) => s.durationSeconds)
          .reduce((a, b) => a > b ? a : b);
      return ProgressionAdvice(
        ProgressionKind.maintain,
        seconds: latestBest >= oldBest ? latestBest + 5 : latestBest,
      );
    }
    final latestBest = latest
        .map((s) => s.reps)
        .reduce((a, b) => a > b ? a : b);
    if (inputType == 'reps_only') {
      return ProgressionAdvice(ProgressionKind.maintain, reps: latestBest + 1);
    }
    final workingWeight = latest
        .map((s) => s.weight)
        .reduce((a, b) => a > b ? a : b);
    if (workingWeight <= 0) {
      return const ProgressionAdvice(ProgressionKind.insufficient);
    }
    final workingSets = latest
        .where((s) => (s.weight - workingWeight).abs() < .01)
        .toList();
    final priorSets = previous
        .where((s) => (s.weight - workingWeight).abs() < .01)
        .toList();
    final bothAtTop =
        workingSets.length >= 2 &&
        priorSets.length >= 2 &&
        workingSets.every((s) => s.reps >= settings.maxReps) &&
        priorSets.every((s) => s.reps >= settings.maxReps);
    if (bothAtTop) {
      return ProgressionAdvice(
        ProgressionKind.increase,
        weightKg: workingWeight + settings.incrementKg,
        reps: settings.minReps,
      );
    }
    if (sessions.length >= 3) {
      int total(List<WorkoutSet> values) =>
          values.fold(0, (n, s) => n + s.reps);
      bool comparable(List<WorkoutSet> values) =>
          values.length == latest.length &&
          values.every((s) => (s.weight - workingWeight).abs() < .01);
      if (comparable(sessions[0]) &&
          comparable(sessions[1]) &&
          comparable(sessions[2]) &&
          total(sessions[0]) < total(sessions[1]) &&
          total(sessions[1]) < total(sessions[2])) {
        return ProgressionAdvice(
          ProgressionKind.adjust,
          weightKg: workingWeight,
          reps: latestBest,
        );
      }
    }
    return ProgressionAdvice(
      ProgressionKind.maintain,
      weightKg: workingWeight,
      reps: (latestBest + 1).clamp(settings.minReps, settings.maxReps),
    );
  }
}
