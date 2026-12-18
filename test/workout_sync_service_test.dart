import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:strive_engineering_showcase/models/exercise.dart';
import 'package:strive_engineering_showcase/models/workout_session.dart';
import 'package:strive_engineering_showcase/models/workout_set.dart';
import 'package:strive_engineering_showcase/services/workout_history_service.dart';
import 'package:strive_engineering_showcase/services/workout_sync_service.dart';

// 製品から抜粋した保存・同期・履歴移行のテスト。UIや認証画面のテストは含めていない。
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // テスト用のローカルストレージを毎回空にして、実端末のデータに依存せず検証する。
  setUp(() => SharedPreferences.setMockInitialValues({}));

  // 疑似クラウド保存が成功すると、クラウドへ渡した記録と端末の両方がsyncedになること。
  test('workout save success stores a synced local session', () async {
    final savedToCloud = <WorkoutSession>[];
    final session = _session(id: 'success-1', syncStatus: 'pending');

    final synced = await WorkoutSyncService.saveLocalFirst(
      session: session,
      canUseCloud: true,
      userId: 'user_a',
      saveToCloud: (session) async {
        savedToCloud.add(session);
      },
    );

    final history = await WorkoutHistoryService.loadHistory(userId: 'user_a');

    expect(synced, isTrue);
    expect(savedToCloud, hasLength(1));
    expect(savedToCloud.single.syncStatus, 'synced');
    expect(history, hasLength(1));
    expect(history.single.id, 'success-1');
    expect(history.single.syncStatus, 'synced');
  });

  // クラウド側で例外が起きても、ワークアウト本体と失敗理由が端末に残ること。
  test('Firestore failure keeps the workout locally as failed', () async {
    final session = _session(id: 'fail-1', syncStatus: 'pending');

    final synced = await WorkoutSyncService.saveLocalFirst(
      session: session,
      canUseCloud: true,
      userId: 'user_a',
      saveToCloud: (_) async {
        throw StateError('firestore unavailable');
      },
    );

    final history = await WorkoutHistoryService.loadHistory(userId: 'user_a');

    expect(synced, isFalse);
    expect(history, hasLength(1));
    expect(history.single.id, 'fail-1');
    expect(history.single.syncStatus, 'failed');
    expect(
      await WorkoutSyncService.failureReasonFor('fail-1', userId: 'user_a'),
      contains('firestore unavailable'),
    );
  });

  // 未同期のまま再読み込みしても、pending状態が保持されること。
  test('pending session remains after reload until retry succeeds', () async {
    final session = _session(id: 'pending-1', syncStatus: 'pending');
    await WorkoutHistoryService.addSession(session, userId: 'user_a');

    final firstLoad = await WorkoutHistoryService.loadHistory(userId: 'user_a');
    final secondLoad = await WorkoutHistoryService.loadHistory(
      userId: 'user_a',
    );

    expect(firstLoad.single.syncStatus, 'pending');
    expect(secondLoad.single.syncStatus, 'pending');
  });

  // pendingとfailedを再送し、成功後はsyncedへ移行して古い失敗理由が消えること。
  test('retry sync changes pending and failed sessions to synced', () async {
    final pending = _session(id: 'pending-1', syncStatus: 'pending');
    final failed = _session(id: 'failed-1', syncStatus: 'failed');
    await WorkoutHistoryService.saveHistory([
      pending,
      failed,
    ], userId: 'user_a');

    final cloudSavedIds = <String>[];
    final syncedCount = await WorkoutSyncService.retryUnsyncedSessions(
      history: await WorkoutHistoryService.loadHistory(userId: 'user_a'),
      canUseCloud: true,
      userId: 'user_a',
      saveToCloud: (session) async {
        cloudSavedIds.add(session.id);
      },
    );

    final history = await WorkoutHistoryService.loadHistory(userId: 'user_a');

    expect(syncedCount, 2);
    expect(cloudSavedIds, unorderedEquals(['pending-1', 'failed-1']));
    expect(
      history.map((session) => session.syncStatus),
      everyElement('synced'),
    );
    expect(
      await WorkoutSyncService.failureReasonFor('failed-1', userId: 'user_a'),
      isNull,
    );
  });

  // 失敗理由が共有されるワークアウトJSONとは別の保存キーに保持されること。
  test('sync failure reason is stored separately from workout JSON', () async {
    final session = _session(id: 'reason-1', syncStatus: 'pending');

    await WorkoutSyncService.saveLocalFirst(
      session: session,
      canUseCloud: true,
      userId: 'user_a',
      saveToCloud: (_) async {
        throw StateError('permission-denied: rules rejected write');
      },
    );

    final prefs = await SharedPreferences.getInstance();
    final rawHistory = prefs.getString('workout_history_user_a')!;
    final decodedHistory = jsonDecode(rawHistory) as List<dynamic>;
    final rawReasons = prefs.getString('workout_sync_failure_reasons_user_a')!;

    expect(decodedHistory.single, isNot(contains('syncFailureReason')));
    expect(rawReasons, contains('permission-denied'));
  });

  // ゲストとアカウントの履歴を統合しても、異なるIDの記録は両方残ること。
  test(
    'guest and signed-in histories merge without losing local records',
    () async {
      final guest = _session(id: 'guest-1', syncStatus: 'synced');
      final account = _session(id: 'account-1', syncStatus: 'synced');

      final merged = WorkoutSyncService.mergeHistory([guest], [account]);

      expect(
        merged.map((session) => session.id),
        containsAll(['guest-1', 'account-1']),
      );
    },
  );

  // ローカル用とログイン用の保存キーで、それぞれの記録を独立して読み込めること。
  test('logout does not delete the local demo history', () async {
    await WorkoutHistoryService.saveHistory([
      _session(id: 'guest-kept', syncStatus: 'synced'),
    ], userId: 'local_demo_user');
    await WorkoutHistoryService.saveHistory([
      _session(id: 'account-kept', syncStatus: 'synced'),
    ], userId: 'signed_in_user');

    final afterLogout = await WorkoutHistoryService.loadHistory(
      userId: 'local_demo_user',
    );
    final accountHistory = await WorkoutHistoryService.loadHistory(
      userId: 'signed_in_user',
    );

    expect(afterLogout.map((session) => session.id), contains('guest-kept'));
    expect(
      accountHistory.map((session) => session.id),
      contains('account-kept'),
    );
  });

  // 再ログイン時の履歴統合後も、元のゲスト履歴を独立して保持できること。
  test(
    'relogin merge keeps guest and account records scoped by user',
    () async {
      final guest = _session(id: 'guest-after-logout', syncStatus: 'synced');
      final account = _session(
        id: 'account-after-relogin',
        syncStatus: 'synced',
      );
      await WorkoutHistoryService.saveHistory([
        guest,
      ], userId: 'local_demo_user');
      await WorkoutHistoryService.saveHistory([
        account,
      ], userId: 'signed_in_user');

      final merged = WorkoutSyncService.mergeHistory(
        await WorkoutHistoryService.loadHistory(userId: 'local_demo_user'),
        await WorkoutHistoryService.loadHistory(userId: 'signed_in_user'),
      );
      await WorkoutHistoryService.saveHistory(merged, userId: 'signed_in_user');

      final signedInHistory = await WorkoutHistoryService.loadHistory(
        userId: 'signed_in_user',
      );
      final guestHistory = await WorkoutHistoryService.loadHistory(
        userId: 'local_demo_user',
      );

      expect(
        signedInHistory.map((session) => session.id),
        containsAll(['guest-after-logout', 'account-after-relogin']),
      );
      expect(
        guestHistory.map((session) => session.id),
        contains('guest-after-logout'),
      );
    },
  );

  // ユーザー単位の保存キーが存在しない旧データを読み込み、ローカル用キーへ移行できること。
  test(
    'legacy unscoped workout history migrates for local demo user',
    () async {
      SharedPreferences.setMockInitialValues({
        'workout_history': jsonEncode([
          _legacyWorkoutJson(id: 'legacy-unscoped'),
        ]),
      });

      final history = await WorkoutHistoryService.loadHistory(
        userId: 'local_demo_user',
      );
      final prefs = await SharedPreferences.getInstance();

      expect(history, hasLength(1));
      expect(history.single.id, 'legacy-unscoped');
      expect(history.single.syncStatus, 'synced');
      expect(prefs.getString('workout_history_local_demo_user'), isNotNull);
    },
  );

  // 新しい同期・タイマー・セット情報を持たない旧JSONでも、既定値が設定されて復元できること。
  test(
    'legacy workout JSON missing newer fields keeps safe defaults',
    () async {
      final session = WorkoutSession.fromJson(
        _legacyWorkoutJson(id: 'legacy-session'),
      );

      expect(session.id, 'legacy-session');
      expect(session.syncStatus, 'synced');
      expect(session.startedAt, isNull);
      expect(session.endedAt, isNull);
      expect(session.restStartedAt, isNull);
      expect(session.restEndAt, isNull);
      expect(session.restDurationSeconds, 0);
      expect(session.exercises.single.inputType, 'weight_reps');
      expect(session.exercises.single.sets.single.durationSeconds, 0);
      expect(session.exercises.single.sets.single.memo, '');
      expect(session.exercises.single.sets.single.setType, 'normal');
    },
  );
}

