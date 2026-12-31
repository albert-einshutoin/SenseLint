# E22 工程が求める事実と判定条件

請求担当者を台帳 A の行 a と指定記録 B の行 b の両方で確認する。a だけが届き、その範囲で全員が同じ人物を確認しても、工程が要求した b の確認は残る。a と b の出典が逆なら出典集合は同じでも拒否する。**工程の要求を申告された候補や結果から作らない**。

[設計](design.md#担当と連携) · [単体 API](contract.md#工程ごとの必須行) · [ホストへの引き渡し](standalone.md#suisui-への引き渡し) · [再検査の条件](roadmap.md#出典と因果の検証)

## 固定版の文書と実装

### Noodle

- [スケジューリングの説明](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/docs/concepts/scheduling.md#L7-L16)ではレジストリ検証後に昇格する。固定版の [prepareOrdersForCycle](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/loop/loop_cycle_pipeline.go#L257-L279) は [提案の読込みと保存](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/loop/loop_cycle_pipeline.go#L31-L71) の後に [normalizeOrders](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/loop/loop_cycle_pipeline.go#L298-L325) を呼ぶ。[consumeOrdersNext](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/loop/orders.go#L302-L352) での形式検査と後段の登録照合は別の時点にある。保存や昇格の観測だけで、照合済みとは判定できない。
- [compact 形式の展開](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/internal/orderx/compact.go#L37-L111) は未知項目を拒否し、`do` と `prompt` の両方が空ならエラー。`do` の周囲の空白を除き、状態を補う。[注文の正規化](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/internal/orderx/orders.go#L156-L253) は欠損 ID の注文を落とし、同一ファイルの重複 ID を拒否。登録外の工程を除いて有効な工程を残し得る。自由記述の工程と起動用 schedule に例外がある。[展開の試験](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/internal/orderx/compact_test.go#L177-L249)と[欠損 ID と起動時の試験](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/loop/orders_test.go#L538-L628)も確認した。
- [復旧時](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/loop/reconcile.go#L400-L422)はマージ情報がなければ失敗にし、既に統合済みか、再処理できるかを分ける。[欠測試験](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/loop/loop_merge_reconcile_test.go#L608-L671)と[失敗注文の整理](https://github.com/poteto/noodle/blob/82d2921c52370f23f29086de81ccfb600939c037/loop/reconcile_test.go#L63-L98)が確認するのは工程状態。SenseLint は必要な証拠の欠測を補完しない。注文管理や再実行を取り込まない。

### TAKT

- [ワークフローの説明](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/docs/workflows.ja.md#L354-L377)の意味ラベル、状態式、集約、論理積を区別する。[候補の重複除去](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/src/core/models/workflow-rule-condition.ts#L175-L201)と[実行後の評価](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/src/core/workflow/engine/post-execution-rule-evaluator.ts#L27-L55)を見ると、先行する機械条件だけで決まる場合があり、意味ラベルが一種類なら `auto_select` できる。表の「status judge」は全件の判定器実行を意味しない。[対応試験](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/src/__tests__/post-execution-rule-evaluator.test.ts#L61-L122)もこの差を検査する。
- [RuleEvaluator](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/src/core/workflow/evaluation/RuleEvaluator.ts#L21-L47) は記述順の初一致。`approved && when(false)` が不成立でも後続の `approved` は成立し得る。[試験](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/src/__tests__/rule-evaluator.test.ts#L31-L72)でルールなしの `undefined` と全件不成立の例外を区別。[通常の完了時に遷移を解決できない場合](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/src/core/workflow/engine/WorkflowEngineStepCoordinator.ts#L461-L475)の例外も [rule_no_match](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/src/core/workflow/engine/WorkflowRunLoop.ts#L575-L585) となる。[when](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/src/core/workflow/evaluation/when-evaluator.ts#L81-L127) は裸の値に真偽型を要求し、[未定義の参照](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/src/__tests__/rule-evaluator-when.test.ts#L39-L69)は単なる偽と異なる。
- [固定の並列工程](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/src/core/workflow/evaluation/AggregateEvaluator.ts#L46-L74)は一致した条件式を比較する。未出力の枝は一致せず、エラー終了した枝には専用ラベルがある。[集約試験](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/src/__tests__/aggregate-evaluator.test.ts#L70-L90)と[順序・個数の試験](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/src/__tests__/aggregate-evaluator.test.ts#L235-L282)も確認した。[動的な参加集合](https://github.com/nrslib/takt/blob/1157cb9112e3956f3ab793b12a7712fb8cc0a02b/src/core/workflow/evaluation/AggregateEvaluator.ts#L76-L91)は選択時の記録に依存する。実行した枝が全て一致しても必要な出典が全てあるとは限らない。

## 同じ反例の再生

[単一の比較プログラム](../research/observation/Stages.swift)で30件の入力と期待結果を固定した。すべて合成。1件は同一の要求、観測、端末 d の報告、原行確認、指定権、照合 ID、版と、比較用のラベルからなる。正例は通常、行順反転、別の意味ラベル、同じ対象の追加証言。工程は `contacts/v1`、主語 c、対象 p、必須行 a→A と b→B を固定する。負例は欠落、未確認、出典交換、別対象、別パック、別要求、旧版、撤回、未観測、矛盾、異なる型・役割、重複など。試験用のホストは意図的に候補と同じ観測・審査を作り、全体が一緒に誤る場合を含めた。

Swift は実装を呼び、v1 の `valid`、E21 と E22 の非空結果を数える。外部2製品は固定版を読んで作った**代理実装**。各方式に同じ例を投影し、注文が残る、または肯定側条件が成立する件数を数える。両製品はこの業務の事実を判定しない。負例での一致は、その信号を確定の代用にした場合に残る穴であり、両製品の不具合率や精度比較ではない。

| 方式 | 正例4件で一致 | 負例26件でも一致 |
| --- | ---: | ---: |
| Noodle の注文正規化相当 | 4 | 23 |
| TAKT の単一ラベル相当 | 4 | 26 |
| TAKT の選択ラベル相当 | 3 | 26 |
| TAKT の `when` 相当 | 4 | 24 |
| TAKT の選択ラベルと `when` の積 | 3 | 24 |
| TAKT のガード後に同じ単一ラベルを再掲 | 4 | 25 |
| TAKT の固定枝 `all` / `any` 相当 | 4 / 4 | 20 / 25 |
| SenseLint v1 / E21 / E22 | 4 / 4 / 4 | 17 / 11 / 0 |

- Noodle は主語を注文 ID、各行の関係を `do` とした1注文。登録済みは `billing_contact` のみで自由記述なし。`mixed-role` では1行残るが、v1 は `wrong_relation` となる。`padded-role` で前後空白を除くと受理可能になるため、識別子の補正を採用しない。
- TAKT は正常終了直後を仮定。二択の場合の選択は `different-label` だけ `needs_fix`、ほかは `approved` と事前設定した。`when(context.check.complete)` の値は complete なら真、partial なら偽、unknown は参照を供給しない設定。`partial` では積だけなら未一致、同じラベルを後続に置くと一致する。`unknown` は参照エラーとして数えた。固定枝 a・b の最初の同名行が confirmed なら肯定ラベルとした。b が欠けたままでも `any` は成立し、`all` でも出典交換や取消は検出しない。ラベルは証拠に昇格させない。
- E21 が非空となった負例は、b の欠測・推定・明示・他 ID への置換、出典交換・大小差、主語・対象・パック・要求の違い、古い要求版。E21 は受け取った観測内の整合性を調べる。工程が求めた行を知らないため、この用途では [E22 の照合](../Sources/SenseLint/FactValidation.swift)を必須にする。E22 は全件で個別の期待理由とも整合し、正例で返った ID・出典・対象を検査した。空結果の理由は v1 の `output.reason` を記録した。

## 再現

Apple Swift 6.4.4、arm64 macOS、1ジョブ。通常の Swift 6 開発環境では `OUT` に既存の専用検証ディレクトリを指定する。この Mac では `V=$(~/.local/bin/verify-tmp new) || exit 1` の後、以下を `~/.local/bin/verify-tmp run "$V" /bin/sh -ec '…'` 内で `OUT="$VERIFY_TMP/target"` として実行する。

```sh
swiftc -j 1 -swift-version 6 -whole-module-optimization -parse-as-library \
  -sdk "$(xcrun --sdk macosx --show-sdk-path)" -module-cache-path "$OUT/module-cache" \
  Sources/SenseLint/*.swift research/observation/Stages.swift -o "$OUT/stages"
"$OUT/stages" > "$OUT/stages.json"
swift test --scratch-path "$OUT/spm" --disable-automatic-resolution --jobs 1 --filter StageTests
```

[回帰試験](../Tests/SenseLintTests/StageTests.swift)は単体ライブラリの要求・応答・観測から不正な交換応答、追加行での競合と取消、文脈違い、128行境界も検査する。Satechi の研究記録は `senselint-guards-d20e06d64e1945f9/results/` の `stages.json`（全例と集計）、`checks.json`（版・検証結果・取込対象のハッシュ）。件数のゼロは集計キー省略。外部2製品の起動、上流のテスト実行、モデル判定、動的並列、処理時間・運用成績の測定はしていない。正解を含む入力と必須行をホストが一緒に誤った場合や未報告の撤回は検出できない。
