# E24〜E26 版付き語彙と原出典の検査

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

## E25 依頼対象と原本数

注文 O1 の依頼に対して、注文書と返品票がともに O2 を指すケースを再現した。E24 は対象が一意で独立した裏付けもあるため `valid` となった。そこで [組込用 sameTarget](standalone.md#suisui-への引き渡し) で、別に固定した期待 ID と照合する。v1、CLI、既存の公開 API は変更しない。

- `observed[i]` と `origins[i]` は同じ確認済みの有効行の対象 ID と原本 ID。全対象が期待 ID と一致し、異なる原本 ID が `minimum` 以上なら `true`。両配列が空、原本不足、対象不一致は `false`。同じ原本を何度観測しても1件で、その後の矛盾も検査する。
- ID は既存の空白なし表示可能 ASCII 1〜256文字で、大文字小文字を区別する。配列長の違い、不正 ID、1〜128の範囲外の最低数は `invalid`。配列はそれぞれ最大128件で、超過時は `limit`。不足・不一致の判定前に形式を検査する。
- 原本の同一性、行の対応、観測の網羅性はホストの責任。文字列だけで出典の真正性や未報告の撤回は分からない。表紙と追補のように種類が指定された資料は種類別に必須条件を課す。原本数だけで種類の充足や分納の合計は保証できない。

### 合成入力での確認

Satechi の `Codex/Research/suisui-industries-v-415302f68fc84199/` の `results/review.md`、`results/matrix.md`、`cases.json` を参照。30件中、従来の `results/Bindings.jsonl` に原本比較のある4業種12件を使った。依頼文には具体的な期待 ID がないため、建設の図面 A7、卸売の注文 P3、食品製造のロット L1、EC の注文 O1 を模擬ホストの別入力として固定した。この12件では各文書を別原本とし、対象1件、原本2件以上を要求した。

| 入力 | 件数 | E24 適合 | 依頼 ID も一致 |
| --- | ---: | ---: | ---: |
| 固定入力 | 12 | 9 | 9 |
| 各行と原本を対にした逆順 | 12 | 9 | 9 |
| AI、抽出のみ、先頭原本撤回、期限終了、2件目を転載に変更の各12件 | 60 | 0 | 0 |
| 2文書とも同じ別 ID | 11 | 11 | 0 |
| 2件目を同一原本に変更、または末尾に先頭と同じ原本で別 ID を追加 | 22 | 0 | 0 |

計117通り。固定入力の不成立は表紙のみ、別ロット、別注文の3件。図面 ID が同じで版が違う例や、同じ注文で通貨が違う例は対象条件だけなら成立する。業務全体の完了率には換算しない。試験側の業務判定器や外部サービスは使っていない。

### E25 の再現

Apple Swift 6.4.4、arm64 macOS。専用領域を作り、[回帰試験](../Tests/SenseLintTests/VocabularyTests.swift) と完全検証を実行する。

```sh
V=$(~/.local/bin/verify-tmp new) || exit 1
~/.local/bin/verify-tmp run "$V" swift test --scratch-path "$V/target/spm" --disable-automatic-resolution --jobs 1 --filter VocabularyTests
~/.local/bin/verify-tmp run "$V" make ci
```

117通りの入力と結果は `Codex/Research/senselint-target-v-71cc4ed2e5ed47da/results/replay.json` に保存。事例ごとに単一関係 `ref` の行を作り、`observedAt` と `validFrom` は `2026-12-23T06:05:00Z`、`validUntil` は `2026-12-25T00:00:00Z`。開始時点で照合し、期限終了例だけ終了時点を使う。行は確認済み、指定権あり、異議なしとし、上表の項目だけを変える。E24 の `typedFactIds` に対応する行を同じ順で2配列にして E25 に渡す。空配列では不成立となる。

## E26 別名と訂正版

別々に届いた2件の帳票が同じ原本の旧版と訂正版なら、対象 ID が両方とも正しくても裏付けは1件しかない。また、正式な別名は原本・項目・版の組ごとに変わり得る。[組込用の入口](standalone.md#suisui-への引き渡し)では次の2種類を照合する。

| 入力 | 意味 |
| --- | --- |
| `TargetDocument(source:role:field:revision:value:)` | 観測した文書 ID、役割、帳票様式の版を含む項目 ID、文書の版、記載された対象 ID。1文書で対象を示す項目は1つ |
| `TargetOriginal(document:origin:authority:target:)` | ホストが原本で確認した上の5項目、改名・訂正をまたぐ原本 ID、独立した出典を数えるためのグループ ID、正式な対象 ID |

例えば `partner/v1.key` の `TRAY-701` が `PAL-71` の別名であることは、その版の原本で確認する。別の版・文書や表記の似た欄へは適用しない。ホストは対象業務・確認時点を固定し、指定権と取消を照合した完全な現行集合を提供する。観測から原本の確認記録をコピーして作ると差し替えを検出できない。`authority` は承認権限を付与しない。

1. 全 ID に E25 の形式を要求する。観測、原本記録、必須役割は各128件まで。上限超過は `limit`、形式違反・原本記録内の文書 ID 重複・空または重複した必須役割・1〜128以外の最低数は `invalid`。
2. 正式な対象と原本 ID は E25 を通す。全件が依頼時の期待 ID に一致し、原本と独立した出典がそれぞれ `minimum` 件以上必要。観測と原本記録は文書の5項目が集合として一致し、役割集合も要求どおりでなければならない。完全に同じ再配信は加算しない。
3. 同じ原本の別文書で出典・役割・文書版が違えば、ほかの原本で必要数を満たしても失敗。これらの不足や不一致は `false`。訂正版はホストが旧版の失効を確認し、観測と原本記録の双方を更新してから再評価する。入力順で最新版を決めない。

### 合成帳票の対比較

[Forms.swift](../research/observation/Forms.swift) で、前の12件にはない梱包・荷下ろし票と賃貸更新・確認票の構造化済み項目を用いた。各17条件を観測の正順・逆順で実行。条件ごとに期待値を先に固定し、正例16件、負例52件。逆順が同じになる単一行も含む。

| 同一の合成入力から各入口に渡した情報 | 誤確定 / 52 | 過剰保留 / 16 |
| --- | ---: | ---: |
| E25 に記載 ID とファイル ID を渡す比較用の誤用例 | 40 | 4 |
| E25 に記載 ID と安定した原本 ID を渡す | 36 | 4 |
| E26 でホストの現行原本記録も照合 | 0 | 0 |

版違い、別名の衝突、同じ誤 ID、同じ出典の複数原本、役割の欠落、旧版と訂正版の混在を含む。E25 単独では表現できない条件への比較で、従来契約の違反件数や Suisui 全体の成績ではない。独立した原本記録は合成した。原本の真正性や未報告の訂正、自然言語や OCR からの項目抽出、実運用での精度・費用は測っていない。

### E26 の再現

Apple Swift 6.4.4、arm64 macOS。取込対象の Swift 3ファイルだけで比較器をビルドする。[境界試験](../Tests/SenseLintTests/TargetDocumentTests.swift) は `make ci` に含まれる。

```sh
V=$(~/.local/bin/verify-tmp new) || exit 1
~/.local/bin/verify-tmp run "$V" /bin/sh -ec '
  swiftc -j 1 -swift-version 6 -whole-module-optimization -parse-as-library \
    -sdk "$(xcrun --sdk macosx --show-sdk-path)" -module-cache-path "$VERIFY_TMP/target/module-cache" \
    Sources/SenseLint/ProductWire.swift Sources/SenseLint/FactValidation.swift \
    Sources/SenseLint/FactValidationContract.swift research/observation/Forms.swift -o "$VERIFY_TMP/target/forms"
  "$VERIFY_TMP/target/forms" > "$VERIFY_TMP/logs/forms.json"
  make ci'
```

Satechi の `Codex/Research/senselint-forms-v-e20733cc9b974e88/results/` に判定明細 `forms.json` と集計 `checks.json` を保存。
