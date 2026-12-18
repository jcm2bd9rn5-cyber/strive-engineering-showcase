/// PR（Personal Record / 自己ベスト）の更新1件を表す履歴モデル。
class PrEvent {
  // イベントIDは重複排除に、種目名とtypeは更新内容の識別に使う。
  final String id;
  final String exerciseName;
  final String type;
  // 更新前後の値とその単位（kgなど）。
  final double oldValue;
  final double newValue;
  final String unit;
  // 更新のきっかけとなったセッションを紐づける。
  final String sessionId;
  final DateTime createdAt;

  /// 日付単位で扱うために別途保存する日付キー。
  final String createdAtDateKey;

  const PrEvent({
    required this.id,
    required this.exerciseName,
    required this.type,
    required this.oldValue,
    required this.newValue,
    required this.unit,
    required this.sessionId,
    required this.createdAt,
    required this.createdAtDateKey,
  });

  /// 履歴の保存用Mapへ変換する。日時はISO 8601形式を使用する。
  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'exerciseName': exerciseName,
      'type': type,
      'oldValue': oldValue,
      'newValue': newValue,
      'unit': unit,
      'sessionId': sessionId,
      'createdAt': createdAt.toIso8601String(),
      'createdAtDateKey': createdAtDateKey,
    };
  }

  /// 保存済みデータから復元し、項目の欠落や日時の解析失敗には既定値を適用する。
  factory PrEvent.fromJson(Map<String, dynamic> json) {
    return PrEvent(
      id: json['id']?.toString() ?? '',
      exerciseName: json['exerciseName']?.toString() ?? '',
      type: json['type']?.toString() ?? 'maxWeight',
      oldValue: (json['oldValue'] as num?)?.toDouble() ?? 0,
      newValue: (json['newValue'] as num?)?.toDouble() ?? 0,
      unit: json['unit']?.toString() ?? '',
      sessionId: json['sessionId']?.toString() ?? '',
      createdAt:
          DateTime.tryParse(json['createdAt']?.toString() ?? '') ??
          DateTime.now(),
      createdAtDateKey: json['createdAtDateKey']?.toString() ?? '',
    );
  }
}
