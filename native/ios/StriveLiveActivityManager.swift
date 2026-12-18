import ActivityKit
import Flutter
import Foundation

/// Flutterから受信した操作をActivityKitへ伝え、ワークアウト中のLive Activityを管理する。
final class StriveLiveActivityManager {
  // 共通インスタンスでActivityの参照と休憩更新状態を管理する。
  static let shared = StriveLiveActivityManager()

  // iOS 16.1以降で取得したActivityの参照を保持する。
  private var activity: Any?
  // 直近で受理した休憩IDと状態。非同期処理で古いイベントが遅れて反映されないようにする。
  private var acceptedRestSessionId = 0
  private var acceptedRestIsResting = false

  /// FlutterのMethodChannelから届いたメソッド名に対応する処理を呼び出す。
  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "startWorkout":
      NSLog("[Strive][LiveActivity] MethodChannel start received")
      start(arguments: call.arguments, result: result)
    case "setResting":
      NSLog("[Strive][LiveActivity] MethodChannel setResting received")
      setResting(arguments: call.arguments, result: result)
    case "endWorkout":
      NSLog("[Strive][LiveActivity] MethodChannel end received")
      end(result: result)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // 対応OS・ユーザー設定・引数を確認した後、以前のActivityを終了して新しいActivityを開始する。
  private func start(arguments: Any?, result: @escaping FlutterResult) {
    guard #available(iOS 16.1, *) else {
      NSLog("[Strive][LiveActivity] Activity.request failed: iOS 16.1 unavailable")
      result(nil)
      return
    }

    guard ActivityAuthorizationInfo().areActivitiesEnabled else {
      NSLog("[Strive][LiveActivity] Activity.request failed: Live Activities disabled")
      result(nil)
      return
    }

    guard let state = contentState(from: arguments) else {
      NSLog("[Strive][LiveActivity] Activity.request failed: invalid payload")
      result(FlutterError(code: "bad_args", message: "Invalid Live Activity payload", details: nil))
      return
    }

