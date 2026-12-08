import ActivityKit
import Flutter
import Foundation

final class StriveLiveActivityManager {
  static let shared = StriveLiveActivityManager()

  private var activity: Any?
  private var acceptedRestSessionId = 0
  private var acceptedRestIsResting = false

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
    let restEndAtMillis = payload["restEndAt"] as? NSNumber
    let restEndAt = restEndAtMillis.map { Date(timeIntervalSince1970: $0.doubleValue / 1000) }
    let restSessionId = (payload["restSessionId"] as? NSNumber)?.intValue ?? 0
    let incomingIsResting = isResting.boolValue
    let exerciseName = (payload["exerciseName"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)
    let nextSetSummary = (payload["nextSetSummary"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines)

    NSLog("[Strive][LiveActivity] setResting received incomingRestSessionId=\(restSessionId) acceptedRestSessionId=\(acceptedRestSessionId) isResting=\(incomingIsResting) restEndAt=\(String(describing: restEndAt))")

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
      guard let current = await currentActivity() else {
        NSLog("[Strive][LiveActivity] setResting skipped: no current activity")
        await MainActor.run { result(nil) }
        return
      }

      let currentState: StriveLiveActivityAttributes.ContentState
      if #available(iOS 16.2, *) {
        currentState = current.content.state
      } else {
        currentState = current.contentState
      }

      let currentRestSessionId = currentState.restSessionId
      NSLog("[Strive][LiveActivity] setResting state incomingRestSessionId=\(restSessionId) currentRestSessionId=\(currentRestSessionId) isResting=\(incomingIsResting) restEndAt=\(String(describing: restEndAt))")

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

      let nextRestSessionId = incomingIsResting
        ? restSessionId
        : max(restSessionId, currentRestSessionId)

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

  @available(iOS 16.1, *)
  private func currentActivity() async -> Activity<StriveLiveActivityAttributes>? {
    if let activity = activity as? Activity<StriveLiveActivityAttributes> {
      return activity
    }
    let first = Activity<StriveLiveActivityAttributes>.activities.first
    activity = first
    return first
  }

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
