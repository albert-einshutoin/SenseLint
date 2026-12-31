# E21 再接続と原表の照合

2026-12-31。[設計](design.md#因果と証拠の扱い)・[失敗と上限](contract.md#交換時の検査と責任)・[取込条件と固定値](standalone.md#suisui-への引き渡し)・[次の判定](roadmap.md#出典と因果の検証)。

## 失敗と採否

[E20](authority.md) は1組のホスト審査を検査する。端末 A の審査だけを渡すと、端末 B の取消・異議・旧版は見えない。抽出された同じ文字列を複製しても、原表の正しい列から読んだことを保証できない。両方に対応するため、次の照合を [内部型](../Sources/SenseLint/FactValidation.swift) と [単体 Swift の公開窓口](../Sources/SenseLint/Product.swift) に追加した。従来の API・v1 通信は維持した。

1. ホストが認証と権限を確認した必須端末の集合、今回の照合 ID と原記録版を報告とは別に決める。照合 ID は再開・再接続ごとに新しくし、以前の ID を失効させる。各端末の報告を同じ範囲・仕事・対象・出典と対応付ける。
2. 必須端末ごとに一つの新しい報告を求める。欠測・権限不明・未解消の異議は保留。旧版・旧照合 ID は失効扱い。無権限や取消は、別端末が古い場合や読めない場合も拒否する。全端末が解消済みとした場合でも、行別の異議 ID 集合が異なれば保留する。受信順・多数決・時計だけで採用しない。
3. 全行で ID・主語・役割・対象・出典の組を原記録と照合する。ホストが独立に原表の行、列、見出しの意味まで確認した `verifiedOriginal` だけが原行の確認になる。未確認の表 `table`、OCR のみの `ocr`、由来不明 `unknown` は確定に使わない。役割や対象の矛盾は拒否。最後に従来の応答と観測記録の照合を通す。処理が失敗した場合は単一端末の判定に戻らない。
4. 検査は読み取り専用。指定権の認定、解消を通知した主体の権限・版・時点の確認、端末間の伝送・保存・復旧、承認、外部実行はホストに残る。許可されていない端末を探索しない。ホストが古い集合や照合 ID を再利用した場合、原行を誤って確認済みにした場合、全記録から同じ取消が消えた場合には検出できない。

[回帰試験](../Tests/SenseLintTests/ReconnectionTests.swift) で端末順の反転、16端末と超過、重複、ASCII 外、権限と旧版の複合、解消履歴の不一致、原行の取り違えを検査した。端末上限16は今回のローカル実装で仕事量を制限する設計値。上限を超える場合は切り捨てず停止する。

## 実際に読み取った表

[Core Text の合成表](../research/observation/Table.swift) は日英各3枚、文字サイズ26・12・8、2行2列。一般担当に `ID-1O1`、請求担当に `ID-101` を置いた。画像はプロセス間のメモリ上だけで渡した。撮影・実帳票の取得は行っていない。

[Apple Vision](https://developer.apple.com/documentation/vision/vnrecognizetextrequest) の accurate は通常設定と CPU 指定で認識用ストリームの作成に失敗した（CRImageReaderError、コード13）。その2回の精度は不明。処理系の障害を本番で別の経路へ自動転送する仕様は設けず、実験を分けて [Tesseract.js のローカル読込](https://github.com/naptha/tesseract.js/blob/v6.0.1/docs/api.md) と [tessdata_fast](https://github.com/tesseract-ocr/tessdata_fast) の日英モデルで [セルごとに認識](../research/observation/table.cjs) した。既知の矩形を指定しているため、表のレイアウト自動検出や帳票一般の成績ではない。

| 言語 | 完全一致したセル | 二つの ID が同じに読まれた表 | 正しい請求担当 ID |
| --- | ---: | ---: | ---: |
| 日本語 | 7/12 | 2/3 | 1/3 |
| 英語 | 7/12 | 2/3 | 2/3 |

[認識文字と信頼度](../research/observation/ocr.json) を固定した。26の英語表では、一般担当の ID も請求担当の ID も `ID-101` と読まれた（信頼度88、90）。ID の一致を役割の確認に使う案を棄却する。6枚中4枚で二つの ID が区別できなかった。表記と OCR 値は実測、誤った行を選ぶ操作と権限・確認状態は検証用に作った。

## 同一入力での対比較

[再生器](../research/observation/reconnect.py) が [前回の公開行政履歴](authority.md#公開業務履歴) のうち365日以上の205行を利用した。終結158件、未完47件。観測期間と各行の最終状態は公開資料に由来し、端末の存在、A が初回の記録を信じ続ける状況、B の欠測と再接続は模擬した。公表結果を B の入力に反映するので、これは予測や実機間の同期実績ではない。

実際の変更前バイナリで A だけを審査する方式、変更後の [Swift 実装](../research/observation/Replay.swift)、pySHACL 0.40.2 に同じ760,408バイトの JSON Lines を渡した。ホスト側の条件は必須端末 A・B、照合 ID r2、同じ原記録版。旧版が受け取れない端末別情報は試験器の追加項目で、旧経路は A の審査しか参照しない。変更後と pySHACL は両方を検査。実物の `validate` に [E18 の形状](../research/observation/compare.py) と端末集合、版、照合 ID、指定権、[値集合の等しさ](https://www.w3.org/TR/shacl/#EqualsConstraintComponent)、原行と確認状態の制約を与えた。警告だけなら保留、違反なら停止。推論、拡張、初回違反での打切りは無効。

| 群 | 件数 | 追加審査と pySHACL の共通結果 |
| --- | ---: | --- |
| B 欠測 | 205 | 保留205 |
| B 再接続 | 205 | 確定122、撤回で停止36、継続中で保留47 |
| 日英の表・OCR・行取り違えを原表確認前に提示 | 18 | 保留18 |
| 原表確認後 | 18 | 構造化表6件と正しく読めた OCR 3件を確定。誤読3件と別行6件を停止 |
| 旧照合 ID・旧版・無権限・不完全・異議・解消済み集合違い・原行欠落を正逆順で提示 | 14 | 停止6、保留8 |

全460入力で変更前は460件を確定した。これは A の入力をすべて確認済みにした対照で、そのうち検証用の期待結果に対する誤確定は329件。変更後と pySHACL は全3周で確定131・停止51・保留278、誤確定0・不要保留0。確定 ID・対象・出典まで照合した。判定対象は各1行で、正しい形式かつ端末 ID が一意な共通範囲。SHACL 側の汎用推論や詳細な診断、Swift の重複原文拒否や上限、端末認証はこの比較の対象外。

**実際の子プロセス中断**　欠測の保留応答後、同じ案件の撤回を含む次の行を半分だけ書いて子を強制終了した。途中の応答は両方式とも0件。新しい子へ欠測、撤回、以前の照合 ID の肯定、逆順の撤回を再生し、双方とも保留・停止・停止・停止。再起動から4件の照合・終了まで Swift 6.90 ms、pySHACL 451.44 ms（各1回）。再生を担うのは試験器。Mac 1台でのプロセス試験であり、別端末の物理障害や運用中のホスト再起動は試していない。

### 処理費

macOS arm64、Swift 6.4.4、Python 3.13.5、RDFLib 7.6.0、owlrl 7.6.2。1ジョブ、各方式1周90秒上限、順番を巡回して各3周。共通の事前抽出と OCR を除き、子の起動・変換・検査・出力・終了を含む。時間は全460入力の中央値、RSS は最大。CLI から独立した比較用実行物で測った。

| 初回比較 | 経過 ms | CPU ms | 最大 RSS MiB |
| --- | ---: | ---: | ---: |
| 旧版の単一審査 | 71.41 | 60.56 | 6.94 |
| 追加審査 | 81.55 | 62.88 | 7.06 |
| pySHACL | 1,613.21 | 1,555.45 | 60.78 |

旧経路も新しい試験器で読み直した追試の経過中央値は順に65.09、67.64、1,998.83 ms。速度と計算量の増加を伴っても、誤確定を防げたため追加審査を採用する。共用機の小規模試験であり高速化は採用条件にしていない。初回の追加審査全体を再接続後に正しく終結を識別した158件で割ると経過0.516 ms、CPU 0.398 ms。pySHACL は10.210 ms、9.845 ms。これは反例試験の費用も含む。実際の運用費、利用料金、本人の確認時間や実運用での完結率は測っていない。比較実行物は旧版269,032 B、新版330,440 B。OCR 用配布物は試験専用で製品依存に含めない。

## 再現

[前回の依存条件](authority.md#再現) と同じ pySHACL 環境を読取利用した。前回版を残していなくても同じ入力で現行の単一・複数審査を比較できる。固定した OCR 結果からの再生に、画像・モデル・他製品・ネットワークは不要。

```sh
df -h /Volumes/Satechi
V=$(~/.local/bin/verify-tmp new) || exit 1
R="/Volumes/Satechi/Codex/Research/senselint-reconnect-${V##*/}/results"
run_reconnect() { ~/.local/bin/verify-tmp run "$V" "$@"; }
run_reconnect mkdir -p "$R"
run_reconnect python3 -B -m pip --isolated install --only-binary=:all: --no-cache-dir --no-compile --target "$V/target/deps" pyshacl==0.40.2 rdflib==7.6.0 owlrl==7.6.2
run_reconnect swiftc -O -j 1 -swift-version 6 -whole-module-optimization -parse-as-library -sdk "$(xcrun --sdk macosx --show-sdk-path)" -module-cache-path "$V/target/modules" Sources/SenseLint/*.swift research/observation/Replay.swift -o "$V/target/replay"
run_reconnect env PYTHONPATH="$V/target/deps" python3 -B -m research.observation.reconnect "$V/target/replay" "$V/target/replay" "$R/reproduction.json"
```

OCR を独立に再測定する場合は macOS arm64、Node.js 24.22.1、Tesseract.js 6.0.1・core 6.1.2 を使用。前記の専用領域で次を実行する。フォントや処理系が変わった標本は固定入力と別に扱う。

```sh
run_reconnect npm install --prefix "$V/target/ocr" --no-audit --no-fund --ignore-scripts --no-save --no-package-lock tesseract.js@6.0.1 tesseract.js-core@6.1.2
for lang in eng jpn; do
  run_reconnect curl -q -fsSL --max-time 30 --max-filesize 5500000 "https://raw.githubusercontent.com/tesseract-ocr/tessdata_fast/4.1.0/$lang.traineddata" -o "$V/target/ocr/$lang.traineddata" || exit 1
done
run_reconnect swiftc -target arm64-apple-macos14.0 -O -j 1 -swift-version 6 -parse-as-library -sdk "$(xcrun --sdk macosx --show-sdk-path)" -module-cache-path "$V/target/modules" research/observation/Table.swift -o "$V/target/table"
run_reconnect "$V/target/table" | run_reconnect env NODE_PATH="$V/target/ocr/node_modules" node research/observation/table.cjs "$V/target/ocr"
```

専用領域 `v-2ebbb6be3a1b4230`、集計 `Codex/Research/senselint-reconnect-2ebbb6be3a1b4230/results/`。初回 `comparison.json`、追試と再起動 `reproduction.json`、OCR `ocr.json`、前回の再検査 `e20.json`。集計 `summary.json` の1件単価欄の分母は旧版も含めた固定の終結158件。旧版の正しく識別した終結数は122件で、この単価欄を旧版の成功単価に使わない。

Swift 25試験（新規5）、生成契約、release、CLI 適合18件・境界15件、E10 の CLI 317件、E13・15・16、配布内容8項目、E18 の556件、E20 の694件を個別に確認。公開窓口を除く3本の Swift のみで型検査し、単体公開型と内部型の可視性も確認。既存の Lean 証明は複数端末の審査を含まない。実機間の試験、長期の自動観測、ホストの保存と復帰は統合側に残る。
