import 'package:cloud_firestore/cloud_firestore.dart';

import '../models/workout_session.dart';
import 'app_logger.dart';

/// Product workout CRUD excerpt; friend/profile/PR methods are omitted.
class FirebaseWorkoutService {
  static final FirebaseFirestore _db = FirebaseFirestore.instance;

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
