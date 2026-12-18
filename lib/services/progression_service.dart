import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/exercise.dart';
import '../models/workout_session.dart';
import '../models/workout_set.dart';

/// データ不足・維持・増量・調整の4種類で次回の提案を表す。
enum ProgressionKind { insufficient, maintain, increase, adjust }

/// 重量の表示・入力に使用する単位。計算の基準はkg。
enum WeightUnit { kg, lb }

/// kgとlbを相互変換する。lbからkgへ戻すときは小数第3位までに丸める。
extension WeightUnitConversion on WeightUnit {
  double fromKilograms(double value) =>
      this == WeightUnit.lb ? value * 2.20462262 : value;
  double toKilograms(double value) => this == WeightUnit.lb
      ? double.parse((value / 2.20462262).toStringAsFixed(3))
      : value;
}

/// 種目ごとの目標回数の範囲、増量幅、単位、提案の有効化を管理する設定。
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

  /// 設定の一部だけを変更した新しい値を返す。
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

  /// SharedPreferencesへ保存できるようにMapへ変換する。
  Map<String, dynamic> toJson() => {
    'enabled': enabled,
    'minReps': minReps,
    'maxReps': maxReps,
    'incrementKg': incrementKg,
    'unit': unit.name,
  };

  /// 設定を復元し、未定義の項目には既定の値を適用する。
  factory ProgressionSettings.fromJson(Map<String, dynamic> json) =>
      ProgressionSettings(
        enabled: json['enabled'] != false,
        minReps: (json['minReps'] as num?)?.toInt() ?? 8,
        maxReps: (json['maxReps'] as num?)?.toInt() ?? 12,
        incrementKg: (json['incrementKg'] as num?)?.toDouble() ?? 2.5,
        unit: json['unit'] == 'lb' ? WeightUnit.lb : WeightUnit.kg,
      );
}

/// 種目名などをキーとした提案設定の端末内保存を担当する。
class ProgressionSettingsStore {
  static const _key = 'strive_progression_settings_v1';

  /// 保存した設定を復元する。設定がない場合や読み込みに失敗した場合は空のMapを返す。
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

  /// 全設定をJSONに変換し、1つの保存キーへ書き込む。
  static Future<void> save(Map<String, ProgressionSettings> values) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _key,
      jsonEncode(values.map((key, value) => MapEntry(key, value.toJson()))),
    );
  }
}

/// 提案の種類と、種目の入力方式に応じた次回の重量・回数・秒数を保持する。
class ProgressionAdvice {
  const ProgressionAdvice(this.kind, {this.weightKg, this.reps, this.seconds});
  final ProgressionKind kind;
  final double? weightKg;
  final int? reps;
  final int? seconds;

  /// アドバイスを日本語または英語で組み立てる。重量があれば選択単位に変換して表示する。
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

/// 最近のトレーニング実績に基づき、次回の目標を決めるルールベースのサービス。
class ProgressionService {
  /// ダンベル系は1kg、マシン系やレッグプレスは5kg、それ以外は2.5kgを増量幅の既定値にする。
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

  /// 対象種目の直近の完了セットを比較して、次回の目標を提案する。
  static ProgressionAdvice suggest({
    required String exerciseName,
    required String inputType,
    required List<WorkoutSession> history,
    required ProgressionSettings settings,
  }) {
    // 提案が無効、または回数範囲・増量幅の設定が不正なときは提案を出さない。
    if (!settings.enabled ||
        settings.minReps < 1 ||
        settings.maxReps < settings.minReps ||
        settings.incrementKg <= 0) {
      return const ProgressionAdvice(ProgressionKind.insufficient);
    }
    // セッションIDの重複を除き、対象種目に有効な完了セットがある最近5回までを集める。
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
    // 比較できる履歴が2回未満なら、根拠不足として目標を提示しない。
    if (sessions.length < 2) {
      return const ProgressionAdvice(ProgressionKind.insufficient);
    }
    final latest = sessions[0];
    final previous = sessions[1];
    // 時間種目は前々回以上なら5秒伸ばし、実績が下がったときは前回の最長時間を維持する。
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
    // 回数だけの種目では、前回の最多回数に1回を加える。
    if (inputType == 'reps_only') {
      return ProgressionAdvice(ProgressionKind.maintain, reps: latestBest + 1);
    }
    // 重量＋回数の種目は、前回の最大重量を基準にする。
    final workingWeight = latest
        .map((s) => s.weight)
        .reduce((a, b) => a > b ? a : b);
    if (workingWeight <= 0) {
      return const ProgressionAdvice(ProgressionKind.insufficient);
    }
    // 浮動小数点の差を考慮し、基準重量との差が0.01kg未満のセットを抽出する。
    final workingSets = latest
        .where((s) => (s.weight - workingWeight).abs() < .01)
        .toList();
    final priorSets = previous
        .where((s) => (s.weight - workingWeight).abs() < .01)
        .toList();
    // 直近2回とも基準重量で2セット以上実施し、その重量の全セットが目標回数の上限に達したか判定する。
    final bothAtTop =
        workingSets.length >= 2 &&
        priorSets.length >= 2 &&
        workingSets.every((s) => s.reps >= settings.maxReps) &&
        priorSets.every((s) => s.reps >= settings.maxReps);
    // 条件達成時は設定された重量を加え、次回は目標回数の下限から始める。
    if (bothAtTop) {
      return ProgressionAdvice(
        ProgressionKind.increase,
        weightKg: workingWeight + settings.incrementKg,
        reps: settings.minReps,
      );
    }
    // 同じセット数・重量の直近3回で総回数が連続して減少したら調整を提案する。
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
    // 維持時は前回の最多回数＋1回を、設定した目標範囲内に収める。
    return ProgressionAdvice(
      ProgressionKind.maintain,
      weightKg: workingWeight,
      reps: (latestBest + 1).clamp(settings.minReps, settings.maxReps),
    );
  }
}
