# E24 版付き語彙と原出典の検査

[設計](design.md#担当と連携) · [再評価](roadmap.md#出典と因果の検証) · [単体の実行例](../README.md#check-a-versioned-vocabulary-locally) · [組込用カーネル](../Sources/SenseLint/FactValidation.swift) · [回帰試験](../Tests/SenseLintTests/VocabularyTests.swift)

倉庫のあるロットに対して検査報告を1〜2件要求し、各報告に独立した原出典が2件必要だとする。[例のロット](../examples/inspection.json)では A と B はホストが確認した原記録、C は A の転載を読んだ AI の推定。確認済みの ID は a と b、仮説は c となる。A を撤回した時点では a と c に影響し、B を含む残りだけを自動的に採用しない。原出典2件は [この語彙](../examples/vocabulary.json) で選んだ条件である。

## 入口と信頼範囲

- Swift 単体の `Product.assess` と `Product.vocabularyChanges` はローカル専用。JSON の `Data` を受け取り、結果も `Data` で返す。[既存の閉じた復号](../Sources/SenseLint/ProductWire.swift)を使う。各入力1 MiB、深さ16まで。未知項目、重複キー、明示的な null は拒否する。任意の式、ネットワーク参照、モデル呼出しはない。組込先は同じ判定を型付きで呼べる。
- `ontology/validate/v1` の2パックと CLI はそのまま。v1 へ既存 AI の出力を渡す場合はホストが `inferred` に固定する。v1 には行の生成元がないのでホスト自身が誤って付けた `confirmed` を識別できない。今回のローカル評価は v1 の交換検査・原行照合・端末照合の代替には使わない。
- ホストが原記録の範囲・仕事・要求・版・主語を独立に固定し、時計、権限、審査、現行版と出典の同一性を保証する。`context.revision` は要求、`vocabularyRevision` は語彙、`sourceRevision` は原記録集合の版。`review` に行ごとの ID、主語、関係、対象、出典と指定権、異議、解消の記録が必要。権限・期限・派生関係をモデルに決めさせない。人やホストが独立に原本を照合できたら別の確認行として記録する。
- `snapshot` はホストが保持する観測記録。モデルが対象を主張する場合も `basis` は `ai`。引用先が本物でも確認に使わない。モデル生成物自体が出典なら `kind` も `ai`。単なる抽出は `basis: extraction`。同じ対象に対する未確認の補足は確認件数を増やさず、別対象の仮説が残れば保留する。
- 全 ID は空白を除く表示可能 ASCII 1〜256文字、大小区別。規則1〜128件、行・出典・審査は各128件まで、異議と解消はそれぞれ合計128件まで。1主語、1語彙、1時点に限定する。

## 判定と影響

1. `namespace` と `revision` を固定し、`subjectType` を照合する。関係ごとに向きと対象型を固定する。`minCount` は0以上、`maxCount` と `minOrigins` は1〜128。最小数が最大数を超える定義、必須対象数と必要原出典数の積の合計が128を超える定義、重複関係は拒否する。
2. 原出典 `original`、転載 `copy`、生成物 `ai` を区別する。`parent` は転載でだけ必須。親は1件で8辺まで。循環は拒否し、親欠落は保留。`withdrawnAt` が判定時刻以前なら転載先まで撤回を伝える。影響する全行を `withdrawnFactIds` に残す。親への逆伝播や同じ表示名による連座はない。複数の原本を含む転載の融合は扱わない。
3. 失効行にも主語・型・関係・審査・出典の照合を行う。時刻は UTC 秒単位。未来の観測は `stale`。`validFrom ≤ at < validUntil` の外側は `inactiveFactIds` に分ける。空区間・逆転・実在しない日時は拒否する。現在有効な行が撤回の影響を受ければ `withdrawn` で全体を停止する。
4. 関係ごとに `checkedOriginal` かつ `confirmed` かつ `original` かつ審査済みの行だけを支持とする。個数は異なる対象 ID、裏取り数は対象ごとに異なる原出典 ID で数える。複数行、転載、別対象の原出典を加算しない。仮説は `hypothesisIds` に分ける。
5. `status` は検出した違反があれば `invalid`、保留理由があれば `unresolved`、ほかは `valid`。`issues` に関係と理由を残し、全体の問題では関係を省略。型・関係・撤回の順に、次に各関係の個数違反を記録し、保留理由を続ける。各関係では確認済みの個数超過を優先する。各 ID 配列は ASCII 昇順。`typedFactIds` は全体が valid の場合だけ確認済みの有効行を含む。任意関係だけの空入力が適合しても確定事実はない。

| 結果 | 理由 |
| --- | --- |
| 違反 | `subject_type_mismatch`、`wrong_relation`、`type_mismatch`、`withdrawn`、`conflict` |
| 保留 | `incomplete`、`missing_parent`、`missing_evidence`、`unknown_authority`、`open_objection`、`unconfirmed_target`、`missing_required`、`insufficient_origins` |
| 呼出し失敗 | 形式・重複・循環は `invalid`、上限超過は `limit`、範囲・仕事・要求 ID・主語・語彙名違い、行差し替え、審査での禁止・撤回は `denied`、版違いと未来の観測は `stale`。結果を破棄し、旧経路へ戻さない |

`withdrawnAt` は出典の撤回履歴を検証するための時刻。審査にある `.withdrawn` はホストが既に禁止した入力であり、影響計算より前に拒否する。未報告の撤回、誤って別原本とされた転載、ホストが一緒に誤った観測と審査の真正性は判定できない。

## 版の比較

同じ名前空間の新しい定義に対し `new.changes(from: old)` を呼ぶ。`added / removed / changed` は関係名の集合差を昇順にしたもの。`subjectTypeChanged` は主体型の変更。関係の並べ替えは変更に数えず、同じ版番号で定義を変えたら `invalid`。別の名前空間への自動対応は拒否する。

`backwardCompatible` は旧版を満たすデータが新制約を満たすための保守的な十分条件。主体型・既存対象型を保持し、関係を削除せず、新規は任意だけ、最小個数・必要原出典数を増やさず、最大個数を減らさない。緩和でも根拠の許容範囲が変わるため再審査する。意味の同一性、名称変更、分割・統合、自動移行の許可は推定しない。既存の観測を別版に差し替えず、ホストが変更した関係と主体型の該当業務を選び再観測する。試験では原出典要件を1から2に変更し、1件では保留、独立した2件で確定した。

## 根拠と対比較

- [W3C SHACL の個数制約](https://www.w3.org/TR/shacl/#core-components-count)と [pySHACL 0.40.2 の MinCount / MaxCount](https://github.com/RDFLib/pySHACL/blob/v0.40.2/pyshacl/constraints/core/cardinality_constraints.py#L92-L197) は値ノード数を評価する。行数と対象数を分離する方法を採用した。
- [PROV-O の派生関係](https://www.w3.org/TR/prov-o/#wasDerivedFrom)と[失効](https://www.w3.org/TR/prov-o/#wasInvalidatedBy)を参考に、派生元と撤回の影響だけを有界に追う。因果推論や出典主体の認証は行わない。
- [OWL 2 の版と注釈](https://www.w3.org/TR/owl2-syntax/#Ontology_Annotations)は版識別と互換性の表明を分ける参考にした。今回の互換判定は上記の閉じた規則に限定する。

[入力生成と実物の pySHACL](../research/observation/vocabulary.py) と [Swift 比較器](../research/observation/Vocabulary.swift) を使用。請求担当29、会議資料29、倉庫の検査報告31の合成89例。各例の期待可否を生成時に固定。事前に同じ入力・原出典・審査条件を与え、結果の確定可否を比較した。強制的に `confirmed` を付けたモデル行、同じ原本の転載、別対象、未解消の異議、古い版、境界時刻も含む。

| 方式 | 例数 | 正例 / 負例 | 誤確定 | 過剰保留 |
| --- | ---: | ---: | ---: | ---: |
| 既存 v1 に表現できる項目だけを投影 | 58 | 20 / 38 | 22 | 4 |
| pySHACL 型・関係・個数 | 89 | 30 / 59 | 40 | 4 |
| pySHACL 出典と時刻を含む制約 | 89 | 30 / 59 | 0 | 0 |
| SenseLint ローカル評価 | 89 | 30 / 59 | 0 | 0 |

v1 は先の2領域だけで既存判定を実行した。新要件に照らした情報不足を示す比較で、従来契約の違反件数ではない。旧経路は例えば未来や終了した候補も競合とし、誤って確認済みとされた生成物の由来は見えない。pySHACL は推論なし。強化した比較器では、期間内であることと裏取り可能な行の対応をホスト側で RDF に投影した。対象数、対象別の原出典数、親をたどる撤回、網羅性・異議・指定権・語彙版は制約で検査した。Swift も同じホスト条件を使った。各例1関係で、審査行は合成した。複数関係、循環、未知項目、版差、上限は Swift の別試験で検査した。

同じ条件で確定可否は同点。SHACL は引き続き比較用に採用し、本番の依存は増やさない。誤確定は負例で確定、過剰保留は正例で確定できないこと。反転や領域違いの類例を含む開発用集合であり、運用精度・速度優位・全制約の等価性は未確認。既存の `make compare` も別に556組一致した。

## 再現

Swift 6.4.4、arm64 macOS、Python 3.13.5、pySHACL 0.40.2、RDFLib 7.6.0、owlrl 7.6.2。既存の比較用環境を読取利用した。[従来の比較依存](../research/observation/requirements.txt)は別版。再現時は上記の3ライブラリを隔離した Python 環境に固定する。Satechi では専用の `V=$(~/.local/bin/verify-tmp new) || exit 1` を用意し、以下を `~/.local/bin/verify-tmp run "$V" /bin/sh -ec '…'` 内で実行する。

```sh
OUT="$VERIFY_TMP/target"
swiftc -j 1 -swift-version 6 -whole-module-optimization -parse-as-library -O \
  -sdk "$(xcrun --sdk macosx --show-sdk-path)" -module-cache-path "$OUT/module-cache" \
  Sources/SenseLint/*.swift research/observation/Vocabulary.swift -o "$OUT/vocabulary"
python3 -B -m research.observation.vocabulary "$OUT/vocabulary" > "$VERIFY_TMP/logs/experiment.json"
make compare
make ci
```

専用領域 `v-2769e4c076814f95`。研究結果は Satechi の `Codex/Research/senselint-vocabulary-2769e4c076814f95/results/` に `experiment.json` と `checks.json` で保存。
