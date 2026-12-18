import 'package:flutter_test/flutter_test.dart';
import 'package:strive_engineering_showcase/models/exercise.dart';
import 'package:strive_engineering_showcase/models/workout_session.dart';
import 'package:strive_engineering_showcase/models/workout_set.dart';
import 'package:strive_engineering_showcase/services/strive_score_service.dart';

// 完了セットと、集計対象外となる予定セットを含む比較用のワークアウトを生成する。
WorkoutSession workout(String id, DateTime date, double weight) =>
    WorkoutSession(
      id: id,
      date: date,
      exercises: [
        Exercise(
          name: 'ベンチプレス',
          sets: [
            WorkoutSet(weight: weight, reps: 8, isDone: true),
            WorkoutSet(weight: 200, reps: 8), // 未完了の予定セットは集計対象外。
          ],
        ),
      ],
      totalVolume: 0,
      totalSets: 0,
      totalMinutes: 20,
    );

// STRIVE SCOREの比較期間、計算範囲、重複排除、再計算を検証する。
void main() {
  // 比較期間が毎回変わらないように基準日を固定する。
  final now = DateTime(2026, 12, 5, 12);
  // 比較対象となる期間の履歴が不足している場合、スコアが算出されないこと。
  test('insufficient comparison history has no score', () {
    expect(
      StriveScoreService.calculate([
        workout('a', DateTime(2026, 12, 5), 60),
      ], now: now),
      isNull,
    );
  });
  // スコアが0〜100の範囲にあり、計算バージョン・内訳・向上種目・週次推移が取得できること。
  test('score is bounded, versioned and based on personal progress', () {
    final history = [
      workout('current1', DateTime(2026, 12, 5), 65),
      workout('current2', DateTime(2026, 11, 25), 64),
      workout('previous1', DateTime(2026, 11, 1), 60),
      workout('previous2', DateTime(2026, 10, 20), 60),
    ];
    final result = StriveScoreService.calculate(history, now: now)!;
    expect(result.version, 1);
    expect(result.value, inInclusiveRange(0, 100));
    expect(result.improvedExercises, contains('ベンチプレス'));
    expect(
      result.components.keys,
      containsAll(['strength', 'consistency', 'volume', 'pr']),
    );
    expect(result.weeklyValues.length, 4);
  });
  // 同一セッションの重複が比較期間の最低件数を水増ししないこと。
  test('duplicate session ID and incomplete sets cannot inflate score', () {
    final same = workout('a', DateTime(2026, 12, 5), 60);
    final history = [
      same,
      same,
      workout('p1', DateTime(2026, 11, 1), 60),
      workout('p2', DateTime(2026, 10, 20), 60),
    ];
    expect(StriveScoreService.calculate(history, now: now), isNull);
  });
  // 直近に休養日があっても、28日間の比較条件が満たされれば評価が残ること。
  test('rest days do not erase a 28-day score', () {
    final history = [
      workout('c1', DateTime(2026, 11, 22), 65),
      workout('c2', DateTime(2026, 11, 18), 65),
      workout('p1', DateTime(2026, 11, 1), 60),
      workout('p2', DateTime(2026, 10, 22), 60),
    ];
    final result = StriveScoreService.calculate(history, now: now);
    expect(result, isNotNull);
    expect(result!.components['consistency'], greaterThan(0));
  });
  // 保存したセットを編集したら、その新しい値からスコアが再計算されること。
  test(
    'editing a completed record recalculates rather than keeping a stale score',
    () {
      final history = [
        workout('c1', DateTime(2026, 12, 5), 65),
        workout('c2', DateTime(2026, 11, 25), 65),
        workout('p1', DateTime(2026, 11, 1), 60),
        workout('p2', DateTime(2026, 10, 20), 60),
      ];
      final original = StriveScoreService.calculate(history, now: now)!.value;
      history[0].exercises.first.sets.first.weight = 50;
      history[1].exercises.first.sets.first.weight = 50;
      final edited = StriveScoreService.calculate(history, now: now)!.value;
      expect(edited, lessThan(original));
    },
  );
}
