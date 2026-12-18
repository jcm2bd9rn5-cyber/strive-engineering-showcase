import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/workout_session.dart';
import 'app_logger.dart';
import 'workout_history_service.dart';

/// クラウド保存の処理を外から注入するための関数型。テストでは疑似処理に置き換えられる。
typedef CloudWorkoutSaver = Future<void> Function(WorkoutSession session);

/// ローカル優先の保存、クラウドへの再試行、端末とクラウドの履歴統合を管理する。
class WorkoutSyncService {
  const WorkoutSyncService._();

  // 同期失敗の理由はユーザー単位の専用キーに保存する。
  static const String _failureReasonPrefix = 'workout_sync_failure_reasons_';

  /// ローカルとクラウドの履歴をセッションIDで統合し、重複を防ぐ。
  static List<WorkoutSession> mergeHistory(
    List<WorkoutSession> localHistory,
    List<WorkoutSession> cloudHistory,
  ) {
    final byId = <String, WorkoutSession>{};

    // まずクラウドの記録を同期済みとして登録する。
    for (final session in cloudHistory) {
      byId[session.id] = session.copyWith(syncStatus: 'synced');
    }

    // ローカルのみの記録や、競合時の優先条件を満たす記録を採用する。
    for (final session in localHistory) {
      final existing = byId[session.id];
      if (existing == null || _prefersLocal(session, existing)) {
        byId[session.id] = session;
      }
    }

    return byId.values.toList()..sort((a, b) => b.date.compareTo(a.date));
  }

  /// 新しい記録は最初に端末へ保存し、その後クラウドへ送信する。
  /// 戻り値はクラウド保存・同期処理の成功可否を表す。ローカルのみの保存はfalseになる。
  static Future<bool> saveLocalFirst({
    required WorkoutSession session,
    required bool canUseCloud,
    required CloudWorkoutSaver saveToCloud,
    String? userId,
  }) async {
    // クラウド送信前にpendingを端末に保存し、送信の失敗や中断後に再試行できるようにする。
    // ゲスト等のクラウドを利用しない場合は、ローカルでの保存完了をsyncedで表す。
    final localSession = session.copyWith(
      syncStatus: canUseCloud ? 'pending' : 'synced',
    );
    await WorkoutHistoryService.addSession(localSession, userId: userId);

    // クラウドを使わない場合、ここで処理を終了する。
    if (!canUseCloud) return false;

    try {
      // クラウド保存完了後にローカルの同じIDの記録をsyncedへ更新する。
      final syncedSession = session.copyWith(syncStatus: 'synced');
      await saveToCloud(syncedSession);
      await WorkoutHistoryService.addSession(syncedSession, userId: userId);
      await clearFailureReason(session.id, userId: userId);
      return true;
    } catch (error, stackTrace) {
      AppLogger.error(
        'Workout cloud save failed; local session kept as failed. '
        'sessionId=${session.id}, userId=${userId ?? 'current'}',
        error: error,
        stackTrace: stackTrace,
      );
      // 失敗時も記録を端末に残し、理由とfailed状態を保存して再試行に備える。
      await saveFailureReason(
        session.id,
        AppLogger.reason(error),
        userId: userId,
      );
      await WorkoutHistoryService.addSession(
        session.copyWith(syncStatus: 'failed'),
        userId: userId,
      );
      return false;
    }
  }

  /// pendingまたはfailedの記録だけを再送し、同期できた件数を返す。
  static Future<int> retryUnsyncedSessions({
    required List<WorkoutSession> history,
    required bool canUseCloud,
    required CloudWorkoutSaver saveToCloud,
    String? userId,
  }) async {
    if (!canUseCloud) return 0;

    var syncedCount = 0;

    for (final session in history) {
      // 同期済みのセッションは送信しない。
      if (!_needsSync(session)) continue;

      try {
        final syncedSession = session.copyWith(syncStatus: 'synced');
        await saveToCloud(syncedSession);
        await WorkoutHistoryService.addSession(syncedSession, userId: userId);
        await clearFailureReason(session.id, userId: userId);
        syncedCount++;
      } catch (error, stackTrace) {
        AppLogger.error(
          'Workout retry sync failed; session remains failed. '
          'sessionId=${session.id}, userId=${userId ?? 'current'}',
          error: error,
          stackTrace: stackTrace,
        );
        await saveFailureReason(
          session.id,
          AppLogger.reason(error),
          userId: userId,
        );
        await WorkoutHistoryService.addSession(
          session.copyWith(syncStatus: 'failed'),
          userId: userId,
        );
      }
    }

    return syncedCount;
  }

