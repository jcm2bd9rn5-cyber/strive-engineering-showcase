import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:strive_engineering_showcase/models/exercise.dart';
import 'package:strive_engineering_showcase/models/workout_session.dart';
import 'package:strive_engineering_showcase/models/workout_set.dart';
import 'package:strive_engineering_showcase/services/workout_history_service.dart';
import 'package:strive_engineering_showcase/services/workout_sync_service.dart';

// New showcase tests; these were not copied from the product repository.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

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

  test('merge keeps one session per ID and prefers unsynced local data', () {
    final cloud = session('same', status: 'synced');
    final local = session('same', status: 'failed', sets: 2);
    final merged = WorkoutSyncService.mergeHistory([local], [cloud]);
    expect(merged, hasLength(1));
    expect(merged.single.totalSets, 2);
    expect(merged.single.syncStatus, 'failed');
  });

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
