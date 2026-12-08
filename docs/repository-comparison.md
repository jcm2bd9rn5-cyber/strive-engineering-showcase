# `strive-ios` と現在の作業本体の照合

取得日: 2026-12-08。既存Privateリポジトリへの変更は行っていない。

| 比較対象 | 取得時点 | 確認できた事実 |
| --- | --- | --- |
| `strive-ios/main` | 2026-12-08取得、最終コミット2026-10-01 | 保存・同期の実装、旧来のLive Activityコードを保持 |
| `flutter_application_1/codex/android-release` | 2026-12-08取得 | 同じ保存・同期コードに加え、スコア、重量提案、更新したLive Activityコードを保持 |

SHA-256を両方で比較した結果、以下は**バイト単位で一致**した。

- `lib/services/workout_sync_service.dart` — `saveLocalFirst`、再試行、ID統合
- `lib/services/workout_history_service.dart` — ユーザー別ローカルJSON
- `lib/services/firebase_workout_service.dart` — Firestoreアダプタ
- `lib/models/exercise.dart`、`workout_set.dart`、`workout_session.dart`、`pr_event.dart`

`workout_analyzer.dart`とiOS Live ActivityのSwiftファイルは差分がある。`strive_score_service.dart`と`progression_service.dart`は照合した`strive-ios/main`には存在しない。公開パッケージは、共通の同期コードを基礎に、後者の本体から新しい分析コードとLive Activityの参照用コードを選んだ。**リポジトリ名だけで「どちらが唯一の最新版か」は決めず**、取得コミットとファイル単位の差分を根拠にした。

Live ActivityのSwiftコードは[`native/ios`](../native/ios/StriveLiveActivityWidget.swift)にあるが、この公開パッケージ単体にはXcodeターゲットを含めない。ホストCIの成功をネイティブ機能の動作確認として扱わない。
