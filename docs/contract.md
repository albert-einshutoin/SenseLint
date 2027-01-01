# SenseLint の v1 契約

[概要](../README.md) · [JSON Schema](../contracts/v1/schema.json) · [適合例](../contracts/v1/cases.json)

v1 は会議資料と請求担当者の2種類について、証拠から対象を確定できるか検査します。追加ドメインの[版付き語彙と出典の検査](vocabulary.md)はホスト内で呼び出せる Swift 専用の機能です。v1、CLI には追加していません。

| 操作 | 入力と結果 | 失敗・状態の扱い |
| --- | --- | --- |
| `ontology/validate/v1` | meetings/v1 の会議資料と contacts/v1 の請求担当者を検査 | 確認済みの単一対象だけを確定。推定、競合、網羅性不足を区別。主語の混在は拒否 |

## 入力と判定順

`input` は `packRef, subject, coverage, facts`。各事実は `id, subject, relation, target, targetType, certainty, evidenceRef` を全て持つ。対象は表示名でなく ID で区別する。

| packRef | relation | targetType |
| --- | --- | --- |
| `meetings/v1` | `meeting_document` | `document` |
| `contacts/v1` | `billing_contact` | `person` |

`coverage` は `complete / partial / unknown`、`certainty` は `confirmed / explicit / inferred`。列挙外の値、未知のパック、空の出典 ID は `error.code=invalid`。事実は0〜128件で、超過は `limit`。形式検査後に全行の主語を要求の `input.subject` と照合し、不一致は `denied`、事実 ID の重複は `invalid` エラーとする。別々の事実が同じ対象や出典を指すことはできる。

次の上から最初に該当する行が `output` を決める。既知の違反は網羅性不足より優先する。

| 条件 | status | reason |
| --- | --- | --- |
| 1件でも関係が違う | `invalid` | `wrong_relation` |
| 1件でも対象型が違う | `invalid` | `type_mismatch` |
| `confirmed` が異なる対象を指す | `invalid` | `conflict` |
| `partial` または `unknown`（0件を含む） | `unresolved` | `incomplete` |
| 完全な範囲で0件 | `unresolved` | `missing` |
| 推定・明示も含めて対象が複数 | `unresolved` | `ambiguous` |
| 対象は一つだが `confirmed` がない | `unresolved` | `unconfirmed` |
| 完全な範囲で対象が一つ、確認済みが1件以上 | `valid` | `confirmed` |

各配列は重複なし、ASCII 昇順、最大128件。`candidates` と `evidenceRefs` は判定にかかわらず全入力の対象 ID と出典 ID。`typedFactIds` は `valid` の場合だけ確認済みの事実 ID 全件、それ以外は空。根拠と対象の対応は元の事実 ID からたどる。二つの配列の同じ添字を結び付けない。

## 交換時の検査と責任

