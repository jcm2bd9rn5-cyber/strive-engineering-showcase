# アーキテクチャと公開範囲

## 製品コードから確認できる構造

```mermaid
flowchart LR
    UI[Flutter記録操作] --> Sync[WorkoutSyncService]
    Sync --> Local[WorkoutHistoryService]
    Local --> Prefs[SharedPreferencesのユーザー別JSON]
    Sync --> Callback[注入されたCloudWorkoutSaver]
    Callback --> Adapter[FirebaseWorkoutService]
    Adapter --> Firestore[users/uid/workouts/sessionId]
    UI --> Analysis[WorkoutAnalyzer・Score・Progression]
    Analysis --> Local
```

本リポジトリは主に`lib/models/`と`lib/services/`、対応するホストテストを抜粋したFlutterパッケージです。製品の画面、認証ゲート、課金、広告、ネイティブアダプタ、Firebase設定は含めません。

`WorkoutSyncService` は `CloudWorkoutSaver` を引数に受けるため、テストではFirestoreを起動せず成功・例外を再現できます。製品側の呼び出し元は認証状態を判定し、`FirebaseWorkoutService.saveWorkoutSession`を渡します。この公開パッケージでは呼び出し元UIは除外しています。`canUseCloud`の正しい判定を`WorkoutSyncService`自身が検証する設計ではありません。

モデルは製品のJSON互換を保つため、製品コードを基にしています。`WorkoutHistoryService`の暗黙的なユーザーID取得だけは、製品のFirebase Authサービスに依存しないよう固定のローカルIDに置き換えました。呼び出し側が`userId`を渡すテストでは製品と同じ経路になります。[変更箇所の一覧](source-map.md)を参照してください。

FirestoreアダプタはワークアウトのCRUDだけを収録しています。製品の同じクラスにあるフレンド・ランキング・プロフィール・PRイベントの操作は公開範囲外です。この公開ファイルが製品クラスの全体だと誤解しないよう、抜粋であることをソースにも記しました。
