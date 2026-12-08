import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/workout_session.dart';
import 'app_logger.dart';
import 'workout_history_service.dart';

typedef CloudWorkoutSaver = Future<void> Function(WorkoutSession session);

class WorkoutSyncService {
  const WorkoutSyncService._();

  static const String _failureReasonPrefix = 'workout_sync_failure_reasons_';

  static List<WorkoutSession> mergeHistory(
    List<WorkoutSession> localHistory,
    List<WorkoutSession> cloudHistory,
  ) {
    final byId = <String, WorkoutSession>{};

    for (final session in cloudHistory) {
      byId[session.id] = session.copyWith(syncStatus: 'synced');
    }

    for (final session in localHistory) {
      final existing = byId[session.id];
      if (existing == null || _prefersLocal(session, existing)) {
        byId[session.id] = session;
      }
    }

    return byId.values.toList()..sort((a, b) => b.date.compareTo(a.date));
  }

  static Future<bool> saveLocalFirst({
    required WorkoutSession session,
    required bool canUseCloud,
    required CloudWorkoutSaver saveToCloud,
    String? userId,
  }) async {
    final localSession = session.copyWith(
      syncStatus: canUseCloud ? 'pending' : 'synced',
    );
    await WorkoutHistoryService.addSession(localSession, userId: userId);

    if (!canUseCloud) return false;

    try {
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

  static Future<int> retryUnsyncedSessions({
    required List<WorkoutSession> history,
    required bool canUseCloud,
    required CloudWorkoutSaver saveToCloud,
    String? userId,
  }) async {
    if (!canUseCloud) return 0;

    var syncedCount = 0;

    for (final session in history) {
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

  static Future<String?> failureReasonFor(
    String sessionId, {
    String? userId,
  }) async {
    final reasons = await loadFailureReasons(userId: userId);
    return reasons[sessionId];
  }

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

  static String _reasonKey(String? userId) {
    return '$_failureReasonPrefix${userId ?? 'current'}';
  }

  static bool _prefersLocal(WorkoutSession local, WorkoutSession existing) {
    if (_needsSync(local) && !local.date.isBefore(existing.date)) {
      return true;
    }
    if (local.exercises.length > existing.exercises.length) return true;
    if (local.totalSets > existing.totalSets) return true;
    if (local.endedAt != null && existing.endedAt == null) return true;
    return local.date.isAfter(existing.date);
  }

  static bool _needsSync(WorkoutSession session) {
    return session.syncStatus == 'pending' || session.syncStatus == 'failed';
  }
}
