# ローカル先行保存と同期

## コードから確認できる動作

1. 呼び出し元がクラウド利用可否を`canUseCloud`として渡す。
2. [`saveLocalFirst`](../lib/services/workout_sync_service.dart#L36)が、クラウド利用時は`pending`、非利用時は`synced`のコピーを[`WorkoutHistoryService.addSession`](../lib/services/workout_history_service.dart)へ渡す。
3. クラウド利用時に、注入された`saveToCloud`へ`synced`のコピーを渡す。
4. 成功後、同じIDのローカルセッションを`synced`で置き換え、失敗理由を消す。
5. クラウド保存の例外時、別キーに短い失敗理由を保存し、同じIDを`failed`で置き換える。これらのローカル書き込みも成功した場合に`false`を返す。失敗理由の保存まで失敗した場合は例外が伝播し、`pending`が残り得る。クラウドが使えない場合は`false`を返すが、ローカルの`syncStatus`は`synced`になる。

```text
クラウド利用可:  pending (先にローカル保存) → synced / failed
クラウド非利用:  synced (ローカルのみ。クラウド確認を意味しない)
```

`retryUnsyncedSessions`は呼び出し元から渡された履歴の`pending`と`failed`だけを再送します。再送成功後にローカルを書き換えます。製品のFirestore書き込み先はセッションIDを文書IDにした`users/{uid}/workouts/{session.id}`です。同じIDの`.set()`を再実行するため、**ワークアウト文書の数**は増えにくい一方、副作用まで含む厳密な冪等性は保証しません。

`mergeHistory`は同じIDを1件にまとめ、クラウド側を`synced`として投入してから、未同期状態・種目数・セット数・日時などのヒューリスティックでローカルを優先するか決めます。更新バージョンやサーバー時刻による厳密な競合解決ではありません。削除の墓標もないため、削除済みレコードの再出現を防げません。

## Firestoreのオフライン機能との関係

[Firestore公式資料](https://firebase.google.com/docs/firestore/manage-data/enable-offline)では、Apple/Androidのオフライン永続化は既定で有効で、復帰後に変更を同期し、同一文書の複数変更はlast write winsと説明されています。製品コードはこれとは別に、SharedPreferencesに独立した履歴と同期状態を保持しています。したがって「Firestoreのオフライン機能がないから独自実装した」とは言えません。

アプリ側の明示的な状態とゲスト記録を統一的に扱える利点がある反面、保存先が二つになり、競合・再試行・削除・障害復旧の責任を持ちます。Firestoreのオフライン書き込みが待機している場合、例外がすぐ返るとは限りません。`failed`への遷移は例外が発生した経路で確認できる動作であり、すべての通信断で即座に起きるとは限りません。

## 既存テストの証拠

[`workout_sync_service_test.dart`](../test/workout_sync_service_test.dart)は製品のテストから成功、明示的なクラウド例外、pendingの再読み込み、再試行、失敗理由の分離、ユーザー別履歴・旧JSON移行を選んで収録しました。[追加したテスト](../test/showcase_failure_modes_test.dart)は同一ID統合と二度目の再試行を確認します。どちらもFirestore実接続やアプリ強制終了は再現していません。
