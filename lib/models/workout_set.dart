/// 1セット分のトレーニング記録。記録画面で編集される重量・回数などを保持する。
class WorkoutSet {
  // 重量はkg、時間は秒で保持する。
  double weight;
  int reps;
  int durationSeconds;

  /// 実施済みかどうか。多くの分析処理では未完了セットを計算から除外する。
  bool isDone;
  String memo;

  /// 通常セットなど、セットの種別を表す保存用の値。
  String setType;

  WorkoutSet({
    required this.weight,
    required this.reps,
    this.durationSeconds = 0,
    this.isDone = false,
    this.memo = '',
    this.setType = 'normal',
  });

  /// このセットの総負荷量（kg × 回数）。完了判定は呼び出し側が行う。
  double get volume {
    return weight * reps;
  }

  /// Epley式で推定する1回最大挙上重量。回数が0以下なら計算しない。
  double get estimated1RM {
    if (reps <= 0) return 0;
    return weight * (1 + reps / 30);
  }

  /// 保存先へ渡すため、各フィールドをJSONに変換できる形式にする。
  Map<String, dynamic> toJson() {
    return {
      'weight': weight,
      'reps': reps,
      'durationSeconds': durationSeconds,
      'isDone': isDone,
      'memo': memo,
      'setType': setType,
    };
  }

  /// 保存形式の数値型を統一し、旧データにない項目には既定値を入れる。
  factory WorkoutSet.fromJson(Map<String, dynamic> json) {
    return WorkoutSet(
      weight: (json['weight'] as num?)?.toDouble() ?? 0,
      reps: (json['reps'] as num?)?.toInt() ?? 0,
      durationSeconds: (json['durationSeconds'] as num?)?.toInt() ?? 0,
      isDone: json['isDone'] == true,
      memo: json['memo']?.toString() ?? '',
      setType: json['setType']?.toString() ?? 'normal',
    );
  }
}
