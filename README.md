# Strive Engineering Showcase

**筋トレ記録アプリ Strive の保存・同期設計を、製品コードから抜粋して検証できるリポジトリです。** 画面の紹介よりも、記録を守るために何を実装し、どこに限界があるかを示します。製品本体のGit履歴・設定・素材は含めていません。

Striveは前回の重量・回数をすぐ見られる記録体験と、PR・ランキングなどを通じた「昨日の自分に負けたくない」という反骨心を継続の力にすることを目指すアプリです。iOS・Androidで公開されています。**累計1,600ダウンロード以上は確認済みの過去実績**であり、現在の累計値ではありません。技育展2026決勝大会への出場は開発者から提供された実績です。

[App Store](https://apps.apple.com/jp/app/strive/id6770878590) · [Google Play](https://play.google.com/store/apps/details?id=com.shogodev.strive) · [公式サイト](https://strive-lp-xi.vercel.app/)

## 最初に読むコード

| 読む順 | 製品コードを基にした公開ファイル | 確認できる設計 |
| --- | --- | --- |
| 1 | [`WorkoutSyncService.saveLocalFirst`](lib/services/workout_sync_service.dart#L36) | ローカル保存を先行し、クラウド書き込みを関数で注入する |
| 2 | [`WorkoutHistoryService`](lib/services/workout_history_service.dart) | ユーザー単位のJSON保存、同一セッションIDの更新、旧キー移行 |
| 3 | [`FirebaseWorkoutService`](lib/services/firebase_workout_service.dart) | `users/{uid}/workouts/{session.id}` へのFirestore書き込み・読み込み・削除 |
| 4 | [`WorkoutSession`](lib/models/workout_session.dart) | 同期状態を含む保存モデルと旧JSONの既定値 |
| 5 | [`workout_sync_service_test`](test/workout_sync_service_test.dart) | 成功・失敗・pending維持・再試行・履歴統合の製品テスト抜粋 |
| 6 | [`showcase_failure_modes_test`](test/showcase_failure_modes_test.dart) | 公開用に追加した重複ID・再試行テスト |

補助的に、[PR判定・履歴集計](lib/services/workout_analyzer.dart)、[STRIVE SCORE v1](lib/services/strive_score_service.dart)、[次回重量・回数提案](lib/services/progression_service.dart)と、そのテストを収録しています。iOSの[Live Activity / Dynamic Island実装](native/ios/StriveLiveActivityWidget.swift)はレビュー専用コードとして収録しています。[全ファイルと製品コードとの差分](docs/source-map.md)を参照してください。

## 技術スタックと境界

- Flutter / Dart、SharedPreferences、Cloud Firestore。
- 製品アプリはFirebase Auth、RevenueCat、iOS Live Activityなども使用しますが、この公開パッケージには設定や実行用資格情報を含めません。
- `lib/services/firebase_workout_service.dart` は製品のワークアウトCRUD部分の抜粋です。実Firestoreへの接続テストは設定不要のこのパッケージでは実施しません。

`saveLocalFirst` はまず `pending` のセッションをローカルへ書き、クラウド保存が成功すると `synced`、例外時は `failed` へ更新します。クラウドが使えないゲストではローカルだけに保存して `synced` と記録します。この最後の状態名は「クラウドに同期済み」と同義ではありません。処理順と競合時の制約は[データ同期](docs/data-sync.md)と[既知の課題](docs/known-limitations.md)に詳しく記しています。

## 設計を読む

- [アーキテクチャ](docs/architecture.md)：製品と公開パッケージの境界
- [データ同期](docs/data-sync.md)：状態遷移、再試行、履歴統合
- [意思決定記録](docs/decision-records.md)：選択肢、トレードオフ、振り返り
- [プロダクト設計](docs/product-design.md)：記録の利便性と継続支援
- [既知の課題](docs/known-limitations.md)：複数端末、耐久性、削除、テスト不足
- [`strive-ios`との比較](docs/repository-comparison.md)：2つのPrivateリポジトリのファイル単位の照合
- [公開前監査](docs/security-audit.md)：含めたもの・除外したもの
- [検証記録](docs/verification.md)：実行コマンド、結果、検証の境界

## ローカル検証

Flutter **3.50.0 / Dart 3.14.0** を使用します。実Firebase設定は不要です。

```sh
flutter pub get --enforce-lockfile
dart format --output=none --set-exit-if-changed lib test tool
flutter analyze --no-pub
flutter test --no-pub --reporter expanded
python3 tool/audit_public.py
```

GitHub Actionsでも同じホスト検証を実行します。端末でのLive Activity、実Firestore、認証、課金、配布ビルドの成功をこのテストは保証しません。

## ライセンス

公開用ソースのライセンスは**未決定**です。再利用・再配布を許諾するライセンスは追加していません。公開設定は閲覧を可能にするもので、再利用許諾を意味しません。
