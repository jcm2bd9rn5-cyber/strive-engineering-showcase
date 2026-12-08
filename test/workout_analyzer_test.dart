import 'package:flutter_test/flutter_test.dart';

import 'package:strive_engineering_showcase/models/workout_session.dart';
import 'package:strive_engineering_showcase/services/workout_analyzer.dart';

void main() {
  test('future sessions are excluded from every analyzer metric', () {
    final now = DateTime.now();
    final currentMonthPast = DateTime(now.year, now.month, 1);
    final todayPast = WorkoutSession(
      id: 'today-past',
      date: now.subtract(const Duration(minutes: 1)),
      exercises: const [],
      totalVolume: 50,
      totalSets: 1,
      totalMinutes: 10,
    );
    final past = WorkoutSession(
      id: 'past',
      date: currentMonthPast.isBefore(now)
          ? currentMonthPast
          : now.subtract(const Duration(minutes: 2)),
      exercises: const [],
      totalVolume: 100,
      totalSets: 2,
      totalMinutes: 20,
    );
    final future = WorkoutSession(
      id: 'future',
      date: now.add(const Duration(days: 1)),
      exercises: const [],
      totalVolume: 9999,
      totalSets: 99,
      totalMinutes: 999,
    );

    final analyzer = WorkoutAnalyzer([past, future]);

    final withToday = WorkoutAnalyzer([past, todayPast, future]);
    expect(withToday.history.map((session) => session.id), [
      'past',
      'today-past',
    ]);
    expect(withToday.totalVolume(), 150);
    expect(withToday.workoutCount(), 2);
    expect(withToday.monthlyVolume(), 150);
    expect(withToday.monthlyWorkoutMinutes(), 30);
    expect(analyzer.history.map((session) => session.id), ['past']);
  });

  test('a new analyzer snapshot includes a session after midnight', () {
    final beforeMidnight = DateTime(2026, 8, 7, 23, 59);
    final afterMidnight = DateTime(2026, 8, 8, 0, 1);
    final session = WorkoutSession(
      id: 'midnight',
      date: DateTime(2026, 8, 8, 0, 0),
      exercises: const [],
      totalVolume: 25,
      totalSets: 1,
      totalMinutes: 5,
    );

    expect(
      WorkoutAnalyzer.forTesting([session], beforeMidnight).history,
      isEmpty,
    );
    expect(
      WorkoutAnalyzer.forTesting([session], afterMidnight).history,
      hasLength(1),
    );
  });
}
