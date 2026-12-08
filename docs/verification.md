# 検証記録（2026-12-08）

対象: 新規公開用パッケージの初回コミット前。macOS、Flutter 3.50.0（revision `ab2912035e160d9cad6306df307576da6128ebdb`）、Dart 3.14.0。

| コマンド・確認 | 結果 | 境界 |
| --- | --- | --- |
| `flutter pub get --enforce-lockfile` | 終了コード0 | 新規パッケージのロックファイルを使用 |
| `dart format --output=none --set-exit-if-changed lib test tool` | 終了コード0、変更なし | Swiftは対象外 |
| `flutter analyze --no-pub` | 終了コード0、`No issues found!` | ホスト静的解析のみ |
| `flutter test --no-pub --reporter expanded` | 終了コード0、33成功、0失敗、0スキップ | Firestore実接続や端末は未実施 |
| `python3 tool/audit_public.py` | 終了コード0、38追跡ファイルを検査 | 既知パターンとローカルリンクのみ |
| READMEのApp Store・Google Play・公式サイト | 2026-12-08に各URLのHTTP 200を確認 | 将来の公開状態は保証しない |
| Flutter SDKタグ | `3.50.0`が上記revisionと一致 | CIが同じrevisionを取得する前提 |

初期Private版のGitHub Actionsは成功したが、公開前監査で履歴を作り直し、リポジトリ自体も再作成したため、その実行履歴は現在のリポジトリには存在しない。iOS Live Activityは参照用Swiftソースのみで、ここではXcodeビルドや実機検証を行っていない。

## 公開前再検証（2026-12-09）

macOS、Flutter 3.50.0 / Dart 3.14.0。`flutter pub get --enforce-lockfile`、`dart format --output=none --set-exit-if-changed lib test tool`、`flutter analyze --no-pub`、`flutter test --no-pub --reporter expanded` はすべて終了コード0。解析警告0、テスト33成功・0失敗・0スキップ。再作成後の新リポジトリでは[GitHub Actions run 48107707022](https://github.com/jcm2bd9rn5-cyber/strive-engineering-showcase/actions/runs/48107707022)が依存取得・整形・解析・テスト・全履歴監査を通過した。これはホスト検証であり、実Firestore・ネイティブLive Activity・端末での動作確認ではない。
