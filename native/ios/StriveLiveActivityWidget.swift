import ActivityKit
import SwiftUI
import WidgetKit

// ロック画面とDynamic Islandで共通して使う配色。
private enum ActivityColors {
  static let accent = Color(red: 0.79, green: 0.16, blue: 0.26)
  static let primary = Color.white
  static let secondary = Color.white.opacity(0.58)
}

/// ワークアウト経過時間、休憩カウントダウン、現在の種目をシステム画面に表示する。
struct StriveLiveActivityWidget: Widget {
  var body: some WidgetConfiguration {
    // ロック画面・通知領域に表示するLive Activityのレイアウト。
    ActivityConfiguration(for: StriveLiveActivityAttributes.self) { context in
      HStack(alignment: .center, spacing: 12) {
        RoundedRectangle(cornerRadius: 2)
          .fill(ActivityColors.accent)
          .frame(width: 3)
        // 休憩・記録中の区別、種目名、次のセット情報を表示する。
        VStack(alignment: .leading, spacing: 4) {
          Text(isRestVisible(context.state) ? "STRIVE  /  休憩" : "STRIVE  /  記録中")
            .font(.caption2.weight(.black))
            .tracking(0.8)
            .foregroundStyle(ActivityColors.accent)
          Text(context.state.exerciseName ?? "ワークアウト")
            .font(.subheadline.weight(.bold))
            .foregroundStyle(ActivityColors.primary)
            .lineLimit(1)
          if let summary = context.state.nextSetSummary, !summary.isEmpty {
            Text(summary)
              .font(.caption2)
              .foregroundStyle(ActivityColors.secondary)
              .lineLimit(1)
          }
        }
        // 右側のタイマーは休憩中なら残り時間、それ以外はワークアウト経過時間。
        Spacer(minLength: 4)
        if isRestVisible(context.state) {
          RestCountdownText(endAt: context.state.restEndAt)
            .font(.title2.monospacedDigit().weight(.bold))
            .foregroundStyle(ActivityColors.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.75)
        } else {
          Text(context.state.workoutStartedAt, style: .timer)
            .font(.subheadline.monospacedDigit().weight(.bold))
            .foregroundStyle(ActivityColors.primary)
            .lineLimit(1)
        }
      }
      .padding(.horizontal, 14)
      .padding(.vertical, 12)
      .frame(maxWidth: .infinity, alignment: .leading)
      .activityBackgroundTint(.black)
      .activitySystemActionForegroundColor(.white)
    // Dynamic Islandの展開・コンパクト・最小表示をそれぞれ定義する。
    } dynamicIsland: { context in
      DynamicIsland {
        // 展開時の左側はアイコン、右側はタイマー、下部は種目名とする。
        DynamicIslandExpandedRegion(.leading) {
          Image(systemName: "bolt.fill")
            .font(.subheadline.weight(.bold))
            .foregroundStyle(ActivityColors.accent)
        }
        DynamicIslandExpandedRegion(.trailing) {
          if isRestVisible(context.state) {
            RestCountdownText(endAt: context.state.restEndAt)
              .font(.subheadline.monospacedDigit().weight(.bold))
              .foregroundStyle(ActivityColors.primary)
          } else {
            Text(context.state.workoutStartedAt, style: .timer)
              .font(.subheadline.monospacedDigit().weight(.bold))
              .foregroundStyle(ActivityColors.primary)
          }
        }
        DynamicIslandExpandedRegion(.bottom) {
          Text(context.state.exerciseName ?? "ワークアウト")
            .font(.caption.weight(.semibold))
            .foregroundStyle(ActivityColors.secondary)
            .lineLimit(1)
          .frame(maxWidth: .infinity, alignment: .leading)
        }
      // コンパクト表示では限られた幅を使い、アイコンとタイマーを表示する。
      } compactLeading: {
        Image(systemName: "bolt.fill")
          .font(.subheadline.weight(.bold))
          .foregroundStyle(ActivityColors.accent)
      } compactTrailing: {
        if isRestVisible(context.state) {
          RestCountdownText(endAt: context.state.restEndAt)
            .font(.subheadline.monospacedDigit().weight(.bold))
            .foregroundStyle(ActivityColors.primary)
        } else {
          Text(context.state.workoutStartedAt, style: .timer)
            .font(.subheadline.monospacedDigit().weight(.bold))
            .foregroundStyle(ActivityColors.primary)
        }
      // 最小表示では状態情報を省略し、アイコンのみを表示する。
      } minimal: {
        Image(systemName: "bolt.fill")
          .font(.caption2.weight(.bold))
          .foregroundStyle(ActivityColors.accent)
      }
      .keylineTint(ActivityColors.accent)
    }
  }
}

// SwiftUIのタイマー表示を使い、休憩終了予定時刻までの残り時間を表示する。
private struct RestCountdownText: View {
  let endAt: Date?

  var body: some View {
    // 終了時刻が既に過ぎている場合は0:00を表示する。
    if let endAt, endAt > Date.now {
      Text(timerInterval: Date.now...endAt, countsDown: true)
        .monospacedDigit()
    } else {
      Text("0:00").monospacedDigit()
    }
  }
}

// 休憩中フラグが立ち、かつ終了予定時刻が未来の場合だけ休憩表示を有効にする。
private func isRestVisible(_ state: StriveLiveActivityAttributes.ContentState) -> Bool {
  guard state.isResting, let restEndAt = state.restEndAt else { return false }
  return restEndAt > Date.now
}