  /// 渡された履歴すべてをクラウドへ送信する。ゲスト履歴の移行などで利用できる。
  /// 1件ずつ処理し、例外が発生した記録はfailedに変更する。
  static Future<int> pushHistoryToCloud({
    required List<WorkoutSession> history,
    required bool canUseCloud,
    required CloudWorkoutSaver saveToCloud,
    String? userId,
  }) async {
    if (!canUseCloud) return 0;

    var syncedCount = 0;

    for (final session in history) {
      try {
        final syncedSession = session.copyWith(syncStatus: 'synced');
        await saveToCloud(syncedSession);
        await WorkoutHistoryService.addSession(syncedSession, userId: userId);
        await clearFailureReason(session.id, userId: userId);
        syncedCount++;
      } catch (error, stackTrace) {
        AppLogger.error(
          'Workout push to cloud failed; session marked failed. '
          'sessionId=${session.id}, userId=${userId ?? 'current'}',
          error: error,
          stackTrace: stackTrace,
        );
        await saveFailureReason(
          session.id,
          AppLogger.reason(error),
          userId: userId,
        );
        await WorkoutHistoryService.addSession(
          session.copyWith(syncStatus: 'failed'),
          userId: userId,
        );
      }
    }

    return syncedCount;
  }

  /// セッションIDと失敗理由の対応を端末内に保存する。
  static Future<void> saveFailureReason(
    String sessionId,
    String reason, {
    String? userId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final reasons = await loadFailureReasons(userId: userId);
    reasons[sessionId] = reason;
    await prefs.setString(_reasonKey(userId), jsonEncode(reasons));
  }

  /// 保存済みの失敗理由を取得する。破損したメタデータは無視する。
  static Future<Map<String, String>> loadFailureReasons({
    String? userId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_reasonKey(userId));
    if (raw == null || raw.trim().isEmpty) return {};

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map) return {};
      return decoded.map(
        (key, value) => MapEntry(key.toString(), value.toString()),
      );
    } catch (error, stackTrace) {
      AppLogger.warning(
        'Could not read sync failure reasons; ignoring corrupt metadata.',
        error: error,
        stackTrace: stackTrace,
      );
      return {};
    }
  }

  /// 指定したセッションだけの失敗理由を取得する。記録がなければnullを返す。
  static Future<String?> failureReasonFor(
    String sessionId, {
    String? userId,
  }) async {
    final reasons = await loadFailureReasons(userId: userId);
    return reasons[sessionId];
  }

  /// 同期成功時などに、そのセッションの古いエラー情報を消去する。
  static Future<void> clearFailureReason(
    String sessionId, {
    String? userId,
  }) async {
    final prefs = await SharedPreferences.getInstance();
    final reasons = await loadFailureReasons(userId: userId);
    if (!reasons.containsKey(sessionId)) return;
    reasons.remove(sessionId);
    await prefs.setString(_reasonKey(userId), jsonEncode(reasons));
  }

  // 理由メタデータの保存先をユーザーIDで区別する。
  static String _reasonKey(String? userId) {
    return '$_failureReasonPrefix${userId ?? 'current'}';
  }

  // 同じIDが両方にある場合、未同期で日付が同等以上、種目・セット数が多い、
  // クラウド側にない完了時刻がある、または日付が新しいローカル記録を優先する簡易ルール。
  static bool _prefersLocal(WorkoutSession local, WorkoutSession existing) {
    if (_needsSync(local) && !local.date.isBefore(existing.date)) {
      return true;
    }
    if (local.exercises.length > existing.exercises.length) return true;
    if (local.totalSets > existing.totalSets) return true;
    if (local.endedAt != null && existing.endedAt == null) return true;
    return local.date.isAfter(existing.date);
  }

  // 未同期のまま中断された記録も、明示的に失敗した記録も再試行対象に含める。
  static bool _needsSync(WorkoutSession session) {
    return session.syncStatus == 'pending' || session.syncStatus == 'failed';
  }
}
