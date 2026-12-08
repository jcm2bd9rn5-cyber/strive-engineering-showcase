import ActivityKit
import SwiftUI
import WidgetKit

private enum ActivityColors {
  static let accent = Color(red: 0.79, green: 0.16, blue: 0.26)
  static let primary = Color.white
  static let secondary = Color.white.opacity(0.58)
}

struct StriveLiveActivityWidget: Widget {
  var body: some WidgetConfiguration {
    ActivityConfiguration(for: StriveLiveActivityAttributes.self) { context in
      HStack(alignment: .center, spacing: 12) {
        RoundedRectangle(cornerRadius: 2)
          .fill(ActivityColors.accent)
          .frame(width: 3)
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
    } dynamicIsland: { context in
      DynamicIsland {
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
      } minimal: {
        Image(systemName: "bolt.fill")
          .font(.caption2.weight(.bold))
          .foregroundStyle(ActivityColors.accent)
      }
      .keylineTint(ActivityColors.accent)
    }
  }
}

private struct RestCountdownText: View {
  let endAt: Date?

  var body: some View {
    if let endAt, endAt > Date.now {
      Text(timerInterval: Date.now...endAt, countsDown: true)
        .monospacedDigit()
    } else {
      Text("0:00").monospacedDigit()
    }
  }
}

private func isRestVisible(_ state: StriveLiveActivityAttributes.ContentState) -> Bool {
  guard state.isResting, let restEndAt = state.restEndAt else { return false }
  return restEndAt > Date.now
}
