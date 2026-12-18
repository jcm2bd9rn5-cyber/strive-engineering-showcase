import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Flutterのワークアウト状態をiOSのLive Activityへ伝える窓口。
class LiveActivityService {
  // Dart側とSwift側で同じチャネル名を使用してメソッドを呼び出す。
  static const MethodChannel _channel = MethodChannel(
    'com.shogodev.strive/live_activity',
  );
  // 直前のリクエストを保持し、呼び出しを順番に処理する。
  static Future<void> _pending = Future<void>.value();

  /// 記録開始時にLive Activityを開始する。iOS以外では何もしない。
  static Future<void> startWorkout({required DateTime startedAt}) async {
    debugPrint('[Strive][LiveActivity] Flutter startWorkout called');
    if (!Platform.isIOS) return;
    await _enqueue('startWorkout', {
      'workoutStartedAt': startedAt.millisecondsSinceEpoch,
    });
  }

  /// 休憩中かどうか、休憩の終了予定時刻、次のセット情報をSwift側へ渡す。
  /// restSessionIdは古い休憩更新を識別するために使う。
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

  /// 記録終了時にLive Activityを閉じる。
  static Future<void> endWorkout() async {
    debugPrint('[Strive][LiveActivity] Flutter endWorkout called');
    if (!Platform.isIOS) return;
    await _enqueue('endWorkout');
  }

  // 開始・休憩・終了の順番が前後しないようにFutureを連結する。
  static Future<void> _enqueue(String method, [Map<String, Object?>? args]) {
    // Activity.requestの完了後に次の休憩状態を反映する。
    final operation = _pending.then((_) => _invoke(method, args));
    _pending = operation;
    return operation;
  }

  // ネイティブ機能の失敗はログに残し、Flutter側の記録処理へ例外を伝播させない。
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
