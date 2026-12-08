class WorkoutSet {
  double weight;
  int reps;
  int durationSeconds;
  bool isDone;
  String memo;
  String setType;

  WorkoutSet({
    required this.weight,
    required this.reps,
    this.durationSeconds = 0,
    this.isDone = false,
    this.memo = '',
    this.setType = 'normal',
  });

  double get volume {
    return weight * reps;
  }

  double get estimated1RM {
    if (reps <= 0) return 0;
    return weight * (1 + reps / 30);
  }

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
