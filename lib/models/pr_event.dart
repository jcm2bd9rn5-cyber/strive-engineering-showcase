class PrEvent {
  final String id;
  final String exerciseName;
  final String type;
  final double oldValue;
  final double newValue;
  final String unit;
  final String sessionId;
  final DateTime createdAt;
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
