import 'package:flutter_test/flutter_test.dart';

import 'package:strive_engineering_showcase/models/workout_session.dart';
import 'package:strive_engineering_showcase/services/workout_analyzer.dart';

// 分析対象の日時境界と、未来のセッションを除外する処理の回帰テスト。
void main() {
  // 過去・現在日の実績と大きな数値の未来記録を用意し、集計に未来の値が混入しないことを確かめる。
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

    // 当日の有効な記録を追加し、件数・ボリューム・月間時間の値を確認する。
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

  // 日付が変わる前後を固定時刻で再現し、新しい分析インスタンスで対象記録が切り替わること。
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
