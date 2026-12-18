import 'workout_set.dart';

/// ワークアウト中の1種目。種目名、各セット、入力方式をまとめて保持する。
class Exercise {
  String name;
  List<WorkoutSet> sets;

  /// 重量＋回数 (weight_reps)、回数のみ (reps_only)、時間のみ (time_only) の区別。
  String inputType;

  Exercise({
    required this.name,
    required this.sets,
    this.inputType = 'weight_reps',
  });

  /// 保存済みデータから復元する。旧データの入力方式は重量＋回数として扱う。
  factory Exercise.fromJson(Map<String, dynamic> json) {
    return Exercise(
      name: json['name'],
      inputType: json['inputType']?.toString() ?? 'weight_reps',
      sets: (json['sets'] as List).map((e) => WorkoutSet.fromJson(e)).toList(),
    );
  }

  /// ネストしたセットもJSON用のMapに変換し、まとめて保存できる形にする。
  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'inputType': inputType,
      'sets': sets.map((e) => e.toJson()).toList(),
    };
  }
}
