import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:strive_engineering_showcase/models/exercise.dart';
import 'package:strive_engineering_showcase/models/workout_session.dart';
import 'package:strive_engineering_showcase/models/workout_set.dart';
import 'package:strive_engineering_showcase/services/workout_history_service.dart';
import 'package:strive_engineering_showcase/services/workout_sync_service.dart';

// 公開リポジトリ向けに追加した、履歴の重複統合と再試行に関する検証。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // 実ストレージに依存せず、テストごとに保存内容を初期化する。
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // 同期状態や完了セット数の違いを用意するための共通テストデータ。
  WorkoutSession session(String id, {String status = 'pending', int sets = 1}) {
    return WorkoutSession(
      id: id,
      date: DateTime(2026, 12, 8),
      exercises: [
        Exercise(
          name: 'Squat',
          sets: List.generate(
            sets,
            (_) => WorkoutSet(weight: 60, reps: 8, isDone: true),
          ),
        ),
      ],
      totalVolume: 480.0 * sets,
      totalSets: sets,
      totalMinutes: 20,
      syncStatus: status,
    );
  }

  // 同じIDがクラウドと端末に存在するとき、失敗状態のローカル編集内容が残ること。
  test('merge keeps one session per ID and prefers unsynced local data', () {
    final cloud = session('same', status: 'synced');
    final local = session('same', status: 'failed', sets: 2);
    final merged = WorkoutSyncService.mergeHistory([local], [cloud]);
    expect(merged, hasLength(1));
    expect(merged.single.totalSets, 2);
    expect(merged.single.syncStatus, 'failed');
  });

  // 一度同期に成功したセッションは、最新の履歴を再読み込みした後の再試行対象にならないこと。
  test(
    'retry invokes cloud saver once per unsynced ID and is repeatable',
    () async {
      final item = session('retry-once');
      await WorkoutHistoryService.addSession(item, userId: 'fixture');
      final savedIds = <String>[];
      Future<void> cloudSaver(WorkoutSession value) async {
        savedIds.add(value.id);
      }

      final first = await WorkoutSyncService.retryUnsyncedSessions(
        history: await WorkoutHistoryService.loadHistory(userId: 'fixture'),
        canUseCloud: true,
        userId: 'fixture',
        saveToCloud: cloudSaver,
      );
      // 保存状態がsyncedに更新された後、再び同じ処理を実行して余分な送信がないか確かめる。
      final second = await WorkoutSyncService.retryUnsyncedSessions(
        history: await WorkoutHistoryService.loadHistory(userId: 'fixture'),
        canUseCloud: true,
        userId: 'fixture',
        saveToCloud: cloudSaver,
      );
      expect((first, second), (1, 0));
      expect(savedIds, ['retry-once']);
    },
  );
}
