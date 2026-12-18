import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

import '../models/workout_session.dart';
import 'app_logger.dart';

/// SharedPreferencesを用いた端末内のワークアウト履歴の永続化を担当する。
class WorkoutHistoryService {
  static const String _key = 'workout_history';

  // この公開版ではユーザーID指定がなければローカル用のキーを使う。
  static String _keyForUser([String? userId]) {
    final effectiveUserId = userId ?? 'local_demo_user';
    return '${_key}_$effectiveUserId';
  }

  /// 指定ユーザーの履歴を復元し、新しい順で返す。
  static Future<List<WorkoutSession>> loadHistory({String? userId}) async {
    final prefs = await SharedPreferences.getInstance();
    final scopedKey = _keyForUser(userId);
    var data = prefs.getString(scopedKey);

    // 旧バージョンの共通キーから、ローカル用キーへ履歴をコピーして引き継ぐ。
    // ログイン済みユーザーの履歴には、この旧キーの移行を適用しない。
    if (data == null && (userId ?? 'local_demo_user') == 'local_demo_user') {
      data = prefs.getString(_key);
      if (data != null) {
        await prefs.setString(scopedKey, data);
      }
    }

    if (data == null) return [];

    // JSON全体の破損はログに残して空の履歴を返す。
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

    // 1セッションだけ破損していても、残りの正常なセッションは利用できる。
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
                return null; // 破損したセッションだけを読み込み対象から外す。
              }
            })
            .whereType<WorkoutSession>()
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));

    return history;
  }

  /// 履歴全体を日付の新しい順に整え、ユーザー単位のJSON文字列として保存する。
  static Future<void> saveHistory(
    List<WorkoutSession> history, {
    String? userId,
  }) async {
    final prefs = await SharedPreferences.getInstance();

    // 呼び出し元のリストを直接並べ替えないよう、コピーしてからソートする。
    final sorted = [...history]..sort((a, b) => b.date.compareTo(a.date));

    await prefs.setString(
      _keyForUser(userId),
      json.encode(sorted.map((e) => e.toJson()).toList()),
    );
  }

  /// セッションIDを基準に、新規追加または既存データの更新を行う。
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

  /// 追加時と同じIDベースの保存処理を使う。
  static Future<void> updateSession(
    WorkoutSession session, {
    String? userId,
  }) async {
    await addSession(session, userId: userId);
  }

  /// 指定のセッションIDを端末内の履歴から削除する。
  static Future<void> deleteSession(String sessionId, {String? userId}) async {
    final history = await loadHistory(userId: userId);

    history.removeWhere((e) => e.id == sessionId);

    await saveHistory(history, userId: userId);
  }

  /// カレンダーなどの日別表示向けに、日付が一致する全セッションを取得する。
  static Future<List<WorkoutSession>> loadSessionsByDate(
    DateTime date, {
    String? userId,
  }) async {
    final history = await loadHistory(userId: userId);
    // 時刻を取り除いて年月日だけで比較する。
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
