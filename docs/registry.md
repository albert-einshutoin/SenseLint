# E19 公開台帳の表記差と観測照合

2026-12-31。前回の [E17・E18](standalone.md) と同じ2入力照合を、公開資料に由来する文字列と行数で比較した。単体の変更は [FactValidation.swift](../Sources/SenseLint/FactValidation.swift)。[設計判断](design.md#因果と証拠の扱い)・[次の判定](roadmap.md#出典と因果の検証)も参照。

## 実装の差と採否

**型付き応答の検査を採用**　Swift では ASCII の K とケルビン記号 K（U+212A）が文字列比較で一致する。確定 ID・候補・出典の一つを `Key` から `Key` に置き換えると、従来の型付き `confirmedFacts` は形式違反3件とも原記録の行を返した。返したのは元の ASCII 行であり、別の人物への誤送信を観測したわけではない。交換ポートは以前から3件とも拒否した。[再計算前](../Sources/SenseLint/FactValidation.swift#L41-L49)に既存の `Output.validate()` を適用し、直接・交換とも不正受理0/3。これは試験で作った文字列であり、台帳で見つけた不正ではない。

**観測行の索引で重複を検出**　形式・全行の主語を検査した後、ID をキーに辞書を作る際に衝突を `invalid` とする。観測用の別の ID 集合を廃止。要求側も0・1行では重複が成立しないので集合生成だけを省く。両方の経路で型、主語、出典、上限、ID の一意性を保つ。[回帰試験](../Tests/SenseLintTests/ObservationTests.swift)は128行の逆順、同じ ID の異なる確度、末尾の異主語、末尾の空出典も検査。形式違反、主語違反、重複の優先順は維持する。

**採用しないもの**　v1 ID の一律小文字化は、出典 ID の大小だけの改変を隠す。語彙ごとの同一性をホストが確かめてから不透明な ID を発行する。下記の HTTP 向け変換は比較用。業務上の別名規則、指定権、承認権限は追加しない。

## 公開資料と作成した正解

- [RFC 9204 Appendix A](https://www.rfc-editor.org/rfc/rfc9204.html#appendix-A) は2018年の実通信から選んだ QPACK 静的表。99行から疑似ヘッダー25行を除いた74行、通常名47種を利用。繰返しは表の登録数で、通信頻度を表さない。値は使わない。
- [IANA HTTP Field Name Registry](https://www.iana.org/assignments/http-fields/) の[公開 CSV](https://www.iana.org/assignments/http-fields/field-names.csv) は取得時264行。[RFC 9110 §5.1](https://www.rfc-editor.org/rfc/rfc9110.html#section-5.1) の大小を区別しない照合で43種が一致。完全な文字列一致は0種。41種は permanent、Expect-CT は deprecated、Timing-Allow-Origin は provisional。purpose、upgrade-insecure-requests、x-forwarded-for、x-xss-protection は照合先なし。現時点の収録差から過去の誤りや廃止は断定できない。
- [抽出器](../research/observation/project.py) は ASCII と大小差を除いた登録名の一意性、表の全連番を検査し、[47行の固定データ](../research/observation/fields.csv) に名前、表番号、対応名、区分だけを残す。元 CSV の SHA-256 は `63e3658f9a76ad14b5493956eabf91fab6bc58547ecb3a8b6dd6b89c5ce408d6`、[RFC 本文](https://www.rfc-editor.org/rfc/rfc9204.txt) は `926b4d7e9772b5c316fe87a1e160f5ced118101459ede5b13d11bf9a9273c931`。台帳は更新されるため固定データで再生する。
- **試験用の投影**　[生成器](../research/observation/registry.py) で1種類を1業務とし、表番号を事実 ID、台帳名を文書 ID、`iana.` と台帳名を出典 ID とした。既存 `meetings/v1` の型を借りる。permanent の41種のみを正例と決め、他の登録2種は推定、未対応4種は網羅性不明とした。登録状態と業務上の確認済みの対応、観測全体、以下の改変は生成した。実際の会議・請求の正解も、権限のある独立台帳との自然発生の矛盾も収集していない。

## 対比較

[Swift 計測器](../research/observation/Timed.swift) と [E18 の RDF 変換・制約](../research/observation/compare.py) へ同じ要求と観測の JSON バイト列を渡した。1組あたり要求0〜12行、全258組で要求383行。同じ入力が繰り返され、独立な258業務ではない。結果は全方式・全周で共通。

| 入力群 | 組 | 要求だけなら確定 | 観測照合後の確定 | 模擬正解に対する誤確定 / 不要保留 |
| --- | ---: | ---: | ---: | ---: |
| 文字列の完全一致だけで登録を探す対照 | 47 | 0 | 0 | 0 / 41 |
| HTTP の名前規則で登録を探す | 47 | 41 | 41 | 0 / 0 |
| 正例を部分観測に変更 | 41 | 0 | 0 | 0 / 0 |
| 別の登録名を確認済みとして追加 | 41 | 0 | 0 | 0 / 0 |
| その競合行を要求からだけ削除 | 41 | 41 | 0 | 0 / 0 |
| 観測側の最終行の出典 ID を小文字化 | 41 | 41 | 0 | 0 / 0 |

要求単独の列は Swift の `evaluate` の理由を照合した。最後の82件は同じ要求に別の観測を与えたもの。既存 E17 の照合で欠落は `uncertain`、出典差は `denied`。不要保留41→0は入力を作る側の効果。旧版を含む Swift と pySHACL の間で確定可否の差はなかった。型付き応答の不正3件は別の試験であり、ここには含めない。

### 条件と時間

Swift 6.4.4 の最適化ビルドと Python 3.13.5、macOS arm64。各組を JSON バイト列から処理する。Swift は閉じた形式の復号と再符号化チェック、次に共通文脈の一致確認・判定・応答再検査・観測行照合。pySHACL は JSON 復号と RDF 構築、次に実物の `validate`。固定した形状、推論・拡張なし、途中打切りなし。共通の採点は確定可否で、Swift は理由と失敗区分も照合した。pySHACL は違反レポートを生成し、Swift は確認済み行を取り出す。RDF の集合で表現できない重複キー・重複 ID、未知項目、交換通信は共通比較の外。

各方式を1ジョブずつ、1周45秒上限、最初の2組を予熱し、開始方式を巡回して4周。各行は1,032観測の p50 / p95（µs、近順位）。合計は同じ組の和から計算した。2回目は別の依存環境と[再構築した3版](../research/observation/build.py)を使った。各周で不一致、タイムアウト、実行エラーは0。初期の形状構築は各回139.7 / 40.7 ms。形状構築・プロセス起動・ファイル読込・入出力の転送・予熱は表の外。入力生成は共通で事前に済ませた。

| 回・方式 | JSON から準備 | 判定と照合 | 合計 |
| --- | ---: | ---: | ---: |
| 1 変更前 | 54.04 / 194.79 | 3.83 / 15.58 | 62.04 / 217.42 |
| 1 出力検査のみ | 60.83 / 207.46 | 4.25 / 14.63 | 67.04 / 224.63 |
| 1 採用版 | 60.21 / 167.75 | 3.67 / 13.88 | 65.21 / 181.50 |
| 1 pySHACL 0.30.1 | 577.42 / 5210.08 | 4524.71 / 30483.38 | 5391.58 / 36102.46 |
| 2 変更前 | 57.46 / 193.79 | 3.71 / 15.08 | 61.50 / 207.50 |
| 2 出力検査のみ | 63.46 / 184.79 | 4.50 / 14.54 | 68.08 / 211.63 |
| 2 採用版 | 43.42 / 142.54 | 3.00 / 10.96 | 46.54 / 152.08 |
| 2 pySHACL 0.40.2 | 546.38 / 3401.38 | 4497.33 / 18889.38 | 5208.83 / 24062.63 |

**追試**　固定入力の指紋検査と時間制限の処理を整理した後、変更した入力を拒否することを確認し、2回目と同じ環境で再実行した（`recheck.json`）。全258組の判定が同じ。判定 p50 は変更前3.67、検査のみ3.58、採用版3.38、pySHACL 0.40.2 は3336.88 µs。合計 p50 は順に62.13、55.46、61.58、3816.50 µs。検査のみの版より合計が長い場合もある。

**限界**　採用版の判定 p50 は周別で1回目2.33〜4.50 µs、2回目2.58〜3.21 µs。処理を変えていない復号時間も大きく揺れ、合計 p50 は1回目で増えた。共用機の並行負荷、少数の短い入力、言語・診断の差がある。別集合が不要になったことと回帰検査を根拠に採用し、一定の高速化や汎用 SHACL に対する優位は主張しない。実運用での誤確定率、初回起動の同条件比較、ピーク RSS、128行の速度、推論を含む費用は未測定。

## 公表された比較と機能差

- [pySHACL 公式ベンチマーク](https://github.com/RDFLib/pySHACL/blob/master/benchmarks/benchmark.py#L293-L364) は人物の例を読み込んだ後、推論なし・RDFS・OWL RL・両方を各200回の平均で測る。確認したコードには測定秒数の記録がない。[0.30.1 の設定](https://github.com/RDFLib/pySHACL/blob/v0.30.1/pyshacl/validator.py#L80-L96) は対象ノード・形状の選択や最初の失敗での中断にも対応する。
- [Shifty 作者による公表値](https://gtf.fyi/posts/shacl/shifty/) は Brick・223P の参照先を含む語彙のロード、推論、検証を合わせて5回の最短、上限600秒。Brick の bldg11（8,608トリプル）で pyshifty 21.77秒、TopQuadrant 90.29秒、pySHACL 292.64秒。223P の nrel-example（8,130）で順に2.54秒、42.29秒、上限超過。これは第三者の異なる課題で、今回の2版の成績には換算できない。Shifty と TopQuadrant は未実行。
- [公開版 0.40.2 の変更](https://github.com/RDFLib/pySHACL/releases/tag/v0.40.2) には Oxigraph 全体を結果ごとに数える処理の回避と文字列型による誤違反の修正がある。今回の RDFLib のインメモリストアでは Oxigraph を使っていない。実行した両配布物の [0.30.1](https://github.com/RDFLib/pySHACL/blob/v0.30.1/pyshacl/constraints/core/property_pair_constraints.py#L135-L151) と [0.40.2](https://github.com/RDFLib/pySHACL/blob/v0.40.2/pyshacl/constraints/core/property_pair_constraints.py#L135-L151) の `_evaluate_property_equals_rdflib` は両方向の値集合差を検出する。行をまとめる前に ID で区別する必要がある。
- SenseLint は2語彙の確認済み ID と理由、要求と応答の対応、独立した観測行との照合に限定する。任意の形状、推論、大規模 RDF、違反パスを網羅する報告は未対応。pySHACL は共通制約の比較器として維持する。違反の位置・説明を独立に評価できる問題と正解が用意できたときに再評価する。

## 再現

製品のルートで実行する。固定データからの再生には台帳の再取得は不要。1回目の実測は変更の各時点で同じフラグの swiftc を使い、比較器は前回の隔離済み配布物を読取利用した。2回目は下の再構築を実行した。再構築器は3版をメモリ上で復元し、各 SHA-256 が一致しなければ停止する。変更済みソースや作業コピーを一時領域に書かない。

```sh
df -h /Volumes/Satechi
V=$(~/.local/bin/verify-tmp new) || exit 1
R="/Volumes/Satechi/Codex/Research/senselint-registry-${V##*/}/results"
run_senselint() { ~/.local/bin/verify-tmp run "$V" "$@"; }
run_senselint mkdir -p "$R"
run_senselint python3 -B -m research.observation.build "$V/target"
run_senselint python3 -B -m pip --isolated install --no-cache-dir --no-compile --only-binary=:all: --target "$V/target/base" -r research/observation/requirements.txt
run_senselint python3 -B -m pip --isolated install --no-cache-dir --no-compile --only-binary=:all: --target "$V/target/current" pyshacl==0.40.2 rdflib==7.6.0 owlrl==7.6.2
run_senselint env PYTHONPATH="$V/target/base" python3 -B -m research.observation.registry "$V/target" "$R/registry.json"
run_senselint env PYTHONPATH="$V/target/current" python3 -B -m research.observation.registry "$V/target" "$R/registry-current.json"
```

補助依存は両方とも html5rdf 1.2.1、packaging 26.4、prettytable 3.19.0、pyparsing 3.3.4、wcwidth 0.9.7。1回目は pySHACL 0.30.1、RDFLib・owlrl 各7.1.4。公開元を再確認する場合は上記 CSV と RFC 本文をそれぞれ専用領域の `tmp/fields.csv` と `tmp/qpack.txt` に取得し、`run_senselint python3 -B -m research.observation.project "$V/tmp/fields.csv" "$V/tmp/qpack.txt" | cmp - research/observation/fields.csv`。登録内容の更新は別の標本として扱う。

専用領域 `v-2bccc86df27f4a5e`、集計 `Codex/Research/senselint-registry-2bccc86df27f4a5e/results/`。JSON に入力指紋、各周時間と件数を保存。前回の [E18](standalone.md#e18-pyshacl-との比較) も `make compare` と新しい比較環境の `python3 -B -m research.observation.compare "$V/target/spm/observe"` で各556件一致。生成契約、Swift 16試験、release、CLI 適合18件・境界15件、E13・E15・E16、E10 の CLI 317件、配布内容8項目を個別に確認した。Lean は未導入で再検査していない。既存の判断規則の証明は型付き応答や辞書実装を保証しない。
