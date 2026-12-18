import 'exercise.dart';

/// 1回のワークアウト全体を表す保存モデル。ローカルとFirestoreで共通して使用する。
class WorkoutSession {
  /// 同一セッションを特定するID。同じ日に複数のワークアウトを記録できる。
  final String id;
  final DateTime date;
  // セットの詳細と、一覧・集計に使う保存済みの合計値。
  final List<Exercise> exercises;
  final double totalVolume;
  final int totalSets;
  final int totalMinutes;
  // 記録開始・終了時刻と休憩タイマーの状態。旧データでは時刻がnullになる場合もある。
  final DateTime? startedAt;
  final DateTime? endedAt;
  final DateTime? restStartedAt;
  final DateTime? restEndAt;
  final int restDurationSeconds;

  /// 保存・同期の状態。pending（未同期）、failed（失敗）、synced（同期完了またはローカルのみ）。
  final String syncStatus;

  WorkoutSession({
    required this.id,
    required this.date,
    required this.exercises,
    required this.totalVolume,
    required this.totalSets,
    required this.totalMinutes,
    this.startedAt,
    this.endedAt,
    this.restStartedAt,
    this.restEndAt,
    this.restDurationSeconds = 0,
    this.syncStatus = 'synced',
  });

  /// 指定項目だけを変更した新しいセッションを作る。
  /// nullで渡した項目は元の値を引き継ぐため、nullableな項目をnullに戻す用途には使えない。
  WorkoutSession copyWith({
    String? id,
    DateTime? date,
    List<Exercise>? exercises,
    double? totalVolume,
    int? totalSets,
    int? totalMinutes,
    DateTime? startedAt,
    DateTime? endedAt,
    DateTime? restStartedAt,
    DateTime? restEndAt,
    int? restDurationSeconds,
    String? syncStatus,
  }) {
    return WorkoutSession(
      id: id ?? this.id,
      date: date ?? this.date,
      exercises: exercises ?? this.exercises,
      totalVolume: totalVolume ?? this.totalVolume,
      totalSets: totalSets ?? this.totalSets,
      totalMinutes: totalMinutes ?? this.totalMinutes,
      startedAt: startedAt ?? this.startedAt,
      endedAt: endedAt ?? this.endedAt,
      restStartedAt: restStartedAt ?? this.restStartedAt,
      restEndAt: restEndAt ?? this.restEndAt,
      restDurationSeconds: restDurationSeconds ?? this.restDurationSeconds,
      syncStatus: syncStatus ?? this.syncStatus,
    );
  }

  /// 種目を再帰的に変換し、日時はISO 8601形式の文字列として保存する。
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'date': date.toIso8601String(),
      'exercises': exercises.map((e) => e.toJson()).toList(),
      'totalVolume': totalVolume,
      'totalSets': totalSets,
      'totalMinutes': totalMinutes,
      'startedAt': startedAt?.toIso8601String(),
      'endedAt': endedAt?.toIso8601String(),
      'restStartedAt': restStartedAt?.toIso8601String(),
      'restEndAt': restEndAt?.toIso8601String(),
      'restDurationSeconds': restDurationSeconds,
      'syncStatus': syncStatus,
    };
  }

  /// JSONからセッションを復元する。旧形式で欠けているデータにも既定値を適用する。
  factory WorkoutSession.fromJson(Map<String, dynamic> json) {
    return WorkoutSession(
      // 旧形式にID・日時がなければ現在時刻を利用する。
      id:
          json['id']?.toString() ??
          DateTime.now().millisecondsSinceEpoch.toString(),
      date: json['date'] == null
          ? DateTime.now()
          : DateTime.tryParse(json['date'].toString()) ?? DateTime.now(),
      exercises: json['exercises'] == null
          ? []
          : (json['exercises'] as List)
                .map((e) => Exercise.fromJson(e as Map<String, dynamic>))
                .toList(),
      // JSONの数値はintとdoubleの両方を受け付ける。
      totalVolume: (json['totalVolume'] as num?)?.toDouble() ?? 0,
      totalSets: (json['totalSets'] as num?)?.toInt() ?? 0,
      totalMinutes: (json['totalMinutes'] as num?)?.toInt() ?? 0,
      startedAt: json['startedAt'] == null
          ? null
          : DateTime.tryParse(json['startedAt'].toString()),
      endedAt: json['endedAt'] == null
          ? null
          : DateTime.tryParse(json['endedAt'].toString()),
      restStartedAt: json['restStartedAt'] == null
          ? null
          : DateTime.tryParse(json['restStartedAt'].toString()),
      restEndAt: json['restEndAt'] == null
          ? null
          : DateTime.tryParse(json['restEndAt'].toString()),
      restDurationSeconds: (json['restDurationSeconds'] as num?)?.toInt() ?? 0,
      // 同期機能追加前の記録はsyncedとして読み込む。
      syncStatus: json['syncStatus']?.toString() ?? 'synced',
    );
  }
}
