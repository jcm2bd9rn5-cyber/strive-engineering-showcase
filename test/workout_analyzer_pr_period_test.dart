import 'package:flutter_test/flutter_test.dart';
import 'package:strive_engineering_showcase/models/exercise.dart';
import 'package:strive_engineering_showcase/models/workout_session.dart';
import 'package:strive_engineering_showcase/models/workout_set.dart';
import 'package:strive_engineering_showcase/services/workout_analyzer.dart';

// PRの期間指定が全期間の集計に誤ってフォールバックしないことを検証する。
void main() {
  // 過去のPRがあっても、今月のセッションがなければ月間PRは0件になること。
  test('empty current month does not inherit all-time PR count', () {
    final old = WorkoutSession(
      id: 'old',
      date: DateTime(2020, 1, 1),
      exercises: [
        Exercise(
          name: 'Bench Press',
          sets: [WorkoutSet(weight: 60, reps: 5, isDone: true)],
        ),
      ],
      totalVolume: 300,
      totalSets: 1,
      totalMinutes: 20,
    );
    final analyzer = WorkoutAnalyzer([old]);
    expect(analyzer.prCount(), greaterThan(0));
    expect(analyzer.prCount(period: 'month'), 0);
  });
}
