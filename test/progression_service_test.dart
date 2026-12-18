import 'package:flutter_test/flutter_test.dart';
import 'package:strive_engineering_showcase/models/exercise.dart';
import 'package:strive_engineering_showcase/models/workout_session.dart';
import 'package:strive_engineering_showcase/models/workout_set.dart';
import 'package:strive_engineering_showcase/services/progression_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

// 指定重量と回数の完了セットを持つ、比較用のワークアウト履歴を生成する。
WorkoutSession history(
  String id,
  int day,
  List<int> reps, {
  double weight = 60,
}) => WorkoutSession(
  id: id,
  date: DateTime(2026, 12, day),
  exercises: [
    Exercise(
      name: 'ベンチプレス',
      sets: reps
          .map((r) => WorkoutSet(weight: weight, reps: r, isDone: true))
          .toList(),
    ),
  ],
  totalVolume: 0,
  totalSets: 0,
  totalMinutes: 0,
);

// 次回目標の判定ルール、重量単位、種目ごとの設定保存を検証する。
void main() {
  const settings = ProgressionSettings();
  // 実績1回では比較ができないため、重量を提案しないこと。
  test('insufficient data does not invent a weight', () {
    final advice = ProgressionService.suggest(
      exerciseName: 'ベンチプレス',
      inputType: 'weight_reps',
      history: [
        history('one', 5, [12, 12, 12]),
      ],
      settings: settings,
    );
    expect(advice.kind, ProgressionKind.insufficient);
    expect(advice.weightKg, isNull);
  });
  // 回数の条件を達成していなければ、現在の重量を維持すること。
  test('holds weight while rep range is not reached', () {
    final advice = ProgressionService.suggest(
      exerciseName: 'ベンチプレス',
      inputType: 'weight_reps',
      history: [
        history('a', 5, [10, 9, 8]),
        history('b', 2, [9, 8, 8]),
      ],
      settings: settings,
    );
    expect(advice.kind, ProgressionKind.maintain);
    expect(advice.weightKg, 60);
  });
  // 連続2回で上限回数を達成した場合だけ重量を増やすこと。直近1回のみの達成では維持する。
  test('increases only after two sessions at top of range', () {
    final advice = ProgressionService.suggest(
      exerciseName: 'ベンチプレス',
      inputType: 'weight_reps',
      history: [
        history('a', 5, [12, 12, 12]),
        history('b', 2, [12, 12, 12]),
      ],
      settings: settings,
    );
    expect(advice.kind, ProgressionKind.increase);
    expect(advice.weightKg, 62.5);
    final once = ProgressionService.suggest(
      exerciseName: 'ベンチプレス',
      inputType: 'weight_reps',
      history: [
        history('a', 5, [12, 12, 12]),
        history('b', 2, [11, 11, 11]),
      ],
      settings: settings,
    );
    expect(once.kind, ProgressionKind.maintain);
  });
  // 同条件の3回の実績で総回数が連続して下がったとき、調整が提案されること。
  test('declining reps across three sessions suggests adjustment', () {
    final advice = ProgressionService.suggest(
      exerciseName: 'ベンチプレス',
      inputType: 'weight_reps',
      history: [
        history('a', 5, [8, 8]),
        history('b', 3, [10, 9]),
        history('c', 1, [12, 12]),
      ],
      settings: settings,
    );
    expect(advice.kind, ProgressionKind.adjust);
  });
  // 同じIDの履歴が重複していても1回と数え、比較用の2回には届かないこと。
  test('duplicate sessions and incomplete sets do not count', () {
    final duplicate = history('a', 5, [12, 12, 12]);
    final advice = ProgressionService.suggest(
      exerciseName: 'ベンチプレス',
      inputType: 'weight_reps',
      history: [duplicate, duplicate],
      settings: settings,
    );
    expect(advice.kind, ProgressionKind.insufficient);
  });
  // 回数のみの種目は回数、時間のみの種目は秒数で目標を返すこと。
  test('bodyweight and time activities have separate targets', () {
    WorkoutSession custom(String id, int day, String type, WorkoutSet set) =>
        WorkoutSession(
          id: id,
          date: DateTime(2026, 12, day),
          exercises: [
            Exercise(name: 'Custom', inputType: type, sets: [set]),
          ],
          totalVolume: 0,
          totalSets: 0,
          totalMinutes: 0,
        );
    final reps = ProgressionService.suggest(
      exerciseName: 'Custom',
      inputType: 'reps_only',
      history: [
        custom(
          'a',
          5,
          'reps_only',
          WorkoutSet(weight: 0, reps: 10, isDone: true),
        ),
        custom(
          'b',
          3,
          'reps_only',
          WorkoutSet(weight: 0, reps: 9, isDone: true),
        ),
      ],
      settings: settings,
    );
    expect(reps.reps, 11);
    expect(reps.weightKg, isNull);
    final time = ProgressionService.suggest(
      exerciseName: 'Custom',
      inputType: 'time_only',
      history: [
        custom(
          'a',
          5,
          'time_only',
          WorkoutSet(weight: 0, reps: 0, durationSeconds: 60, isDone: true),
        ),
        custom(
          'b',
          3,
          'time_only',
          WorkoutSet(weight: 0, reps: 0, durationSeconds: 55, isDone: true),
        ),
      ],
      settings: settings,
    );
    expect(time.seconds, 65);
  });
  // ポンド表示に変えても計算用の重量はkgで保持され、相互変換できること。
  test('pounds display converts while stored suggestion remains kilograms', () {
    const advice = ProgressionAdvice(
      ProgressionKind.increase,
      weightKg: 62.5,
      reps: 8,
    );
    expect(advice.label(true, WeightUnit.lb), contains('137.8lb'));
    expect(advice.weightKg, 62.5);
    expect(
      WeightUnit.lb.toKilograms(WeightUnit.lb.fromKilograms(60)),
      closeTo(60, 0.001),
    );
  });
  // 種目固有の目標回数・増量幅・単位が保存と復元を経ても保持されること。
  test('per-exercise settings persist locally', () async {
    SharedPreferences.setMockInitialValues({});
    await ProgressionSettingsStore.save({
      'ベンチプレス': const ProgressionSettings(
        minReps: 6,
        maxReps: 10,
        incrementKg: 1.25,
        unit: WeightUnit.lb,
      ),
    });
    final restored = await ProgressionSettingsStore.load();
    expect(restored['ベンチプレス']!.maxReps, 10);
    expect(restored['ベンチプレス']!.incrementKg, 1.25);
    expect(restored['ベンチプレス']!.unit, WeightUnit.lb);
  });
}
