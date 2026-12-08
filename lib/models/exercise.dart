import 'workout_set.dart';

class Exercise {
  String name;
  List<WorkoutSet> sets;
  String inputType;

  Exercise({
    required this.name,
    required this.sets,
    this.inputType = 'weight_reps',
  });

  factory Exercise.fromJson(Map<String, dynamic> json) {
    return Exercise(
      name: json['name'],
      inputType: json['inputType']?.toString() ?? 'weight_reps',
      sets: (json['sets'] as List).map((e) => WorkoutSet.fromJson(e)).toList(),
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'name': name,
      'inputType': inputType,
      'sets': sets.map((e) => e.toJson()).toList(),
    };
  }
}