// 同期状態・開始終了・休憩などを変更できる共通テストデータの生成処理。
WorkoutSession _session({
  required String id,
  required String syncStatus,
  DateTime? endedAt,
  bool isDraft = false,
  DateTime? restStartedAt,
  DateTime? restEndAt,
  int restDurationSeconds = 0,
  bool setDone = true,
}) {
  final date = DateTime(2026, 5, 14);
  return WorkoutSession(
    id: id,
    date: date,
    exercises: [
      Exercise(
        name: 'Bench Press',
        sets: [WorkoutSet(weight: 80, reps: 5, isDone: setDone)],
      ),
    ],
    totalVolume: 400,
    totalSets: 1,
    totalMinutes: 12,
    startedAt: DateTime(2026, 5, 14, 10),
    endedAt: isDraft ? null : endedAt ?? DateTime(2026, 5, 14, 10, 12),
    restStartedAt: restStartedAt,
    restEndAt: restEndAt,
    restDurationSeconds: restDurationSeconds,
    syncStatus: syncStatus,
  );
}

// 旧バージョンの保存形式を再現し、後方互換性の確認に利用する。
Map<String, dynamic> _legacyWorkoutJson({required String id}) {
  return {
    'id': id,
    'date': '2026-05-14T00:00:00.000',
    'exercises': [
      {
        'name': 'Bench Press',
        'sets': [
          {'weight': 80, 'reps': 5, 'isDone': true},
        ],
      },
    ],
    'totalVolume': 400,
    'totalSets': 1,
    'totalMinutes': 12,
  };
}