    Task {
      await endExistingActivity()

      do {
        // iOS 16.2以降と16.1でActivityKit APIが異なるため、OSに合った呼び出しへ分岐する。
        let attributes = StriveLiveActivityAttributes(title: "STRIVE")
        if #available(iOS 16.2, *) {
          activity = try Activity.request(
            attributes: attributes,
            content: ActivityContent(state: state, staleDate: nil)
          )
        } else {
          activity = try Activity.request(attributes: attributes, contentState: state)
        }
        NSLog("[Strive][LiveActivity] Activity.request success")
        await MainActor.run { result(nil) }
      } catch {
        NSLog("[Strive][LiveActivity] Activity.request failed: \(error.localizedDescription)")
        await MainActor.run {
          result(FlutterError(code: "activity_start_failed", message: error.localizedDescription, details: nil))
        }
      }
    }
  }

  // ワークアウト終了時にActivityを閉じ、Flutterへ完了を返す。
  private func end(result: @escaping FlutterResult) {
    guard #available(iOS 16.1, *) else {
      NSLog("[Strive][LiveActivity] end failed: iOS 16.1 unavailable")
      result(nil)
      return
    }

    Task {
      await endExistingActivity()
      NSLog("[Strive][LiveActivity] end success")
      await MainActor.run { result(nil) }
    }
  }

  // 休憩開始・終了と次セット情報を受け取り、現在のActivityへ反映する。
  private func setResting(arguments: Any?, result: @escaping FlutterResult) {
    guard #available(iOS 16.1, *) else {
      NSLog("[Strive][LiveActivity] setResting failed: iOS 16.1 unavailable")
      result(nil)
      return
    }

    guard let payload = arguments as? [String: Any],
          let isResting = payload["isResting"] as? NSNumber else {
      NSLog("[Strive][LiveActivity] setResting failed: invalid payload")
      result(FlutterError(code: "bad_args", message: "Invalid Live Activity payload", details: nil))
      return
    }
    // Flutterから受け取るUnix時刻はミリ秒単位。SwiftのDate用に秒へ換算する。
    let restEndAtMillis = payload["restEndAt"] as? NSNumber
    let restEndAt = restEndAtMillis.map { Date(timeIntervalSince1970: $0.doubleValue / 1000) }
    let restSessionId = (payload["restSessionId"] as? NSNumber)?.intValue ?? 0
    let incomingIsResting = isResting.boolValue
    let exerciseName = (payload["exerciseName"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
    let nextSetSummary = (payload["nextSetSummary"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)

    NSLog("[Strive][LiveActivity] setResting received incomingRestSessionId=\(restSessionId) acceptedRestSessionId=\(acceptedRestSessionId) isResting=\(incomingIsResting) restEndAt=\(String(describing: restEndAt))")

    // 受信直後に休憩IDを確認する。既に終了した同一休憩の再開始や古い休憩の更新は無視する。
    if incomingIsResting {
      if restSessionId < acceptedRestSessionId {
        NSLog("[Strive][LiveActivity] setResting ignored stale true before update incomingRestSessionId=\(restSessionId) acceptedRestSessionId=\(acceptedRestSessionId)")
        result(nil)
        return
      }

      if restSessionId == acceptedRestSessionId && !acceptedRestIsResting {
        NSLog("[Strive][LiveActivity] setResting ignored finished true before update incomingRestSessionId=\(restSessionId) acceptedRestSessionId=\(acceptedRestSessionId)")
        result(nil)
        return
      }

      acceptedRestSessionId = restSessionId
      acceptedRestIsResting = true
    } else {
      if restSessionId < acceptedRestSessionId {
        NSLog("[Strive][LiveActivity] setResting ignored stale false before update incomingRestSessionId=\(restSessionId) acceptedRestSessionId=\(acceptedRestSessionId)")
        result(nil)
        return
      }

      acceptedRestSessionId = max(restSessionId, acceptedRestSessionId)
      acceptedRestIsResting = false
    }

    Task {
      // Activityが既に終了している場合は、表示更新を行わずFlutterへ完了を返す。
      guard let current = await currentActivity() else {
        NSLog("[Strive][LiveActivity] setResting skipped: no current activity")
        await MainActor.run { result(nil) }
        return
      }

      // 現在の表示状態を取得する。OSバージョンごとに対応するAPIを使う。
      let currentState: StriveLiveActivityAttributes.ContentState
      if #available(iOS 16.2, *) {
        currentState = current.content.state
      } else {
        currentState = current.contentState
      }

      let currentRestSessionId = currentState.restSessionId
      NSLog("[Strive][LiveActivity] setResting state incomingRestSessionId=\(restSessionId) currentRestSessionId=\(currentRestSessionId) isResting=\(incomingIsResting) restEndAt=\(String(describing: restEndAt))")

      // 非同期処理の間に新しい通知が到着している可能性があるため、受理済みIDを再確認する。
      if incomingIsResting &&
          (restSessionId != self.acceptedRestSessionId || !self.acceptedRestIsResting) {
        NSLog("[Strive][LiveActivity] setResting ignored superseded true incomingRestSessionId=\(restSessionId) acceptedRestSessionId=\(self.acceptedRestSessionId) acceptedRestIsResting=\(self.acceptedRestIsResting)")
        await MainActor.run { result(nil) }
        return
      }

      if !incomingIsResting && restSessionId < self.acceptedRestSessionId {
        NSLog("[Strive][LiveActivity] setResting ignored superseded false incomingRestSessionId=\(restSessionId) acceptedRestSessionId=\(self.acceptedRestSessionId)")
        await MainActor.run { result(nil) }
        return
      }

      // Activity自身が保持する休憩IDとも比較し、古い更新や休憩終了後の再開を防ぐ。
      if incomingIsResting {
        if restSessionId < currentRestSessionId {
          NSLog("[Strive][LiveActivity] setResting ignored stale true incomingRestSessionId=\(restSessionId) currentRestSessionId=\(currentRestSessionId)")
          await MainActor.run { result(nil) }
          return
        }

        if restSessionId == currentRestSessionId && !currentState.isResting {
          NSLog("[Strive][LiveActivity] setResting ignored finished true incomingRestSessionId=\(restSessionId) currentRestSessionId=\(currentRestSessionId)")
          await MainActor.run { result(nil) }
          return
        }
      } else if restSessionId < currentRestSessionId {
        NSLog("[Strive][LiveActivity] setResting ignored stale false incomingRestSessionId=\(restSessionId) currentRestSessionId=\(currentRestSessionId)")
        await MainActor.run { result(nil) }
        return
      }

      // 休憩終了時にはIDが巻き戻らないように、現在のIDとの最大値を使う。
      let nextRestSessionId = incomingIsResting
        ? restSessionId
        : max(restSessionId, currentRestSessionId)

      // 開始時刻を引き継ぎ、休憩状態を更新する。種目や次セット情報は新しい値があれば反映する。
      let state = StriveLiveActivityAttributes.ContentState(
        workoutStartedAt: currentState.workoutStartedAt,
        isResting: incomingIsResting,
        restEndAt: incomingIsResting ? restEndAt : nil,
        restSessionId: nextRestSessionId,
        exerciseName: exerciseName?.isEmpty == false ? exerciseName : currentState.exerciseName,
        nextSetSummary: nextSetSummary?.isEmpty == false ? nextSetSummary : currentState.nextSetSummary
      )

      if #available(iOS 16.2, *) {
        await current.update(ActivityContent(state: state, staleDate: nil))
      } else {
        await current.update(using: state)
      }
      NSLog("[Strive][LiveActivity] setResting success: isResting=\(state.isResting) restEndAt=\(String(describing: state.restEndAt)) restSessionId=\(state.restSessionId)")
      await MainActor.run { result(nil) }
    }
  }

  // キャッシュがなければシステムが保持している既存Activityから復元する。
  @available(iOS 16.1, *)
  private func currentActivity() async -> Activity<StriveLiveActivityAttributes>? {
    if let activity = activity as? Activity<StriveLiveActivityAttributes> {
      return activity
    }
    let first = Activity<StriveLiveActivityAttributes>.activities.first
    activity = first
    return first
  }

  // 休憩判定用の状態をリセットし、残っているワークアウトActivityをすべて即時終了する。
  @available(iOS 16.1, *)
  private func endExistingActivity() async {
    activity = nil
    acceptedRestSessionId = 0
    acceptedRestIsResting = false

    for item in Activity<StriveLiveActivityAttributes>.activities {
      if #available(iOS 16.2, *) {
        let state = item.content.state
        await item.end(ActivityContent(state: state, staleDate: nil), dismissalPolicy: .immediate)
      } else {
        let state = item.contentState
        await item.end(using: state, dismissalPolicy: .immediate)
      }
    }
  }

  // 開始通知の引数から初期表示状態を作る。休憩はまだ開始していない状態とする。
  private func contentState(from arguments: Any?) -> StriveLiveActivityAttributes.ContentState? {
    guard let payload = arguments as? [String: Any],
          let startedMillis = payload["workoutStartedAt"] as? NSNumber else {
      return nil
    }

    return StriveLiveActivityAttributes.ContentState(
      workoutStartedAt: Date(timeIntervalSince1970: startedMillis.doubleValue / 1000),
      isResting: false,
      restEndAt: nil,
      restSessionId: 0,
      exerciseName: nil,
      nextSetSummary: nil
    )
  }
}
