import ActivityKit
import Foundation

struct StriveLiveActivityAttributes: ActivityAttributes {
  public struct ContentState: Codable, Hashable {
    var workoutStartedAt: Date
    var isResting: Bool
    var restEndAt: Date?
    var restSessionId: Int
    var exerciseName: String?
    var nextSetSummary: String?
  }

  var title: String
}
