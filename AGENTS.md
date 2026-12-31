# SenseLint の開発と設計

日本語で回答する。新しいチャットでも、設計や仕様の相談は [設計書の「担当と連携」](docs/design.md) から再開する。前のチャットやSuisuiのチェックアウトは不要。

- 本製品が担う操作は `ontology/validate/v1`。現在の挙動は [契約](docs/contract.md)、[スキーマ](contracts/v1/schema.json)、[適合例](contracts/v1/cases.json) と実装から答える。目的、分担、回答済みの前提を聞き直さない。
- 技術的に比較できる点は [設計書](docs/design.md) と [ロードマップ](docs/roadmap.md) を基に、反例・測定方法・推奨案を示す。未決の比較項目をそのまま質問一覧にしない。推奨案を合意や実装済み機能と混同しない。
- 未解決の判断が今の依頼に影響し、本人の選好や権限に依存するときだけ、具体例と選択の影響を添えて一度に一問に絞る。必要な承認は維持する。
- 設計書を更新するときは「担当と連携」に決定と理由を残し、解消した論点を外す。入出力や責任分担が変わる場合は、ホストとの互換性と影響範囲も記す。

## CI と配布の正本

Swift 6、macOS 14 以上、Python 3.10 以上。開発依存は [requirements-dev.txt](requirements-dev.txt)。SwiftPM に外部依存はない。通常の開発環境は [README](README.md) を参照。下記は [Makefile](Makefile) から実行する。Satechi の Mac は空きを先に確認し、専用の `V=$(~/.local/bin/verify-tmp new) || exit 1` を作成後、各検証を `~/.local/bin/verify-tmp run "$V" make ci` の形で実行する。SwiftPM の出力先は `$VERIFY_TMP/target/spm`、通常は `.build`。ビルドは1ジョブ。

| 目的 | コマンドと範囲 |
| --- | --- |
| 完全検証 | `make ci`。差分に依存せず文書、選択規則と CLI 通信の単体試験、生成契約、Swift 全試験、release、CLI 適合・境界、合成例、配布内容を検査 |
| 変更範囲 | `BASE_SHA=<基点の40桁SHA> make ci-plan` は表示のみ。`BASE_SHA=<同じSHA> make ci-pr` は選択結果を実行。未コミット変更の検証は `make ci` |
| 信頼境界 | `make security`。入力・交換・観測の負例、部分応答や重複キーを返す子プロセスの試験、release CLI の不正入力と復帰。UI はなく、CLI の端から端までの試験は `verify.py` |
| 設定変更 | `actionlint .github/workflows/ci.yml` と `python3 -B -m unittest script.test_plan script.test_stream` の後に完全検証。macOS 専用のため Linux 用 `act` の対象なし |
| 研究の再検査 | 規則変更時は Lean 4.37.1 を PATH に設定して `make proof`。競合比較は別環境に [比較依存](research/observation/requirements.txt)を入れて `make compare`。いずれも本番依存に含めない |
| 配布の準備 | `make release` はローカル CLI。明示的な準備時のみ `make dist` で完全検証後にローカルアーカイブを作成。公開・署名・タグは別工程 |

[選択規則](script/plan.py)は基点と HEAD の merge-base から NUL 区切りの差分を取得する。既知の説明文書だけの変更（M）で `make docs` を選ぶ。契約・実装・試験・設定・新規・削除・改名・未知・空差分・取得失敗・解析失敗・選択器異常は `make ci`。選択した検査の失敗を別の成功で覆わない。

[GitHub Actions](.github/workflows/ci.yml)は main への push で完全検証、main 向け PR で変更範囲検証。必須チェック候補は `CI / SenseLint`。同一 PR の古い実行を中止し、読取権限・固定 SHA の公式 action・pip 依存キャッシュのみを使う。秘密や実データは渡さない。ブランチ保護の登録、hosted 実行、他製品の取込は別担当。
