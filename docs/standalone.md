# 独立検証と原記録の照合

2026-12-31。開発版 [0.1.0-dev](../VERSION)。[設計](design.md#因果と証拠の扱い) · [評価計画](roadmap.md#出典と因果の検証) · [開発コマンド](../AGENTS.md#ci-と配布の正本)

## E17 観測記録との照合

**何を防ぐか**　同じ人物を指す確認済みと推定の2行で、出典だけが逆になる場合を考える。v1 は両方とも同じ人物を返す。別の人物が候補から抜けた場合にも、残った人だけで `complete` と申告すれば確定し得る。[E13・E14 の反例](evidence.md#e13-候補を落とすと何が変わるか)をそのまま負例に使った。

1. ホストが、許可範囲で原記録の版、指定権、取消・異議、欠落の有無を検査する。要求への加工前に、その判断に対応する全行を事実 ID と結び、同じ要求文脈で別に保持する。
2. 既存 v1 で判定する。単体の Swift 利用者は、[Product.confirmedFacts](../Sources/SenseLint/Product.swift) に要求、応答、保持した観測記録を渡す。観測記録は要求と同じ v1 形式でローカルに渡し、交換相手に送らない。
3. 外側の操作名、要求・業務・範囲 ID と要求版を検査し、交換応答は既存ポートで照合する。[カーネル](../Sources/SenseLint/FactValidation.swift)は型付きで直接呼ばれる場合にも応答を再検査する。語彙・主語と事実 ID ごとの全フィールドを比較し、推定・明示も含めて照合する。配列順だけの違いは許す。
4. 既知の行違いは `denied`。欠落・余分な行・網羅性の差は `uncertain`。ID 重複は `invalid`。成功時は元の行に戻した確認済み ID・対象・出典を ID 順で返す。両方が同じ不完全観測や競合であれば正当な非確定として空配列を返す。エラー時に未照合の応答へ戻さない。

**限界**　この照合は2つの入力の対応しか保証しない。両方が同じ誤った `confirmed` や `complete` を持つ場合、原記録の真正性、取消や未報告の別対象を検出できない。要求版は原記録版を代用しない。未着、受領、承認、送信の推論には使わない。CLI と `Product.respond` は従来どおり単一の要求を処理する。

## E18 pySHACL との比較

**一次資料と実装**　[SHACL Core の equals](https://www.w3.org/TR/shacl/#EqualsConstraintComponent) はプロパティ値の集合を比較する。[pySHACL 0.30.1](https://pypi.org/project/pyshacl/0.30.1/) の [EqualsConstraintComponent._evaluate_property_equals_rdflib](https://github.com/RDFLib/pySHACL/blob/v0.30.1/pyshacl/constraints/core/property_pair_constraints.py#L135-L151) では両方向の集合差を検出し、[MaxCountConstraintComponent.evaluate](https://github.com/RDFLib/pySHACL/blob/v0.30.1/pyshacl/constraints/core/cardinality_constraints.py#L174-L183) では値の個数を上限と比較する。実行した配布物でも該当実装を確認した。

**条件**　[比較器](../research/observation/compare.py)が同じ合成の要求と観測記録を Swift と pySHACL に渡す。Swift は [Probe](../research/observation/Probe.swift) から実際の `Product.respond` と `Product.confirmedFacts` を呼ぶ。pySHACL は RDFLib 7.1.4、owlrl 7.1.4、推論なし、拡張なし、最初の違反で打ち切らない。語彙ごとに形状を固定し、共通の主語 s、必要な役割・型、網羅性、対象1個、確認済みあり、ヘッダーと行 ID 集合の一致を求める。さらに行 ID をノードにし、各フィールドで要求と観測の値集合を照合する。RDF への変換と制約は本検証で作成し、判定には実物の `pyshacl.validate` を使った。

| 入力対 | 件数 | Swift の結果 | pySHACL 適合 |
| --- | ---: | --- | ---: |
| E13 の2語彙・2行を正逆にした対照。要求と観測は同じ | 504 | 確定48、非確定456 | 48 |
| 別対象を落として網羅済みのままにした要求と、元の全行 | 24 | uncertain 24 | 0 |
| 文脈・各項目・出典交換・不足・部分観測・順序変更 | 28 | 確定2、denied 20、stale 2、uncertain 4 | 2 |

**実測と採否**　確定可否は事前の期待値に対し双方556/556一致。確定50、非確定または拒否506。順序変更だけの正常例を両方が通し、切り詰め24件と出典交換2件は両方が拒否した。Swift はエラー区分も事前値と照合した。共通の判定で優位差はなく、Swift を継続し、pySHACL は外部の比較用に採用する。[前回 E3](references.md#e3-競合と基準式) と異なり独立した観測行との比較を含む。

同じ値を繰り返す要求も含む。入力は整形式・ID 重複なし・許可した2語彙の範囲。RDF の集合化で重複が消えるため、原文の重複キー・重複 ID 拒否、応答の照合、理由・配列の生成、速度や記憶量は同等とみなさない。SHACL が自動的に出典を検証するわけではない。次に未使用例で比較する場合は同一の原記録投影と期待値を固定し、誤確定1件で候補を止める。いずれも実データの正答率は未評価。

## 再現と配布

macOS arm64、Apple Swift 6.4.4、Python 3.13.5、jsonschema 4.26.0。製品ディレクトリで [開発依存](../requirements-dev.txt) を用意する。Satechi の Mac では以下を使う。比較依存は一時領域だけに置く。検証終了後に継続利用がなければ共通規約に従って完了扱いにする。

```sh
df -h /Volumes/Satechi
V=$(~/.local/bin/verify-tmp new) || exit 1
~/.local/bin/verify-tmp run "$V" make ci
~/.local/bin/verify-tmp run "$V" python3 -B -m pip --isolated install --no-compile --no-cache-dir --only-binary=:all: --target "$V/target/deps" -r research/observation/requirements.txt
~/.local/bin/verify-tmp run "$V" env PYTHONPATH="$V/target/deps" make compare
```

比較に SwiftPM のキャッシュは不要。CI は検証環境の外でも [Makefile](../Makefile) から実行できる。配布候補には単体 CLI、VERSION、ライセンス、README、契約説明、例、スキーマと適合例の8点を含める。開発・比較依存、ホストの情報は含めない。パッケージの版は開発用の仮置きで、公開済みの版を意味しない。GitHub Actions は [checkout v6.0.2](https://github.com/actions/checkout/commit/de0fac2e4500dabe0009e67214ff5f5447ce83dd) と [setup-python v6.2.0](https://github.com/actions/setup-python/commit/a309ff8b426b58ec0e2a45f0f869d46889d02405) を SHA で固定した。hosted CI、署名、公証、公開は本検証の対象外。

### 今回の実行記録

専用領域 `v-859b4d93a1f74f18` で新規の観測照合4試験を先に実行した。上の比較は `make compare` と同じコンパイル・実行コマンドを直接呼び、出力先を専用領域の `target/probe` とした。集計とファイル指紋は Satechi の `Codex/Research/senselint-standalone-859b4d93a1f74f18/results/` に保存した。

- `actionlint .github/workflows/ci.yml`（1.7.12）が初回に検出した YAML の引用符漏れを修正し、再検査に成功。選択規則の2試験は合成差分と取得失敗の模擬。基点なし、選択器の失敗でも `make ci-plan` は `make ci` を選んだ。実 PR の差分・hosted 実行は未確認。
- `DIST="$V/target/distribution" make dist` が完全検証を含めて成功。生成契約一致、Swift 14件、適合18件、境界15件、E13 の504件と欠落24件、E15・E16 の模擬各32件、アーカイブ8項目を検査した。SHA-256 を照合して展開し、同梱例から `valid / confirmed` と `pdf1` を確認。配布候補の作成は一時領域に限った。
- README の Swift 例を release モジュールに対して型検査した。単独の swiftc が選んだ SDK 27.0 は SwiftPM の 27.3 と不一致だった。同じコマンドに `-sdk "$(xcrun --sdk macosx --show-sdk-path)"` を渡し 27.3 で成功。OS 設定は変更していない。v1 の判定式は不変で、Lean 4.37.1 の実体がなく今回は証明を再実行していない。E10 の証明は今回の行照合には及ばない。

### CLI 応答検査の追試

初回の完全検証後に [verify.py](../verify.py) と [bench.py](../bench.py) を追加修正した。旧検査で先頭の `{` だけを返し6.1秒後に終了する子を使うと、5秒で停止せず、それぞれ6.16秒・6.15秒後の復号エラーとなった。旧検査では、正しい `status` の前に同じキーをエスケープ表記で追加し誤った値を入れた19応答も合格した。

[共通の読書き](../script/stream.py) では単調時計で送信から応答の LF までを5秒に制限し、各部分の到着で延長しない。適合試験の連続した要求群には30秒の上限も置く。LF を除き1 MiB 超過、途中 EOF、余分な出力、入れ子を含む重複キーは失敗。異常時は子の終了・回収まで行う。最後の要求だけは従来どおり LF なしの EOF で渡す。

- `python3 -B -m unittest script.test_stream` の[4試験](../script/test_stream.py)が成功。タイムアウトの負例では試験中だけ0.4秒に短縮。停止・小分け出力、未読の大入力、子回収、上限ちょうどと超過、重複キーを検査した。
- 同じ release 実行物に `python3 -B verify.py "$CLI"` で18件と境界15件が成功。`python3 -B bench.py "$CLI"` は初回と後続10,000件が全て正解。後続 p50 は72,875 ns、p95 は164,834 ns。共用環境で1回の参考値。クライアントの送受信方法が変わったため旧測定との速度比較には使わない。
- 合成例の E13・E15・E16 は集計一致。E10 の CLI 317件は全件一致。判定本体に変更はなく、競合比較と Lean は再実行していない。今回の研究結果は `Codex/Research/senselint-standalone-859b4d93a1f74f18/results/` の初回集計と追試記録に分けた。

## Suisui への引き渡し

**E27 更新**　取込5件のうち変更は `FactValidation.swift` のみ。5件の SHA-256 は `10cd0f8ed4354e4f6a45ecfb55f733d32dc1529de84dae04044ae340aa8a41c6`。[組込用の判断照合](decisions.md#組込用の使い方) は `review.assessDecision(context:currentSourceRevision:subject:questionRef:currentPremises:at:records:)` を呼ぶ。審査行は明示回答だけ、記録は同じ問いの未決や確認待ちも含める。`reusable` 以外から回答を採用せず、再利用できても操作承認を省かない。取込と業務全体の検証はホスト側で行う。

**E26 更新**　取込5件の変更は `FactValidation.swift` だけ。5件の SHA-256 は `770cd32d4a352318336df4e51503744cfd31a4fb4ce7bae451adf8a4d91a1b88`。帳票の版・別名・出典を検査する場合は、次の [型付き照合](vocabulary.md#e26-別名と訂正版) を使う。既存の4引数の呼出しは従来の対象と原本数だけを検査する。

```swift
let matches = try SenseLintReviewCore.sameTarget(
    expected: requestedID, observed: readings, originals: currentOriginals,
    requiredRoles: rule.roles, minimum: minimumIndependentSources)
```

`readings` は `[SenseLintReviewCore.TargetDocument]`。原本の審査、対象範囲・有効時刻・撤回・網羅性の確認を済ませたホストが、観測と独立して全件の `[SenseLintReviewCore.TargetOriginal]` を用意する。現行原本が不足・不明のときや判定が失敗したときは旧入口に戻さない。原本が訂正されたら改めて現在の集合を確認する。Suisui への取込と接続は別工程。

**E25 更新**　取込5件の変更は `FactValidation.swift` の内部関数だけ。5件の SHA-256 は `5f2bc513a3fd7d9f657c3a16158dd76bafdee976b76b6c887d49730ae912aff9`。対象を事前に指定した業務では、下記 E24 の `assessment` が `valid` であることを確認し、同じ観測の全行から必須の関係ごとに[依頼対象を照合](vocabulary.md#e25-依頼対象と原本数)する。

```swift
let confirmed = Set(assessment.typedFactIds)
let facts = snapshot.rows.map(\.fact).filter { $0.relation == rule.relation && confirmed.contains($0.id) }
let matches = try SenseLintReviewCore.sameTarget(
    expected: requestedID, observed: facts.map(\.target),
    origins: facts.map(\.evidenceRef), minimum: rule.minOrigins)
```

`requestedID` と `rule` は依頼受付時に固定する。対象 ID で行を先に絞り込まない。`false` または例外のときは対象一致として扱わない。E24 のみの判定へ戻さない。

**E24 更新**　取込5件中、変更は `FactValidation.swift` のみ。5件の SHA-256 は `ab6813003b4a1bcf51a9280406b2664779b41ea62eb6668304d7046ae66cd392`。[型付き照合](vocabulary.md)に使う `SenseLintReviewCore.Vocabulary` と `SenseLintReviewCore.Snapshot` はホストの原記録・審査・範囲から用意する。AI 出力は `basis: .ai` とし、原行確認済みへの書換えを許さない。非取込の `Product.swift` は単体 Swift の補助窓口。固定値の取込、実際の交換検査、再観測はホスト側で別途検証する。

```swift
let changes = try vocabulary.changes(from: previous)
let assessment = try review.assess(snapshot, vocabulary: vocabulary, context: expectedContext,
    subject: subjectID, currentSourceRevision: currentLedgerRevision, at: hostUTC)
```

互換でも別版の観測は再使用しない。確定に使えるのは `valid` の `typedFactIds` のみ。保留・拒否時に v1 単独の判定へ戻さない。

**E23 更新**　[失敗履歴の評価例](learning.md#組込用の使い方)を追加。取込5件のうち変更は `FactValidation.swift` のみ。5件の SHA-256 は `da4bc6bac51dd8f8f873757f25b74ca6b79701a638dcc841b4340671a3c51cd0`。ホストが同一の失敗・原因を固定し、原出典単位の審査を用意して `review.assessLearning(context:currentSourceRevision:failureRef:causeRef:purpose:)` を呼ぶ。診断は `.diagnosis`、規則の提案は `.ruleChange`。結果から権限や操作を導かない。v1、CLI、単体公開 API は不変。

**E22 更新**　[工程の必須行](guards.md)で変更した取込対象は `FactValidation.swift` のみ。5件の SHA-256 は `db17b6bfa2d36b7b2e55fc29796dda9e2ba08e64df5e7d3b3289c0c2de020818`。単体公開用の `Product.swift` は取り込まない。ホストが独立に保持する工程の要求と実際の交換文脈を分け、観測文脈と交換応答を確認した上で、次の内部 API を使う。

```swift
let requirement = SenseLintReviewCore.StageRequirement(
    context: expectedContext, packRef: "contacts/v1", subject: contractID,
    target: nil, rows: [("a", "A"), ("b", "B")])
let rows = try SenseLintReviewCore.stageFacts(
    for: input, output: output, observed: snapshot, context: actualContext,
    currentSourceRevision: currentRevision, requiredDevices: roster,
    round: freshRound, witnesses: reports, requirement: requirement)
```

例の `nil` は請求担当者の一意な探索。特定人物を照合する工程では対象 ID を事前指定する。必須行を固定できないとき、空結果、エラー時は確定なし。報告の一部だけを採用したり、E21 や v1 だけで判定し直したりしない。実際の取込と統合試験はホストが行う。

**E21 更新**　[再接続の照合](reconnect.md) で取込対象5件中 `FactValidation.swift` の internal `SenseLintReviewCore` だけを更新した。5件の SHA-256 は `f9e0ff9b5f7e9e707cef1398d6a219d9d11836c34a11c26cd12f4af21ed01b09`。単体ライブラリの公開型は引き続き非取込の `Product.swift`。ホストは文脈と原記録を独立に照合し、複数端末や表の抽出が関わる業務では `SenseLintReviewCore.reconciledFacts(for:output:observed:context:currentSourceRevision:requiredDevices:round:witnesses:)` を呼ぶ。各 Witness は device、round、review、originals。原表の行・列・意味まで別に照合できた場合だけ各 Original の `independentlyChecked` を真にできる。再接続時にホストが新しい照合 ID を発行し、ホストが認証し権限を確認した端末ごとに改めて観測する。欠測時に端末を除外せず、過去の許可や単一審査へ戻さない。実際の取込・運用可否は統合側で別に検証する。

**E20 更新**　[権限・取消の照合](authority.md)で下記5件中 `FactValidation.swift` に internal の `SenseLintReviewCore` を追加した。新しい5件の SHA-256 は `287ec4c0f016e397e06ba7bc0cb46f6f1ffc842a19179d6ce502c0419c04f0a5`。公開ラッパーの `SenseLintReview` と `Product.reviewedFacts` は非取込の `Product.swift` だけに置く。ホストでは元の交換・観測文脈を照合後、独立に確認した各行、範囲、仕事、原記録版、網羅性で `SenseLintReviewCore` を構築し、`reviewedFacts(for:output:observed:context:currentSourceRevision:)` を呼ぶ。原記録版を要求版で代用しない。厳密な審査が必要な業務で失敗・未取得の場合は未審査の経路に戻さない。旧来の v1 判定単独から権限の有効性は分からない。

取込対象は次の順で各ファイルのバイト数を8バイトのビッグエンディアンで内容の前に付けて連結する。

1. [schema.json](../contracts/v1/schema.json) 変更なし
2. [cases.json](../contracts/v1/cases.json) 変更なし
3. [ProductWire.swift](../Sources/SenseLint/ProductWire.swift) 変更なし
4. [FactValidation.swift](../Sources/SenseLint/FactValidation.swift) E17 で照合関数を追加。E19 で型付き出力検査と観測 ID の重複検出を修正
5. [FactValidationContract.swift](../Sources/SenseLint/FactValidationContract.swift) 変更なし

[E19](registry.md) の5ファイルの SHA-256 は `ede9fa98f797482a8d88473778f095f639a82fb3f7820ea39dd06006fc9de956`（E17 時点は `51d414560ef8dc3c06a9f96dce4801e003a4088a6d642a0b620c03da14879a3b`）。単体ライブラリ用の `Product.swift` は含まない。ホストは自分のポートで要求と応答の文脈、観測記録の範囲・仕事・版を照合し、独立に保持した観測入力を `FactValidation.confirmedFacts(for:output:observed:)` に渡す。返った行だけを確定事実として利用する。観測不足、出典の入替え・大小差、規格外の確定 ID、版変更、別主語、順序変更で統合先の挙動も検査する。単体の固定値から統合済みとは判断しない。
