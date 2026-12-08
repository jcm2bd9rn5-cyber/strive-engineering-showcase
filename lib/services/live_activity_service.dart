import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

class LiveActivityService {
  static const MethodChannel _channel = MethodChannel(
    'com.shogodev.strive/live_activity',
  );
  static Future<void> _pending = Future<void>.value();

  static Future<void> startWorkout({required DateTime startedAt}) async {
    debugPrint('[Strive][LiveActivity] Flutter startWorkout called');
    if (!Platform.isIOS) return;
    await _enqueue('startWorkout', {
      'workoutStartedAt': startedAt.millisecondsSinceEpoch,
    });
  }

  static Future<void> setResting(
    bool isResting, {
    DateTime? restEndAt,
    required int restSessionId,
    String? exerciseName,
    String? nextSetSummary,
  }) async {
    debugPrint(
      '[Strive][LiveActivity] Flutter setResting called: '
      '$isResting restEndAt=$restEndAt '
      'restSessionId=$restSessionId',
    );
    if (!Platform.isIOS) return;
    await _enqueue('setResting', {
      'isResting': isResting,
      'restEndAt': isResting ? restEndAt?.millisecondsSinceEpoch : null,
      'restSessionId': restSessionId,
      'exerciseName': exerciseName,
      'nextSetSummary': nextSetSummary,
    });
  }

  static Future<void> endWorkout() async {
    debugPrint('[Strive][LiveActivity] Flutter endWorkout called');
    if (!Platform.isIOS) return;
    await _enqueue('endWorkout');
  }

  static Future<void> _enqueue(String method, [Map<String, Object?>? args]) {
    // Activity.request must finish before a new rest state can be applied.
    final operation = _pending.then((_) => _invoke(method, args));
    _pending = operation;
    return operation;
  }

  static Future<void> _invoke(
    String method, [
    Map<String, Object?>? args,
  ]) async {
    try {
      await _channel.invokeMethod<void>(method, args);
      debugPrint('[Strive][LiveActivity] Flutter $method success');
    } on MissingPluginException {
      debugPrint('[Strive][LiveActivity] Flutter $method missing plugin');
    } catch (error) {
      debugPrint('[Strive][LiveActivity] Flutter $method failed: $error');
    }
  }
}
