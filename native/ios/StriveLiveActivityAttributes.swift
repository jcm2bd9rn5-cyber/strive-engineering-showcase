import ActivityKit
import Foundation

/// アプリ本体とWidget Extensionで共有するLive Activityのデータ定義。
struct StriveLiveActivityAttributes: ActivityAttributes {
  /// トレーニング中に変化し、画面へ反映する状態。
  public struct ContentState: Codable, Hashable {
    // 記録開始時刻と休憩タイマーの表示に必要な情報。
    var workoutStartedAt: Date
    var isResting: Bool
    var restEndAt: Date?
    // 休憩ごとのID。古い更新で現在の休憩状態が上書きされるのを防ぐために使用する。
    var restSessionId: Int
    // 休憩中にも確認できる種目名と次のセットの目安。
    var exerciseName: String?
    var nextSetSummary: String?
  }

  // Activity開始時に決まる固定の属性。
  var title: String
}
