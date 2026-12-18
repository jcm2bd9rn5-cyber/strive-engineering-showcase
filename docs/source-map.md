# 製品コードとの対応

取得時点: 2026-12-08。`flutter_application_1` と `strive-ios` はどちらもPrivate。Git履歴は移植していない。

公開後、コードの意図と処理手順を読みやすくするために日本語の説明コメントを追加した。以下の表は製品からの抜粋時点の差分を記載している。

| 公開ファイル | 公開側の変更 |
| --- | --- |
| [`lib/models/exercise.dart`](../lib/models/exercise.dart) | コピー後に必要箇所をDart format。ロジック変更なし |
| [`lib/models/workout_set.dart`](../lib/models/workout_set.dart) | コピー後に必要箇所をDart format。ロジック変更なし |
| [`lib/models/workout_session.dart`](../lib/models/workout_session.dart) | コピー後に必要箇所をDart format。ロジック変更なし |
| [`lib/models/pr_event.dart`](../lib/models/pr_event.dart) | コピー後に必要箇所をDart format。ロジック変更なし |
| [`lib/services/app_logger.dart`](../lib/services/app_logger.dart) | コピー後に必要箇所をDart format。ロジック変更なし |
| [`lib/services/workout_sync_service.dart`](../lib/services/workout_sync_service.dart) | コピー後に必要箇所をDart format。ロジック変更なし |
| [`lib/services/workout_history_service.dart`](../lib/services/workout_history_service.dart) | Firebase Authの暗黙UID参照を`local_demo_user`に置換、整形 |
| [`lib/services/firebase_workout_service.dart`](../lib/services/firebase_workout_service.dart) | ワークアウトCRUDの3メソッドのみ抜粋、整形 |
| [`lib/services/workout_analyzer.dart`](../lib/services/workout_analyzer.dart) | コピー後に必要箇所をDart format。ロジック変更なし |
| [`lib/services/pr_event_service.dart`](../lib/services/pr_event_service.dart) | コピー後に必要箇所をDart format。ロジック変更なし |
| [`lib/services/strive_score_service.dart`](../lib/services/strive_score_service.dart) | ブロック括弧を追加（lint対応）、計算は同じ |
| [`lib/services/progression_service.dart`](../lib/services/progression_service.dart) | コピー後に必要箇所をDart format。ロジック変更なし |
| [`lib/services/live_activity_service.dart`](../lib/services/live_activity_service.dart) | コピー後に必要箇所をDart format。ロジック変更なし |
| [`test/workout_sync_service_test.dart`](../test/workout_sync_service_test.dart) | 製品テストから同期・移行のケースを選択、UI等を除外、import変更、整形 |
| [`test/workout_analyzer_test.dart`](../test/workout_analyzer_test.dart) | package importを公開名に変更、必要箇所を整形 |
| [`test/workout_analyzer_pr_period_test.dart`](../test/workout_analyzer_pr_period_test.dart) | package importを公開名に変更、必要箇所を整形 |
| [`test/pr_event_service_test.dart`](../test/pr_event_service_test.dart) | package importを公開名に変更、必要箇所を整形 |
| [`test/strive_score_service_test.dart`](../test/strive_score_service_test.dart) | package importを公開名に変更、必要箇所を整形 |
| [`test/progression_service_test.dart`](../test/progression_service_test.dart) | package importを公開名に変更、必要箇所を整形 |

## iOSネイティブ（レビュー専用）

以下は現在の製品コードからコピーした。Flutterホストテストではコンパイルされず、実機動作を示すものではない。

- [`native/ios/StriveLiveActivityManager.swift`](../native/ios/StriveLiveActivityManager.swift) ← 製品 `ios/Runner/StriveLiveActivityManager.swift`、変更なし。
- [`native/ios/StriveLiveActivityAttributes.swift`](../native/ios/StriveLiveActivityAttributes.swift) ← 製品 `ios/Shared/StriveLiveActivityAttributes.swift`、変更なし。
- [`native/ios/StriveLiveActivityWidget.swift`](../native/ios/StriveLiveActivityWidget.swift) ← 製品 `ios/StriveLiveActivity/StriveLiveActivityWidget.swift`、変更なし。

## `strive-ios`との照合

`strive-ios/main`の保存・同期優先3ファイルと4モデルは、上記の製品側同名ファイルとSHA-256が完全一致した。したがってESで言及した`saveLocalFirst`は両Privateリポジトリで同一実装だった。詳細は[リポジトリ比較](repository-comparison.md)。

公開用に新規作成したのは`test/showcase_failure_modes_test.dart`、文書、CI、監査スクリプト、パッケージ設定。
