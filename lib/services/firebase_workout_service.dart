import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/workout_session.dart';
import 'app_logger.dart';

/// 製品のFirestore操作からワークアウトの保存・取得・削除のみを抜粋したサービス。
class FirebaseWorkoutService {
  // 初期化済みFirebaseアプリのFirestoreクライアントを使用する。
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

  /// ユーザー配下のドキュメントに1セッションを保存する。
  /// 同じIDで再送すると同じドキュメントに上書きされる。
  static Future<void> saveWorkoutSession({
    required String userId,
    required WorkoutSession session,
  }) async {
    final stopwatch = Stopwatch()..start();
    await _db
        .collection('users')
        .doc(userId)
        .collection('workouts')
        .doc(session.id)
        .set(session.toJson());
    stopwatch.stop();
    AppLogger.info(
      '[Perf][Firestore workout save] elapsed=${stopwatch.elapsedMilliseconds}ms '
      'userId=$userId session=${session.id}',
    );
  }

  /// 指定ユーザーのワークアウトを日付の新しい順に取得し、モデルに復元する。
  static Future<List<WorkoutSession>> loadWorkoutSessions({
    required String userId,
  }) async {
    final stopwatch = Stopwatch()..start();
    final snapshot = await _db
        .collection('users')
        .doc(userId)
        .collection('workouts')
        .orderBy('date', descending: true)
        .get();

    // Firestoreの各ドキュメントをアプリ内共通のモデルに戻す。
    final sessions = snapshot.docs
        .map((doc) => WorkoutSession.fromJson(doc.data()))
        .toList();
    stopwatch.stop();
    AppLogger.info(
      '[Perf][Firestore workout load] elapsed=${stopwatch.elapsedMilliseconds}ms '
      'userId=$userId sessions=${sessions.length}',
    );
    return sessions;
  }

  /// 指定したIDのクラウド側ワークアウトを削除する。
  static Future<void> deleteWorkoutSession({
    required String userId,
    required String sessionId,
  }) async {
    await _db
        .collection('users')
        .doc(userId)
        .collection('workouts')
        .doc(sessionId)
        .delete();
  }
}
