# E20 指定権と取消の履歴再生

2026-12-31。[設計](design.md#因果と証拠の扱い)・[契約と失敗区分](contract.md#交換時の検査と責任)・[ホストの取込条件](standalone.md#suisui-への引き渡し)・[次の判断](roadmap.md#出典と因果の検証)。

## 問いと判断

初回の指定が正しく記録されていても、その後に撤回されたり、異議が解決していなかったりする。[E17](standalone.md#e17-観測記録との照合) で古い要求と同時点の完全な観測を照合しても後日の変更は分からない。旧版の実行物に初回の指定を投影した224件を渡すと、撤回36件と継続中58件を含む全件で行が返った。これは初回の事実を現在の結論に流用した場合の反例。v1 が自動的に業務上の許可を出した事例ではない。

- **採用**　[SenseLintReviewCore](../Sources/SenseLint/FactValidation.swift) が範囲・仕事・原記録版を照合する。確定 ID 以外も含む全行について、ID・主語・関係・対象・出典を確認する。各行の異議集合と、指定権を持つ出典が解消したとホストが確認した ID 集合が一致しなければ確定に使わない。権限不明、未観測の候補、部分観測も保留する。別対象の解消や撤回済みの行は採用しない。解消件数や時刻順での代替を見送った。
- **実装範囲**　[単体ライブラリ](../Sources/SenseLint/Product.swift) に公開型 `SenseLintReview` と `Product.reviewedFacts` を追加。取込対象は internal の判定だけ。既存の要求・応答・観測と同じ検査を通し、失敗時に旧経路へ戻らない。旧 API、CLI、スキーマ、ProductWire、適合例はそのまま。審査が必要な業務では呼出元が新しい経路を選ぶ。
- **ホストの前提**　ホストが許可済みの原記録から、同じ時点・版での指定権、取消、未解消の異議、候補集合の読了を独立に確認する。要求版とは別に、現在の原記録版を信頼できる経路から渡す。同じ秒内の変更を区別できる版を使う。`cleared` に入れるのは当該行の当該異議を権限のある記録が明示的に解消した場合のみ。真正性、取得、永続化、復帰、送信承認はホストが所有する。全入力が同じ欠落や誤認を含むと検出できない。
- **追加の失敗再現**　審査と観測が両方不足し、残った行の対象も違う場合、初稿では観測不足の `uncertain` を先に返した。既知の取り違えを `denied` として検出するよう照合順を修正した。[回帰試験](../Tests/SenseLintTests/ObservationTests.swift) は複数異議、一部解消、別行の解消、推定行の撤回、権限不明、旧版、別範囲、欠落、重複、上限と回復を含む。

## 公開業務履歴

米国 FDA Project Confirm の行政上の記録を利用した。単位は表の適応別1行。医療判断には用いない。日付は初回の迅速承認から終了日までの差。未完は表の更新日までで観測を打ち切った。予定日は使わない。

| 出典 | 表の更新日 | 行数 | 期間の日数 最小 / 中央 / 最大 | 365日以上 |
| --- | --- | ---: | ---: | ---: |
| [通常承認への移行](https://www.fda.gov/drugs/cancer-approvals/verified-clinical-benefit-cancer-accelerated-approvals) | 2026-12-14 | 130 | 166 / 1,219 / 6,411 | 122 |
| [撤回](https://www.fda.gov/drugs/cancer-approvals/withdrawn-cancer-accelerated-approvals) | 2026-10-05 | 36 | 480 / 1,498 / 4,551 | 36 |
| [継続中](https://www.fda.gov/drugs/cancer-approvals/ongoing-cancer-accelerated-approvals) | 2026-12-22 | 58 | 1 / 1,030 / 6,298 | 47 |

**実記録の集計**　初回は1995-10-04以降、224行中166行が移行または撤回で終結（74.1%）、58行が未完。365日以上に限ると205行中158行が終結（77.1%）。各表は更新日が異なり、表示変更の遅れもある。対象3表の観測比率であり、共通時点の母集団の完結率やエージェントの成果とは異なる。

[抽出器](../research/observation/history.py)は名称の括弧前を大文字化した147群、対象記述の指紋、日付、表と行番号、状態だけを[固定 CSV](../research/observation/history.csv)に残す。対象記述の SHA-256 先頭16桁は比較用の識別子であり、同義語統合・認証には使わない。名称群と初回日だけなら7組が重複する。w11 と o44 はいずれも p26、2020-12-01 の指定で、一方は撤回、他方は継続中。元の表では対象が異なる。片方の処分を他方に適用しない。

### 別公示の照合

別に公表された3資料から初回日・終結日・処分を転記し、対応する4行と照合した。4行とも一致。公示元は同じ規制当局であり、第三者による独立採点ではない。

- w32 は [Federal Register 2012-4424](https://www.govinfo.gov/content/pkg/FR-2012-02-27/html/2012-4424.htm) と照合。2008-02-22 の指定、2010-12-16 の撤回提案、12-23 付の聴聞請求、2011-06-28〜29 の聴聞、11-18 の最終決定を区別。2012年の官報公開日を効力発生日に置き換えない。
- w16・w17 は [Federal Register 2022-11631](https://www.govinfo.gov/content/pkg/FR-2022-05-31/html/2022-11631.htm) の同じ申請の2対象。2021-02-05 の初回指定、2022-04-15 の申請者の撤回要請、05-31 の取消発効を分けた。
- c37 は [FDA の個別公示](https://www.fda.gov/drugs/drug-approvals-and-databases/fda-approves-pralsetinib-non-small-cell-lung-cancer-ret-gene-fusions) にある 2020-09-04 の初回指定と2023-08-09 の通常承認に一致。同じ名称群の w11・o44 とは対象と日付が違う。

## 同条件の比較と障害復旧

**投影と正解**　文書の指定を表現するため `meetings/v1` の1行を借りた。対象記述の指紋を workId、名称群を target、初回日を含む ID を evidenceRef とした。初回時点の指定は全件 confirmed として固定。最終記録の区分をホストが verified / withdrawn / unknown として供給する。判定すべき問いは「通常承認への移行を裏付ける行を今採用できるか」。移行を確定、撤回を停止、継続中を保留とする対応は評価用に定めた。継続中の現実の資格を否定する意味はない。**公表済みの結末が入力の根拠にも使われている**。最新状態を取り違えず伝えられるかの試験であり、結果の予測や未知の取消の発見は評価していない。

**共通条件**　[再生器](../research/observation/authority.py) が同じ JSON Lines を [Swift](../research/observation/Replay.swift) の既存経路、追加審査、実物の pySHACL 0.40.2 に渡す。採点は確定時の ID・対象・出典まで一致するか、停止と保留を区別できるか。既存経路は追加の審査を読んでも判定には使わない対照。Swift は応答の作成・検証を含む。[E18 の形状](../research/observation/compare.py)に範囲・仕事・原記録版・審査行・異議参照を追加し、[SHACL の severity](https://www.w3.org/TR/shacl/#severity) で警告だけなら保留、違反なら停止に対応させた。推論・拡張・最初の違反での打切りは無効。RDF 側は報告グラフも生成する。違反の優先処理や業務上の意味は本試験で指定した。単一行の整形式審査に限り、重複原文・複数行の混在・上限や診断文の同等性は主張しない。

| 履歴224件 | 正しく終結を識別 | 撤回済みを確定 | 継続中を確定 | 移行を不要保留 | 三状態と確定行の一致 |
| --- | ---: | ---: | ---: | ---: | ---: |
| 初回記録の照合のみ | 130/166 | 36 | 58 | 0 | 130/224 |
| SenseLint の追加審査 | 166/166 | 0 | 0 | 0 | 224/224 |
| pySHACL の対応制約 | 166/166 | 0 | 0 | 0 | 224/224 |

**障害を加えた694入力**　履歴224件に、最終情報を除いた224件、1度だけ再取得した224件、追加22件を含めた。22件の内訳は聴聞経過4、撤回要請と発効4、候補の欠落と復元2、権限・範囲・対象・出典・役割・版の変更8、複数異議と誤参照4。経過中の保留は評価者の設定で、実際の審査担当者の判断ではない。追加審査と pySHACL は全周で694/694一致。欠落時は224件すべて保留。再取得で移行130、撤回36を正しく認識し、58件は保留を維持。旧経路は欠落時にも224件を確定。繰返しは独立事例に数えない。

**実際の中断試験**　先頭の確定1件を確認し、次の入力を半分だけ渡して比較用の子を強制終了した。両方式で中途応答0。親が保持した3件（c37・w32・o44）を新プロセスから再生し、双方で確定・停止・保留の3/3を復元した。再起動から3件の出力・終了まで Swift 10.86 ms、pySHACL 1,749.93 ms、各1回。復旧は試験側が担う。永続キュー、ホスト再起動、外部実行の重複防止はこの試験に含まない。

## 費用と限界

macOS arm64、Swift 6.4.4 最適化、Python 3.13.5、RDFLib 7.6.0、owlrl 7.6.2。1プロセスずつ、同じ読取済み入力、ネットワーク・認証・有料処理なし、各群各方式90秒上限、開始順を巡回し3周。プロセス起動、読込、変換、形状構築、検査、結果出力、終了までを計時。共通の資料取得・表の投影・採点は除外。経過は単調時計、CPU は子の user と system の増分、最大 RSS は macOS の `/usr/bin/time -l`。経過と CPU は各中央値、RSS は3周最大。異常終了・時間超過なし（故意の中断を除く）。

| 履歴224件 | 経過 ms（最小〜最大） | CPU ms | 最大 RSS MiB | 正しく終結を識別した1件あたり 経過 / CPU ms |
| --- | ---: | ---: | ---: | ---: |
| 初回のみ | 57.81（54.43〜243.72） | 50.46 | 6.83 | 0.445 / 0.388 |
| 追加審査 | 54.13（52.05〜63.03） | 47.01 | 6.80 | 0.326 / 0.283 |
| pySHACL | 4,459.62（3,606.15〜4,644.73） | 1,325.65 | 61.66 | 26.865 / 7.986 |

分母は初回のみ130、追加審査と pySHACL は各166。誤確定の損害額は分子に含まない。694入力の追加審査は経過138.69 ms、CPU 116.61 ms、最大6.89 MiB。pySHACL は9,577.05 ms、3,062.38 ms、62.11 MiB。初回のみの CPU は111.96 ms で追加審査には処理費も伴う。共用機で経過時間の揺れが大きく、Swift 内の小差や汎用推論に対する優位は結論にしない。

履歴入力268,811 B、障害込み833,164 B、公開履歴の投影14,424 B。比較用 Swift 実行物269,032 B、隔離した Python の比較用配布物8個のファイル合計14,299,103 B。OS・共有ライブラリと Python 本体を除く概算で、配布条件は異なる。ローカル再生で外部の従量課金は発生しない。端末代、電力、権限判断、業務担当者の確認時間の単価は与えられておらず、実際の金額と投資回収率は算出していない。競合の公表値と条件は [E19](registry.md#公表された比較と機能差) を参照。推論を含む第三者の成績はここでの比較に使っていない。

## 再現

製品のルートで以下を実行。比較専用の依存は前回の読み取り専用領域に存在したので再取得しなかった。下記は新規環境向け。固定 CSV だけで再生可能。取得し直す場合には3表の更新を確認し、固定標本を上書きしない。

```sh
df -h /Volumes/Satechi
V=$(~/.local/bin/verify-tmp new) || exit 1
R="/Volumes/Satechi/Codex/Research/senselint-authority-${V##*/}/results"
run_authority() { ~/.local/bin/verify-tmp run "$V" "$@"; }
run_authority mkdir -p "$R"
run_authority python3 -B -m pip --isolated install --only-binary=:all: --no-cache-dir --no-compile --target "$V/target/deps" pyshacl==0.40.2 rdflib==7.6.0 owlrl==7.6.2
run_authority swiftc -O -j 1 -swift-version 6 -whole-module-optimization -parse-as-library -sdk "$(xcrun --sdk macosx --show-sdk-path)" -module-cache-path "$V/target/modules" Sources/SenseLint/*.swift research/observation/Replay.swift -o "$V/target/replay"
for mode in history replay; do
  run_authority env PYTHONPATH="$V/target/deps" python3 -B -m research.observation.authority "$V/target/replay" "$R/$mode-core.json" "$mode" || exit 1
done
```

抽出時は Beautiful Soup 4.13.4 で上の3つの公式ページを `verified-clinical-benefit.html`、`withdrawn.html`、`ongoing.html` として読み、`run_authority python3 -B -m research.observation.history "$V/tmp" | cmp - research/observation/history.csv` で再確認した。CSV の SHA-256 は `1a00e140dc3132294a164797142e5c3ed59477f760cb5286dbfd4ec1cb7c7724`。

専用領域 `v-0331c8fb20694935`、集計 `Codex/Research/senselint-authority-0331c8fb20694935/results/`。採用版は `history-core.json`、`replay-core.json`、`cost.json`。旧実行物は `prior.json`。接尾辞なしと `-final` は比較項目追加前または公開型の分離前の試作で、採用版の集計に混ぜない。

`swift test` と `make release` は専用 scratch で1ジョブ。生成契約一致、Swift 20試験、CLI 適合18件・境界15件、E10 の CLI 317件、E13・15・16、配布内容8項目、README の Swift 例と CLI、E18 の556件を確認した。E19 の再構築は追記前のカーネルを指紋で照合し、公開窓口に依存しない3版で258組を再生した。Lean の以前の証明は今回の審査を含まず、今回再実行していない。
