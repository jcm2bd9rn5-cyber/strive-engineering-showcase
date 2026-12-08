import 'exercise.dart';

class WorkoutSession {
  final String id;
  final DateTime date;
  final List<Exercise> exercises;
  final double totalVolume;
  final int totalSets;
  final int totalMinutes;
  final DateTime? startedAt;
  final DateTime? endedAt;
  final DateTime? restStartedAt;
  final DateTime? restEndAt;
  final int restDurationSeconds;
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

  factory WorkoutSession.fromJson(Map<String, dynamic> json) {
    return WorkoutSession(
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
      syncStatus: json['syncStatus']?.toString() ?? 'synced',
    );
  }
}
