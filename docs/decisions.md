# E27 過去の判断を再利用できる条件

[設計](design.md#担当と連携) · [再評価](roadmap.md#出典と因果の検証) · [組込用カーネル](../Sources/SenseLint/FactValidation.swift) · [回帰試験](../Tests/SenseLintTests/DecisionTests.swift)

「人がスレッドに返信した場合に限る」という判断を、チャンネルの最初の投稿やエージェントの発言に流用しない。検索で見つけた記録が現在も使えるかを、1つの範囲・仕事・対象・問いごとに検査する。答えが「誰にも通知しない」の場合も明示された決定として扱う。

## 固定版と採否

### Cookout

- **P0 状態の分離を採用**　[既読の定義](https://github.com/mattpocock/cookout/blob/489f2febaf3f68b7a5fc38ccff5100c1286306d7/docs/learn.md#L61-L86)では、ack で同じ場所の過去のメッセージまで既読になる。個々の判断を示す証拠には使えない。[起床の説明](https://github.com/mattpocock/cookout/blob/489f2febaf3f68b7a5fc38ccff5100c1286306d7/docs/learn.md#L169-L196)と [runAndRetry](https://github.com/mattpocock/cookout/blob/489f2febaf3f68b7a5fc38ccff5100c1286306d7/app/modules/cli/lib/server/wake-given.ts#L65-L90) では実行後に未読を再確認する。通知を受けたこと、対応したこと、意思決定、操作承認、実行、業務完結をそれぞれ別に扱う。
- **P0 重複排除を限定採用**　[withHeard と withRun](https://github.com/mattpocock/cookout/blob/489f2febaf3f68b7a5fc38ccff5100c1286306d7/app/modules/cli/lib/server/wake-waiting.ts#L67-L99) はメッセージ ID を使い、[withRetried と withRedelivered](https://github.com/mattpocock/cookout/blob/489f2febaf3f68b7a5fc38ccff5100c1286306d7/app/modules/cli/lib/server/wake-waiting.ts#L113-L176) は回数上限と明示的な再配送を分ける。説明には再配送で新規起床1回とあるが、実装は対象の回数を消して再びキューへ入れる。[試験](https://github.com/mattpocock/cookout/blob/489f2febaf3f68b7a5fc38ccff5100c1286306d7/app/modules/cli/tests/server/runner-redeliver.test.ts#L64-L114)は2回失敗後に修復して再配送する。再配送後も失敗したときの総回数を1回と保証する根拠にはしない。SenseLint は同一 ID・同一内容の再掲を1件にする。起床、再試行回数、重複質問の永続的な抑止はホストに残す。
- **P1 適用範囲を採用**　[決定記録の設計](https://github.com/mattpocock/cookout/blob/489f2febaf3f68b7a5fc38ccff5100c1286306d7/docs/agents/decisions.md#L14-L54)と [実例 #101](https://github.com/mattpocock/cookout-decisions/issues/101) を参照。記録が閉じられても、人の返信における `@here` の決定を、エージェントやチャンネル全体に適用できない。[実装側の試験](https://github.com/mattpocock/cookout/blob/489f2febaf3f68b7a5fc38ccff5100c1286306d7/app/modules/sdk/tests/server/here-mentions.test.ts#L72-L143)も参加時点・発言者・投稿位置を区別する。判定の前提にこれらの区別を使う。通知先の選択は行わない。
- **P1 再通知の時刻は担当外**　[停滞通知と延期](https://github.com/mattpocock/cookout/blob/489f2febaf3f68b7a5fc38ccff5100c1286306d7/docs/learn.md#L90-L98)は既読とは別で3日を基準にする。業務ごとの期限や証拠の再取得可能性を知らないため、3日を固定せずホストが再確認する。

### Skills PR #1622

- **P0 記録と検索を限定採用**　[試行 PR](https://github.com/mattpocock/skills/pull/1622) と [decisions.md](https://github.com/mattpocock/skills/blob/6e4d39b9e546c4ab7fd0f1ffb6906f97707a45af/skills/engineering/setup-matt-pocock-skills/decisions.md#L13-L54) は、選択・判断者・版・却下案・置換関係を別々に残し、未決やレビュー待ちを区別する。[レビュー方針](https://github.com/mattpocock/skills/blob/6e4d39b9e546c4ab7fd0f1ffb6906f97707a45af/skills/engineering/setup-matt-pocock-skills/REVIEW-POLICY.md#L3-L15)にも照らし、判断者に決める権限があったか、必要な確認が済んだかをホストが原出典から照合する。検索順位、Issue の開閉、実装済みという印だけでは確定できない。記録・検索・版管理はローカルのホストに置き、外部 Issue は必須にしない。
- **P1 集約は表示に限る**　[decision-review の収集と統合](https://github.com/mattpocock/skills/blob/6e4d39b9e546c4ab7fd0f1ffb6906f97707a45af/skills/in-progress/decision-review/SKILL.md#L14-L24)は更新時刻から候補を集め、明示的な置換がなくても後の記録と矛盾する過去の記録をまとめる。[返信とカーソル](https://github.com/mattpocock/skills/blob/6e4d39b9e546c4ab7fd0f1ffb6906f97707a45af/skills/in-progress/decision-review/SKILL.md#L46-L57)は指摘されなかった項目をレビュー済みにする。要約には使えても、後着した選択を勝たせたり無言の項目を決定済みとしたりはしない。複数の有効な答えが異なるときは競合。本人判断が必要な項目の絞り込みはホストが行う。

## 組込用の使い方

以下はホストが記録と審査を別々に確認した合成例。語彙や日時の値は例であり、実際の Cookout の業務規則には依存しない。

```swift
typealias R = SenseLintReviewCore
let context = ProductContext(requestId: "r", scopeRef: "s", workId: "w", revision: "req")
let review = R(scopeRef: "s", workId: "w", sourceRevision: "ledger", complete: true,
    entries: [("d", "thread", "audience", "followers", "board", .verified, [], [])])
let record = R.DecisionRecord(id: "d", subject: "thread", questionRef: "audience", evidenceRef: "board",
    state: .explicit(value: "followers", premises: ["actor": "person", "policy": "v1"],
                     validFrom: "2026-12-25T00:00:00Z", validUntil: "2026-12-30T00:00:00Z"))
let result = try review.assessDecision(context: context, currentSourceRevision: "ledger",
    subject: "thread", questionRef: "audience", currentPremises: ["actor": "person", "policy": "v1"],
    at: "2026-12-25T00:00:00Z", records: [record])
```

- 要求の範囲・仕事は `context`、審査した原記録版は `sourceRevision`、照合時点の原記録版は `currentSourceRevision`。要求版と原記録版は別。主体・対象・問いと前提の全項目をホストが独立に固定する。別の仕事への自動転用は行わない。版を含む前提は ID の辞書で、入力を辞書化する前に重複キーを拒否する。観測の欠落時は `complete` を真にしない。
- `records` は同じ問いの現行集合。安定したイベント ID を使い、既読や訂正は別イベントとする。`entries` は明示回答だけの独立した審査行。順に記録 ID、対象 ID、問い ID、選択した値、原出典 ID、指定権、異議、解消。承認や操作の履歴から明示回答を作らない。判断者、記録の種類・前提・有効期間、出典の真正性はホストが確認する。再配送ごとの異なる ID を独立な証拠として使わない。
- `explicit` は審査行が一致し、指定権を確認済みで、開始時刻を含み終了時刻を含まない期間内に、空でない前提集合とその値が完全一致する場合だけ候補になる。`read`、`handled`、`inferred`、`approval`、`executed`、`completed` は決定を作成も変更もしない。
- 全行を検査し、適用可能な異なる回答の並立は `conflict`。次に期間外、前提違い、`superseded` が残る場合は `invalidated(ids:)`。該当 ID を昇順で返し、古い回答を復活させない。ホストが置換範囲と現行集合を再取得してから再評価する。競合時は問い全体を再確認する。
- `undecided`、`pendingReview`、審査の欠落・余剰、指定権不明、異議未解決、前提が空、検索の網羅性不足、有効回答なしは `unresolved`。回答が一意で条件を全て満たした場合だけ `reusable(value:evidenceRefs:)`。原出典は重複なしの昇順。再利用は判断の参照に限り、実行や送信は承認しない。
- ID は空白を除く表示可能 ASCII 1〜256文字。時刻は UTC 秒。記録、現行前提数、再配送を含む保存前提の合計はそれぞれ128件まで。審査は既存の件数・異議制限を維持。形式違反は `invalid`、上限は `limit`、原記録の旧版は `stale`、対象違い・同じ ID の改変・出典差し替え・禁止・撤回は `denied`。例外時は結果全体を破棄し、従来の語彙検査だけで再採用しない。

## P2 比較と限界

[比較器](../research/observation/Decisions.swift)は25条件を正順と逆順で各1回再生した。50回のうち現在も有効な回答は8回。再配送と明示的な拒否も正例に含めた。正順と逆順が同じ単一記録の例もある。判断者と原出典の確認、網羅性、介入区間は合成した。同じデータを各方式で表現できる範囲に投影した。Cookout と Skills は原典・実装・試験の読取りに限り、比較用の簡略規則を両製品の実測とは扱わない。

| 方式 | 再質問 / 回答済み | 再利用 / 全照合 | 誤適用 / 再利用 | 質問数 | 合成区間の合計 / 終端欠測 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 再利用しない | 8/8 | 0/50 | 算出不能 | 16 | 328秒 / 4件 |
| 履歴があれば直近の明示回答か候補を採る | 0/8 | 48/50 | 40/48 | 2 | 算出不能 / 2件 |
| 最後に届いた明示回答 | 0/8 | 34/50 | 26/34 | 4 | 58秒 / 2件 |
| E24 の語彙検査に明示回答を投影 | 0/8 | 24/50 | 16/24 | 6 | 142秒 / 2件 |
| E27 の判断照合 | 0/8 | 8/50 | 0/8 | 8 | 242秒 / 2件 |

E24 は期間、審査、網羅性と競合を検査するが、別の前提集合や未決の訂正をこの投影では参照できない。主な差は前提変更、審査中、置換、失効した訂正からの復活。16件は新要件に照らした誤適用で、v1 の不具合件数ではない。追加判定は明示的な選択を保持し、不確かな候補の流用を止めた。質問数だけで採否を決めると、この差を見落とす。

[集計](../research/observation/decision_metrics.py)では、模擬ホストが人の確認対象と指定した16回のうち、再利用できなければ1回だけ質問する。既に適用できる回答のある8回で再び質問した割合を再質問率とする。再利用率は全照合に対して、誤適用率は再利用に対して算出する。介入区間は質問した例の模擬開始・終了の差だけを合算する。欠測を0秒とせず、完了区間がない場合や分母0は未算出。実際の応答時間、費用、通知回数、起床回数は測っていない。実運用ではホストが同一業務・問い・前提ごとに再質問の有無、回答の正否、介入開始・終了、欠測を独立に記録する必要がある。

## 再現

Apple Swift 6.4.4、arm64 macOS、Python 3.13.5。Satechi では次のコマンドを使う。取込用の Swift 3ファイルだけで比較できる。v1・CLI・公開 API は変更しない。

```sh
V=$(~/.local/bin/verify-tmp new) || exit 1
~/.local/bin/verify-tmp run "$V" /bin/sh -ec '
  swiftc -j 1 -swift-version 6 -whole-module-optimization -parse-as-library \
    -sdk "$(xcrun --sdk macosx --show-sdk-path)" -module-cache-path "$VERIFY_TMP/target/module-cache" \
    Sources/SenseLint/ProductWire.swift Sources/SenseLint/FactValidation.swift \
    Sources/SenseLint/FactValidationContract.swift research/observation/Decisions.swift -o "$VERIFY_TMP/target/decisions"
  "$VERIFY_TMP/target/decisions" > "$VERIFY_TMP/logs/decisions.json"
  python3 -B research/observation/decision_metrics.py < "$VERIFY_TMP/logs/decisions.json"
  make ci'
```

集計と判定明細は Satechi の `Codex/Research/senselint-decisions-v-76206d1a71fa4401/results/` に保存。