単体の内部ポートは交換先に渡す前に、型付き直接判定と同じ入力検査を行う。交換応答の識別子・版・構造・上限を確認し、`output` があれば元の入力から[全項目を再計算](../Sources/SenseLint/FactValidation.swift#L41-L49)する。正しい形式でも候補・出典の欠落や追加、並びの不一致は `denied`。状態・理由・確定 ID の不一致は `invalid` エラー。例えば不完全な入力に `unresolved / missing` を返しても受理しない。交換先の失敗はそのまま伝え、照合のための再計算結果を代用しない。

ホストは行を除く前に範囲と出典を照合し、対象版・指定権・鮮度・取消・異議・網羅性を確認する。同じ人物についての解任通知を肯定的な事実に変換すると v1 では区別できない。根拠を確認できなければ確定に使わない。未着・受領・送信許可はこの操作から導かない。

**単体の Swift 補助 API**　[Product.confirmedFacts](../Sources/SenseLint/Product.swift) は要求と応答に加えて、同じ要求文脈を持つ独立した観測記録を要求形式で受け取る。交換検査後、[行照合](standalone.md#e17-観測記録との照合) により確定 ID ごとの対象と出典を返す。結果が空なら確定なし。エラー時は応答を採用しない。この入口は v1 のフィールド・操作・CLI を変更しない。

**識別子の境界**　v1 の ID は ASCII の大文字・小文字を区別する。ホストが原語彙の規則に基づき同一性を確認してから ID を割り当てる。確定 ID、候補、出典は型付き直接照合でも形式を先に検査する。例えば `K` と等価に比較される Unicode の `K` は `invalid`。ASCII の出典 ID が大小だけ異なる場合も、元の行と一致しないので `denied`。[再現例](registry.md)を参照。

**追加のローカル審査**　指定権が必要な場合は [Product.reviewedFacts](../Sources/SenseLint/Product.swift) にホスト自身の `SenseLintReview` と現在の原記録版を渡す。要求・応答・観測の既存検査を維持する。審査は全行分、最大128行、異議と解消参照はそれぞれ全行合計128件まで。事実 ID は一意、異議・解消参照は行内で一意。同じ行の異議 ID を指定した権限ある解消だけをホストが登録する。全 ID は v1 と同じ形式。欠落・余分な審査行、網羅不足、権限不明、未解消の異議は `uncertain`。無権限・撤回・対応のない解消・対象や出典などの不一致は `denied`、旧版は `stale`、上限超過は `limit`、形式違反・重複は `invalid`。各失敗で全体を破棄する。既存の確度を昇格させない。審査を欠いたまま旧 API へ戻らない。[再生条件と限界](authority.md)を参照。

**複数端末・表の照合**　[Product.reconciledFacts](../Sources/SenseLint/Product.swift) はホストが報告とは別に定めた必須端末1〜16件、照合 ID と現在の原記録版を受け取る。端末報告は最大16件、原行は各端末128件まで。端末 ID 重複、原行 ID 重複、空の必須集合や形式違反は `invalid`。範囲外の端末・撤回・指定権なし・原行の矛盾は `denied`、旧照合 ID または旧版は `stale`。端末や原行の欠落、余分な原行、異議集合の差、未確認・抽出のみの原行は `uncertain`。上限超過は `limit`。証拠が不十分なときに単一審査へ戻らない。その他は既存の審査と同じ。v1 通信に端末情報を載せない。[失敗例](reconnect.md)を参照。

## 工程ごとの必須行

単体 Swift の [Product.stageFacts](../Sources/SenseLint/Product.swift) は `reconciledFacts` と同じ引数に `requirement: SenseLintReview.StageRequirement` を加える。工程の側で先に固定した `requestId, scopeRef, workId, revision, packRef, subject, target, rows` を渡す。`target` は特定対象ならその ID、一意な対象を探索するときだけ `nil`。`rows` は必須の `(id, evidenceRef)` を1〜128組、事実 ID は一意。同一出典の複数行を独立した証人の数とはみなさない。

要求文脈・語彙・主語の一致と E21 の全行検査を要する。型と役割はパックで決まる。必須 ID と出典の組が異なる場合は `denied`。v1 で確定行がなければ空。確定対象と指定対象の違いは `denied`、確定行に一部の必須 ID がなければ `uncertain`。要求版違いは `stale`、条件の空の行集合・ID 重複・識別子形式違反は `invalid`、上限超過は `limit`。成功時は必須行だけを事実 ID の ASCII 昇順で返す。追加行の競合や撤回は省略しない。空結果とエラーから確定を導かず、条件を緩めて再試行しない。[工程の比較](guards.md)はローカル呼出しに限り、v1 の操作・フィールドを変更しない。

## 呼び出し

- UTF-8 JSON Lines。1行にオブジェクト1個。標準入力を閉じずに次の要求を送れる。JSON文字列内の改行はエスケープする。応答順は受領順。
- 要求の `schema` は該当ファイルの `$defs.Request.properties.schema.const`。ほかに `requestId, scopeRef, workId, revision, input` が必須。同じ業務を複数製品が扱うため、照合には操作名も含める。IDは権限を付与しない。
- 通常の応答は要求の `requestId, scopeRef, workId` と要求の版を示す `expectedRevision` を返し、`output` または `error` を含む。応答の `schema` は常に `ontology/validate/v1`。未対応の操作を正しく復号できた場合にもこのIDで `error.code=unsupported` を返す。`transportError` の応答は識別子を含まない。要求と異なる範囲・業務は拒否する。古い版は採用せず、ホストが再観測する。
- JSON Schema Draft 2020-12のローカル参照のみ。未知項目、重複キー、明示的なnull、末尾カンマは禁止。整数は小数点・指数なし。IDは空白を除く表示可能ASCII 1〜256文字。UTCは秒単位の `YYYY-MM-DDTHH:mm:ssZ`。期間は半開区間。対象欄の文字数と原文位置はUnicodeスカラー単位。
- LFを除き1メッセージ1 MiB、最大深さ16。型付き入力にもUTF-8 JSONに変換したサイズの上限を適用する。操作別の件数上限を優先する。列挙結果が0件でも網羅性を仮定しない。
- `error.code` は invalid（入力不正）、denied（範囲・権限不一致）、unsupported（未対応）、stale（古い版）、limit（上限）、unavailable（一時利用不能）、cancelled（取消）、uncertain（照合要）。`reason` は機密を含まない理由コード。要求を安全に復号・照合できない場合の `transportError` は invalid または limit のみ。呼び出し失敗時に別実装を自動実行しない。
- 追加フィールドも厳格な読取側と調整する。互換性を壊す変更は次の版に分離する。ホストは交換先の版、上限、動作場所を採用前に照合し、信頼したローカルの処理先に限って資料を渡す。
