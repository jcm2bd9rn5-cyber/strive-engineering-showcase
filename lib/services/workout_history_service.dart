import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/workout_session.dart';
import 'app_logger.dart';

class WorkoutHistoryService {
  static const String _key = 'workout_history';

  static String _keyForUser([String? userId]) {
    final effectiveUserId = userId ?? 'local_demo_user';
    return '${_key}_$effectiveUserId';
  }

  static Future<List<WorkoutSession>> loadHistory({String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final scopedKey = _keyForUser(userId);
    var data = prefs.getString(scopedKey);

    if (data == null && (userId ?? 'local_demo_user') == 'local_demo_user') {
      data = prefs.getString(_key);
      if (data != null) {
        await prefs.setString(scopedKey, data);
      }
    }

    if (data == null) return [];

    List<dynamic> list;
    try {
      list = json.decode(data) as List;
    } catch (error, stackTrace) {
      AppLogger.error(
        'Workout history JSON is corrupt; returning empty history. key=$scopedKey',
        error: error,
        stackTrace: stackTrace,
      );
      return [];
    }

    final history =
        list
            .whereType<Map<String, dynamic>>()
            .map((e) {
              try {
                return WorkoutSession.fromJson(e);
              } catch (error, stackTrace) {
                AppLogger.warning(
                  'Skipped corrupt workout session while loading history. key=$scopedKey',
                  error: error,
                  stackTrace: stackTrace,
                );
                return null; // Skip any single corrupt session.
              }
            })
            .whereType<WorkoutSession>()
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));

    return history;
  }

  static Future<void> saveHistory(
    List<WorkoutSession> history, {
    String? userId,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    final sorted = [...history]..sort((a, b) => b.date.compareTo(a.date));

    await prefs.setString(
      _keyForUser(userId),
      json.encode(sorted.map((e) => e.toJson()).toList()),
    );
  }

  static Future<void> addSession(
    WorkoutSession session, {
    String? userId,
  }) async {
    final history = await loadHistory(userId: userId);

    // 同じ日に2回ジムへ行っても上書きしない。
    // session.id が同じ場合だけ更新扱いにする。
    final index = history.indexWhere((e) => e.id == session.id);

    if (index >= 0) {
      history[index] = session;
    } else {
      history.add(session);
    }

    history.sort((a, b) => b.date.compareTo(a.date));

    await saveHistory(history, userId: userId);
  }

  static Future<void> updateSession(
    WorkoutSession session, {
    String? userId,
  }) async {
    await addSession(session, userId: userId);
  }

  static Future<void> deleteSession(String sessionId, {String? userId}) async {
    final history = await loadHistory(userId: userId);

    history.removeWhere((e) => e.id == sessionId);

    await saveHistory(history, userId: userId);
  }

  static Future<List<WorkoutSession>> loadSessionsByDate(
    DateTime date, {
    String? userId,
  }) async {
    final history = await loadHistory(userId: userId);
    final target = DateTime(date.year, date.month, date.day);

    return history.where((session) {
      final sessionDate = DateTime(
        session.date.year,
        session.date.month,
        session.date.day,
      );

      return sessionDate == target;
    }).toList();
  }
}
