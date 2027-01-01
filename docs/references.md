# SenseLint 参考資料（Ontology）

[概要](../README.md) · [v1 契約](contract.md) · [設計](design.md) · [ロードマップ](roadmap.md) · [参考資料](references.md)

2026-12-30（JST）調査。**同じ人物が一人残っても、請求担当という関係の有効性は決まらない。** 同じ入力から結論を出す三方式は一致した。一方、同じ入力に変換される別々の原記録では正解が違った。[比較記録](#比較記録)と[設計判断](design.md#担当と連携)を分けて読む。

既存の外部資料は OSS 4、論文 2、ガイド・仕様・製品 4 組。OWL と SKOS を分け、全 **11 件（元の外部リンク 14 本）**を R01〜R11 に対応させた。追加調査は A、Suisui の参照と旧比較案は H で示す。採否は着想に対する設計判断。依存追加、実装完了、商用品への優位を意味しない。

## 問いから証拠を決める

### R07 Ontology Development 101

**採用**　[Noy・McGuinness の Step 1](https://protege.stanford.edu/publications/ontology_development/ontology101-noy-mcguinness.html) は、知識から答えたい問いを先に書き、後から語彙の十分性を試す。問いを列挙するだけでは誤確定を発見できないため、答えが変わる最小の対を付ける。

| 問い | 確定に必要な区別 | 反例と測定 |
| --- | --- | --- |
| Q1 この契約・版・時点で請求担当の人物は誰か | 人物、役割の指定、指定元の権限、現在も有効な根拠 | 同じ人物に在任・解任通知を与え、誤確定と不要な保留を別に数える |
| Q2 この PDF はどの会議のどの資料依頼を満たすか | 会議、依頼、文書版、経路、対象範囲 | 同じスレッドに別会議の PDF を置く。該当資料への誤帰属と未着の誤断定を数える |

`Person / Meeting / Thread / DocumentRequest` は問いを説明する語彙候補。v1 の型一覧ではない。誰に連絡してよいかは別の承認判断になる。

- **A01 採用**　[Grüninger・Fox（1995）](https://eil.mie.utoronto.ca/wp-content/uploads/enterprise-modelling/papers/gruninger-ijcai95.pdf) は企業の問題から問いと用語を導き、形式化した問いを評価に使った。[Gruber の設計原則（1993 年稿）](https://tomgruber.org/writing/onto-design.pdf) は共有目的に必要な前提を小さく保つ。Q1/Q2 の答えや理由が変わらない分類は増やさない。必須概念を一つずつ外し、正反例を区別できなくなるかで不足を検出する。
- **A02 限定採用**　[Noy らの Dataset Search](https://research.google/pubs/google-dataset-search-building-a-search-engine-for-datasets-in-an-open-web-ecosystem/) は提供元が記述したメタデータを集約・正規化する。発見に便利でも、正規化で一般の担当者を請求担当にしてしまうと元の意味が消える。原関係と変換後を照合する（N07）。継続確認先は [Noy の研究一覧](https://research.google/people/natalyanoy/)。
- **A03 採用**　[McGuinness らの Inference Web](https://tw.rpi.edu/project/InferenceWeb) は出典や仮定まで説明対象にする。全経路の表示には漏えいと負荷の懸念がある。許可範囲内の根拠と規則から採否を再現できる割合を測り、不可視の原文は返さない。[RPI の研究・発表一覧](https://tw.rpi.edu/person/Deborah_L_McGuinness)で追う。

## 基礎理論と仕様

| ID・判断 | 根拠と限界 | SenseLint での比較・改善条件 |
| --- | --- | --- |
| R05 限定採用 | [Pareti・Konstantinidis（2021）](https://arxiv.org/abs/2112.01441) は充足可能性、包含、推論との相互作用など複数の形式化を整理。制約に合う一例だけでは規則同士の矛盾を除けない。 | 必須・型・個数・参照に絞る。矛盾する最小数と最大数、循環を検出する。未対応の演算子を素通しする方式は不採用。 |
| R06 限定採用 | [Oudshoorn・Ortiz・Simkus（2025）](https://arxiv.org/abs/2507.12286) は開世界の推論と閉世界の検査を core universal model と書き換えで接続。論理的帰結は担当の任命記録を保証しない。 | 明示と導出の区別を採用。一般の推論器の内蔵は保留。推論で型が補われても確認済みに昇格しないかを E3 で試す。 |
| R08 限定採用 | [W3C SHACL 第3.6・4.2節](https://www.w3.org/TR/shacl/) は対象ノード、値の個数、違反した制約を扱う。`resultPath` は常に必須ではなく、対象が空なら違反も出ない場合がある。 | 対象数と規則を明記し、必要なパスを補う。選択漏れ、同じ対象への複数証言、空入力を E2/E3 で比較。違反ゼロだけで確定する方式は不採用。 |
| R09 限定採用 | [OWL 2 Primer](https://www.w3.org/TR/owl2-primer/) の開世界では記述がない事実も真であり得る。未観測を否定として扱えない。 | 未観測なら保留。指定範囲を調べ切った場合だけ局所的に一意性を検査する。候補なしと未着の取り違えを Q2 で測る。 |
| R10 限定採用 | [SKOS Reference 第10節](https://www.w3.org/TR/skos-reference/) の `exactMatch` は推移的、`closeMatch` に同じ推移は保証されない。概念間の対応を人の同一性に流用できない。 | 語彙の版間対応に限る。類似語の連鎖や同姓による自動統合は不採用。名称変更と一対多分割で誤移行を分けて数える。 |
| A04 採用 | [Darari ら（2014）](https://arxiv.org/abs/1408.6395)・[同（2016）](https://arxiv.org/abs/1604.08377) は問合せごとの完全性を扱う。ある範囲の網羅が別の関係や時点に及ぶ保証はない。 | 契約・役割・版・時点に対象範囲を束縛。台帳本体が全件でも取消記録が欠ける N24 で誤確定を防げるか測る。 |
| A05 限定採用 | [W3C PROV-DM](https://www.w3.org/TR/prov-dm/) は実体・活動・主体や失効を記述する。来歴を記述した主体が当該役割の指定権を持つとは限らない。 | 出典版・指定者・取消を区別。権限と原記録の真正性はホストが確認する。N09 と N15 で参照文字列だけの方式と比べる。 |

## 固定版の実装

以下はタグのソースを読んだ範囲。今回実行した外部検証器は R02。R01 の生成物、R03、R04 は未実測。

### R01 LinkML

**限定採用**　[LinkML](https://github.com/linkml/linkml)（[Apache-2.0](https://github.com/linkml/linkml/blob/v1.9.3/LICENSE)）の [JSON Schema 生成](https://linkml.io/linkml/generators/json-schema.html)では継承した項目を各クラスへ展開する。v1.9.3 の [`jsonschemagen.py / handle_class`](https://github.com/linkml/linkml/blob/v1.9.3/linkml/generators/jsonschemagen.py#L294-L321) が有効なスロットを列挙し、[`handle_class_slot`](https://github.com/linkml/linkml/blob/v1.9.3/linkml/generators/jsonschemagen.py#L655-L670) が必須・識別子等をプロパティに反映する。言語間の構造共有には有効。元の欄の意味が変換時に失われた N07 は構造だけでは復元できない。生成仕様と手書き仕様で必須・列挙・余分なキー・版違いの受理差を測り、関係制約の脱落があれば正本への採用を見送る。

### R02 pySHACL

[E24](vocabulary.md#根拠と対比較) に SHACL の値ノード、PROV-O の派生・撤回、OWL 2 の版との対応、pySHACL 0.40.2 による89例の比較を記録した。

[E22](guards.md) に [Noodle](guards.md#noodle) と [TAKT](guards.md#takt) の固定ソース・試験、文書との差、30例の対比較を記録した。両者の代理実装は工程の条件だけを扱う。SenseLint の3経路は Swift を実行した。

[E21](reconnect.md) は二つの端末報告を対象に比較した。Tesseract.js の読み取り結果と、原表の意味の照合を分けた。

[E20 行政履歴と障害復旧](authority.md) に FDA の3表・官報2件・別公示1件、pySHACL 0.40.2 の同一入力での検査、警告と違反の区別、実行費を記録した。

[E19 の公開台帳実験](registry.md) に IANA と QPACK の出典、[公式ベンチマークの計測範囲と第三者公表値](registry.md#公表された比較と機能差)、0.30.1 と 0.40.2 の RDFLib での実測を記録した。本体には取り込まない。

**採用（比較器）**　[pySHACL](https://github.com/RDFLib/pySHACL)（[Apache-2.0](https://github.com/RDFLib/pySHACL/blob/v0.30.1/LICENSE.txt)）v0.30.1 の [`validator.py / Validator.run`](https://github.com/RDFLib/pySHACL/blob/v0.30.1/pyshacl/validator.py#L175-L206) は設定に応じて事前推論する。[`cardinality_constraints.py / MaxCountConstraintComponent.evaluate`](https://github.com/RDFLib/pySHACL/blob/v0.30.1/pyshacl/constraints/core/cardinality_constraints.py#L179-L197) は値ノード数を上限と比べる。同一人への証言数と人数を区別するため、行を残しつつ行から人物までのパスで数えた（N02）。二値の適合だけでは保留と競合の扱いを決められない。E2 は同点。次は同じ証拠を与え、理由と根拠の再現率で比べる。

### R03 Apache Jena

**採用（次の独立比較器）**　[Apache Jena](https://github.com/apache/jena)（[Apache-2.0](https://github.com/apache/jena/blob/jena-5.4.0/LICENSE)）の [SHACL CLI](https://jena.apache.org/documentation/shacl/) と jena-5.4.0 の [`ValidationProc.java / plainValidationInternal`](https://github.com/apache/jena/blob/jena-5.4.0/jena-shacl/src/main/java/org/apache/jena/shacl/validation/ValidationProc.java#L137-L159) を参照。対象を決め、各ノードを `VLib.validateShape` に渡す。対象選定の違いが制約の差に見えるため、同じ RDF と明示対象で `shacl validate --shapes shapes.ttl --data data.ttl` を実行し、対象集合・制約・パスの差を説明できるまで切替を保留する。

### R04 ROBOT

**限定採用**　[ROBOT](https://github.com/ontodev/robot)（[BSD-3-Clause](https://github.com/ontodev/robot/blob/v1.9.8/LICENSE.txt)）の [diff](https://robot.obolibrary.org/diff) は v1.9.8 の [`DiffOperation.java / compare`](https://github.com/ontodev/robot/blob/v1.9.8/robot-core/src/main/java/org/obolibrary/robot/DiffOperation.java#L92-L151) で `Differ.diff` の結果を複数形式に描画する。公理差をレビューできても、どの旧判断を撤回すべきかは個別の入力に依存する。版間で同じ事例を再生し、確定対象・根拠・理由の変化を併記する。表示名のみの変更による誤警報と役割分割の見逃しを測る。

## 商用製品と失敗事例

- **R11 限定採用（公開仕様のみ）**　[Palantir Foundry Ontology](https://www.palantir.com/docs/foundry/ontology/overview/) はオブジェクト、リンク、アクションを関連付ける。[提出条件](https://www.palantir.com/docs/foundry/action-types/submission-criteria/)にはユーザー・パラメーター等を使えるが、添付とオブジェクト集合のパラメーターは対象外。[操作権限](https://www.palantir.com/docs/foundry/action-types/permissions/)には操作ログや副作用に関する条件もある。業務上の関係と操作条件の区別を採用。権限の内蔵は不採用。同一の PDF で根拠だけ、承認だけを別々に変え、意味判定から送信許可が生じないことを統合試験で確認する。
- **A06 限定採用（公開仕様のみ）**　[Stardog ICV](https://docs.stardog.com/data-quality-constraints) は guard mode を明示的に有効にすると制約違反のあるトランザクションを拒否する。推論の有無で結果が変わり得る。公開資料では SHACL の property validators と JavaScript 拡張は対象外。比較時に推論設定を固定する。DB への書込みを制御する方式は単体配布の条件に合わず不採用。E3 のような設定差を検出し、DB なしで再現できることを測る。両商用品の内部実装、実性能、費用差は未確認。
- **A07 採用（失敗を反例化）**　米 FTC の [RealPage（2018）](https://www.ftc.gov/business-guidance/blog/2018/10/3-million-fcra-settlement-puts-tenant-background-screening-forefront) では生年月日・姓・名の頭文字等による広い照合と絞り込み不足、[AppFolio（2020）](https://www.ftc.gov/news-events/news/press-releases/2020/12/tenant-background-report-provider-settles-ftc-allegations-it-failed-follow-accuracy-requirements) では供給元の記録の検査不足や別人・重複・処分結果の欠落等が問題とされた。FTC の申立てと和解に関する公表であり、請求業務の実測ではない。同姓の誤統合、同じ証拠の重複、取消の見落としを別々に試す。
- **A08 採用（回帰条件）**　[pySHACL #280](https://github.com/RDFLib/pySHACL/issues/280) では形状を指定したとき `sh:or` 内の無名形状を選択できずエラーになった。[v0.30.1 の修正記録](https://github.com/RDFLib/pySHACL/blob/v0.30.1/CHANGELOG.md#L10-L14)を確認。部分評価では参照先も検証範囲に含め、E3 の全体と部分の判定・制約 ID を照合する。旧版では未再現。

## 新しい研究と留保

- **A09 限定採用**　[Fierro（2026）](https://arxiv.org/abs/2608.15948) の Shifty は成功の過程と失敗の根拠を残す。論文の全組合せの証拠生成には追加費用がある。まず採否を決めた根拠と規則だけを残し、説明の再現率、応答サイズ、p95 を比較する。全証明の常時生成は保留。
- **A10 限定採用**　[Dao ら（2026）](https://arxiv.org/abs/2605.10540) は鉄道データの複数グラフをまとめる方式と出典ごとに対象を宣言する SHACL-DS を比較した。出典境界を保持する発想を採用。出典の識別だけで指定権は決まらない。別台帳で同じ ID が現れる場合の誤結合を測る。RDF 一括移行は保留。
- **A11 保留**　[Trav-SHACL（2021）](https://arxiv.org/abs/2101.07136) は形状の順序と問合せを変えて不要な検査を減らす。変更箇所だけを再検査する方式とは効果の条件が異なる。局所更新と参照集中を分けて全件と照合し、差がなければ索引を入れない。
- **A12 保留**　[SHACL 1.2 Core の 2026-10-12 作業草案](https://www.w3.org/TR/2026/WD-shacl12-core-20261012/) は更新を追う対象。今回の比較基準は R08 と固定実装。草案が改訂されたら対象選択とパスの差を E3 で再検証し、旧版で同じ結論が出る範囲を残す。

論文からの着想と各製品の性能は別に評価する。R05、R06、A04、A09〜A11 は著者公開の要旨を中心に主張と適用範囲を確認した。論文の実験は追試していない。

## 比較記録

### E1 前回の再現と E2 追加の反例

同姓の経理・営業を別 ID とし、架空の契約 A・v3、判定時刻 2030-06-15 12:00 UTC、本人の選択なしで固定。**指定権を既に認めた架空台帳**を仮定した正解であり、実在の台帳への許可は含まない。各事例の期待対象は実行前に設定。以下はホストを模擬して現行 CLI を実行した結果。A だけは全件保留という仮定で集計した。

| 事例群とホストの方式 | 正しく確定 | 誤確定 | 不要な保留 | 不要な拒否 | 正しく非確定 |
| --- | ---: | ---: | ---: | ---: | ---: |
| E1 既存16件・A 毎回選択 | 0 | 0 | 3 | 0 | 13 |
| E1 台帳一律 | 1 | 5 | 1 | 1 | 8 |
| E1 前回の条件付き B（B0） | 3 | 0 | 0 | 0 | 13 |
| E1 照合を追加（B1） | 3 | 0 | 0 | 0 | 13 |
| E2 追加24件・台帳一律 | 2 | 13 | 2 | 2 | 5 |
| E2 B0 | 5 | 11 | 1 | 0 | 7 |
| E2 B1 | 6 | 0 | 0 | 0 | 18 |

正例は E1 が3件、E2 が6件。期待した人物の確定だけが正解。正例の `unresolved` は不要な保留、`invalid`・エラーは不要な拒否。負例の非確定には拒否、保留、ホスト停止を含む。**非確定の理由が正しいかはこの集計では未評価**。E1 は前回の生入力と B0 の各16応答、対照9応答を再現した。台帳一律の誤確定は期限終了・取消・更新未反映・旧版・権限不明、不要な保留は単なる会話、不要な拒否は前任者との競合だった。

| E2 の変更点 | 観測と採否 |
| --- | --- |
| N01〜06 開始時刻、同一人の二証言、交代境界、未来の任命、撤回済みの交代通知、会話の重複 | 全件が正例。B0 は N05 を保留。撤回が元の通知に結び付いた場合だけ解除する。 |
| N07〜11 元欄は一般担当、別契約、別役割の指定権、次ページあり、同じ秒で読取版6・正本7 | B0 は全件を確定。元の関係・契約・指定権・読了・変更順の照合を追加する。時刻だけでは順序が決まらない。 |
| N12〜15 同一人の解任通知、後任不明の交代、別範囲、証拠の差し替え | B0 は全件を確定。N12/13 は `confirmed` と `explicit` の対象 ID が同じで、否定や異議の意味が v1 に残らない。 |
| N16〜22 他人への交代通知、現任二人、網羅性不明、未来観測、終了境界、部署、異なる関係の混在 | B0 と B1 はそれぞれ `ambiguous / conflict / incomplete / unconfirmed / missing / type_mismatch / wrong_relation`。有効な一行だけを抜いて通さない。 |
| N23〜24 人物との対応が不明、取消記録を未取得 | B0 は両方を確定。人物が未確定なら停止し、取消記録が欠ければ範囲は不完全とする。 |

**模擬した変換**　台帳一律（`raw`）は行を `confirmed`、会話を `inferred`、交代通知を `explicit` とする。B0 は単なる会話を外し、指定権が確認できない行、契約版違い、観測が最新既知変更より前または未来の行を `explicit` に下げる。それ以外の取消済み・有効区間外の行を外す。有効区間は開始を含み終了を含まない。

B1 は B0 に上表の条件を追加した模擬。N07〜09、11〜15、23 の **9 件はホストで停止**、N10/24 は `partial`、N05 は撤回された通知を除外。既定値は合成データの条件であり、実環境の欠損値を有効と見なす規則には使えない。模擬では B0 が除外した行に B1 の追加照合を行っていない。この順序の欠点を E4 で確認した。

**反証**　B0 は N12 だけでも十分性を棄却できる。B1 は反例を見込んで組んだ案で、この24件は独立評価ではない。別の対照として N01 と入力を同一にして、現実には取消済みなのに供給元が未報告という正解に変えると、B1 も同じ人を誤確定する。これは同じ応答の再採点で、上表の件数外。観測できない差を検証器で復元できるという仮説は不採用。

### E3 競合と基準式

後続の [E18](standalone.md#e18-pyshacl-との比較) は確認済み行の対象・出典と独立した観測行を突き合わせる。以下の E3 の共通判定と分けて扱う。

**実測**　E1・E2 の台帳一律・B0・B1 × 40件からホスト停止9件を除く111入力（重複を除くと20種類）を、現行 CLI、単純な判定式、pySHACL に与えた。全て v1 JSON Schema に適合。3方式で「確定した人物 ID または非確定」が **111/111 一致**、うち49回確定。入力の有効性と業務上の正解は異なる。共通の二値判定で優位差は出ていない。異なる処理系の理由・エラー種別、速度、メモリは比較していない。

- **基準式**　固定した契約 A の `contacts/v1` で主語一致、全行が `billing_contact / person`、対象 ID の集合が1要素、`confirmed` が1行以上、`coverage=complete` の論理積。v1 の通信検査や重複行 ID の拒否を代替しない。
- **R02**　同じ入力を行別ノードにし、明示的なルートを対象に `(row target)` の最小・最大個数を1、`(row certainty)` に確認済みがあること、網羅性、行ごとの主語・関係・型を検査。推論なし。根拠の真正性をどの方式にも追加で教えていない。
- **設定対照4回**　空グラフではクラス選択の対象が0件で適合、同じ必須条件でルートを明示すると不適合。`owner` の値型を `rdfs:range` からのみ得られるデータでは推論なしで不適合、RDFS 推論で適合。設定を変えたこの4回は111回に含めない。
- **A08 の対照4回**　無名形状で「文字列または int」を課し、全体と形状指定の両方で decimal は `OrConstraintComponent` 違反、int は適合。これは修正版での小さな確認で、任意の部分検証の保証ではない。

### E4 出典の確認と行の除外

**追加の模擬4件**。E2 の後に、現任の経理と前任の営業を組にした。営業の行を①終了時刻ちょうど、②同じ終了時刻だが別範囲、③取消済み、④取消済みだが参照先の証拠版が異なる、の順で変えた。正解は①③のみ経理を確定、②④は信頼境界違反でエラー。人物が偶然正しくても違反の見逃しとして数えた。

| ホスト側の順序 | 正常な2件 | 違反2件 | 採否 |
| --- | --- | --- | --- |
| B1 で失効行を先に除外 | 2件確定 | 2件とも見逃して確定 | この順序は棄却 |
| 範囲・原主語・原関係・証拠版の照合を除外前に移す | 2件確定 | 両方とも呼出し前に停止 | [先に出典を照合する原則](design.md#根拠を判断する順序)を採用 |

通過した6要求は同一内容で、現行 CLI は全て経理を返した。停止理由の `denied / evidence_mismatch` は模擬ホストの記録。新たな v1 の理由コードはない。E1〜E3 と別集計で、指定権や異議を含む全順列は未試験。

対照3件は列挙外の `packRef`、事実 ID 重複、未知の操作の順に `error.code` が `invalid / invalid / unsupported`。初回は検証側が未知の操作名も応答に返ると誤って仮定して停止した。応答は常に `ontology/validate/v1` という[契約](contract.md)に照らして検証側を直し、3件とも一致した。

### 保存と再現

以下は適合例7件の時点の研究記録。後続の[単体の交換検査と適合例の拡充](roadmap.md#現在地と採否)で実装と適合例のハッシュが変わった。保存済みの結果を現行版の成績として扱わず、異なる版での再生は別の比較として記録する。

結果の保管先は Satechi の `/Volumes/Satechi/Codex/Research/` 以下。リポジトリに実験データは含めない。

| 記録 | 相対パス | SHA-256 |
| --- | --- | --- |
| 前回 | `senselint-contacts-20261230-hwpwXp0C/results/comparison.jsonl` | `dea23f75abedaf7d7d7fe6486a87c855205fe37fb51de47384263b1d10812bc4` |
| E1〜E3 | `senselint-evidence-20261230-fe6968902dbb4651/results/evidence.jsonl` | `a9ddc12b07719ab2e3896ebaa6bc41dc6d68e3c02e8c8828728ce00cde010f6f` |
| A08 | 同じ `results/shape-selection.jsonl` | `5ebdcb1a3defc2df26bc54269c79c3decf22db16df276a6a4ce192b6ab86125f` |
| E4 | 同じ `results/ordering.jsonl` | `450262600a28ace7e331b4df9a9dc06b4d15e8317a5c79c10d576b754608f8a5` |

検証領域は `v-fe6968902dbb4651`。再現には新しい領域を使う。Apple Swift 6.4.4、Python 3.13.5、jsonschema 4.26.0、pySHACL 0.30.1、RDFLib と owlrl は 7.1.4。`evidence.jsonl` の1行目に依存版、ソース5本と契約2本の SHA-256、前提、集計、Turtle 形状、設定対照を保存した。2〜17行は E1、18〜41行は E2、末尾9行は前回の対照。初回と追加時のソース・契約ハッシュは一致。Suisui の受入用 `contracts/ontology/v1/{schema,cases}.json` とも当日のバイト一致のみ確認した。

1. リポジトリ直下で記録したハッシュを照合し、下記で CLI を用意する。今回の `verify.py` は適合7件・通信11件に成功。外部比較器は検証専用領域だけに入れる。
2. 各行の `raw / B0 / B1` の `request` を順に JSON Lines で CLI に渡す。`null` はホスト停止で送らない。`reply` と JSON 値を比較する。判定は `valid` なら唯一の候補、それ以外は非確定。`expected` と比較し、上表と同じ分母で集計する。
3. pySHACL では `urn:s:` を接頭辞とし、`root coverage` に文字列、`root row` に行 ID の IRI、各行の全フィールドを同名述語の文字列リテラルとして与える。`shape` を読み `validate` の `inference='none', advanced=False, abort_on_first=False` で実行し、`components` と確定対象を照合。設定対照は `shapeProbes` の `data / shape / inference`、A08 は別ファイルの `selection` を `use_shapes` に渡す。
4. E4 は `ordering.jsonl` の先頭4行で `hostEvidence` に対し上記4項目を行除外の前後で照合する。`B1 / bindingBeforeRemoval` の停止理由と要求を比較し、非停止分と末尾の対照3行を CLI で再生する。

```sh
V=$(~/.local/bin/verify-tmp new) || exit 1
run_check() {
  ~/.local/bin/verify-tmp run "$V" "$@"
}
run_check swiftc -swift-version 6 -module-cache-path "$V/target/cache" -whole-module-optimization -parse-as-library -module-name SenseLint -emit-module -emit-module-path "$V/target/SenseLint.swiftmodule" -emit-object Sources/SenseLint/*.swift -o "$V/target/SenseLint.o" || exit 1
run_check swiftc -swift-version 6 -module-cache-path "$V/target/cache" -I "$V/target" Sources/SenseLintCLI/main.swift "$V/target/SenseLint.o" -o "$V/target/senselint" || exit 1
run_check python3 -B verify.py "$V/target/senselint" || exit 1
run_check python3 -B -m pip --isolated install --no-compile --no-cache-dir --disable-pip-version-check --only-binary=:all: --target "$V/target/deps" pyshacl==0.30.1 rdflib==7.1.4 owlrl==7.1.4
```

比較時だけ Python の探索先頭に `$V/target/deps` を置く。確認後はローカルの検証領域の完了規則に従う。

## 言語と配布の一次資料

2026-12-30 調査。L01〜08 は資料の識別子。前回の [E5](#e5-判定と変換の実測) と [E6](#e6-変換で失われる不正) に加え、[E7〜E9 の判定比較・可搬性・機械検査](proof.md)と [E10〜E12 の実装・追試](proof.md#e10-規則変更時の検査)を実施した。[判断](design.md#実装言語と判定方法)と[切替条件](roadmap.md#言語と集約方法の再評価)は用途ごとに分けた。

- **L01 Swift を維持**　現行の [evaluate](../Sources/SenseLint/FactValidation.swift) は事実 ID・対象・出典を別々の集合で扱い、出力だけを整列する。確認済み対象の競合は [E11](proof.md#e11-swift-の集合と整列) で先頭との比較に変更した。[Swift 6.3 の Set.insert](https://github.com/swiftlang/swift/blob/swift-6.3-RELEASE/stdlib/public/core/Set.swift#L542-L546) と [整列処理](https://github.com/swiftlang/swift/blob/swift-6.3-RELEASE/stdlib/public/core/Sort.swift#L662) を参照した。これは読めた公開版で、測定した Apple Swift 6.4.4 とのソース同一性は未確認。既存の [ProductWire.decode と respond](../Sources/SenseLint/ProductWire.swift#L101-L147) の元バイト検査、再符号化後のメンバー数照合、失敗の返却を共用できる。
- **L02 Rust を比較に採用**　[1.96.0 の HashSet.insert](https://github.com/rust-lang/rust/blob/1.96.0/library/std/src/collections/hash/set.rs#L1034) は内部集合へ委譲する。[HashSet の反復順](https://doc.rust-lang.org/std/collections/struct.HashSet.html)を応答順にしない。[ipnsort](https://github.com/rust-lang/rust/blob/1.96.0/library/core/src/slice/sort/unstable/mod.rs#L114) には整列済みの走査があり、[Vec.dedup](https://doc.rust-lang.org/std/vec/struct.Vec.html#method.dedup) は隣接要素だけを除く。先に整列し、入力順を変えて測った。将来の JSON 実装では [Serde の未知項目拒否](https://serde.rs/container-attrs.html) と [1.0.228 の重複検出](https://github.com/serde-rs/serde/blob/v1.0.228/serde_derive/src/de/struct_.rs#L269) が参考になる。直接の構造体復号と辞書経由を区別する。Serde は未導入・未計測。
- **L03 Lean を判定モデルの証明に採用**　[4.37.1 での証明結果](proof.md#e9-lean-による機械検査)・[規則変更時の検査](proof.md#e10-規則変更時の検査)と、先に調査した以下の版を区別する。　[公式の elaboration と compilation](https://lean-lang.org/doc/reference/latest/Elaboration-and-Compilation/) はカーネルの型検査と実行コード生成を分ける。[Lean 4.21.0 の type_checker::check](https://github.com/leanprover/lean4/blob/v4.21.0/src/kernel/type_checker.cpp#L329-L332) は型推論の中核を呼ぶ。集約状態を結合しても候補・出典集合と違反フラグが変わらないことを示す際、ID 集合だけでは重複が消える。行数も保持し、集合の大きさと比較する。モデルの証明が成立しても Swift への対応と出典の真正性は別途必要。
- **L04 MoonBit/Wasm・Wasm GC を移植試験に採用、配布は見送り**　[初回](proof.md#e8-可搬な意味判定)と [2ホストでの追試](proof.md#e12-原文と全配列の照合)。　[core b379dd9 の HashSet::add_with_hash](https://github.com/moonbitlang/core/blob/b379dd9053726c2e88a721c7a0ca78d1f9711a5c/hashset/hashset.mbt#L99-L122) は同じキーを判別してから表を拡張する。[JSON パーサ](https://github.com/moonbitlang/core/blob/b379dd9053726c2e88a721c7a0ca78d1f9711a5c/json/parse.mbt#L166-L184)は[既定で重複を許す](https://github.com/moonbitlang/core/blob/b379dd9053726c2e88a721c7a0ca78d1f9711a5c/json/parse.mbt#L31-L35)。`reject_duplicate_keys=true` と未知項目拒否を別々に試した。[FFI](https://docs.moonbitlang.com/en/latest/language/ffi.html) と [パッケージの出力設定](https://docs.moonbitlang.com/en/latest/toolchain/moon/package.html) によると Wasm と Wasm GC で表現やホスト要件が異なる。今回の転送と import の検査は Node と Bun に限られ、他の配布先の互換性は未確認。
- **L05 Blood の運用を見送り**　[公式サイト](https://blood-lang.org/)と [anomalyco/blood 1147dfd の README](https://github.com/anomalyco/blood/blob/1147dfd94b430f32570260d816b2a4e47ca49df1/README.md) を対象にした。ネイティブと Wasm に出力でき、型付き JSON 生成もある。[std/json.blood](https://github.com/anomalyco/blood/blob/1147dfd94b430f32570260d816b2a4e47ca49df1/std/json.blood#L1037-L1042) の説明では、派生構造体は認識済みキーの重複を拒否する一方、文字列キーの Map は後勝ち。[未知項目の拒否](https://github.com/anomalyco/blood/blob/1147dfd94b430f32570260d816b2a4e47ca49df1/std/json.blood#L208-L225) は既定で無効。これはソース上の記述で動作は未確認。[対応表](https://github.com/anomalyco/blood/blob/1147dfd94b430f32570260d816b2a4e47ca49df1/docs/targets.md#L11)の macOS arm64 下限15は[現行パッケージ](../Package.swift)の14より高い。1.0 前の互換性を保証せず、[所有権検査の既知の問題](https://github.com/anomalyco/blood/blob/1147dfd94b430f32570260d816b2a4e47ca49df1/.github/SECURITY.md) もある。公式サイトの他用途の速度を v1 の予測値には使わない。
- **L06 Python は合成と照合に採用**　[標準 json の重複キーの扱い](https://docs.python.org/3.13/library/json.html#repeated-names-within-an-object) を E6 で検証。既定の辞書化は受入処理には不適。候補の出力比較は復号値の比較で、出力バイト自体の一致や重複キーの不在を保証しない。
- **L07 C++ は追加を見送り**　[libc++ 21.1 の __introsort](https://github.com/llvm/llvm-project/blob/llvmorg-21.1.0/libcxx/include/__algorithm/sort.h#L717) と [string_view の寿命条件](https://eel.is/c%2B%2Bdraft/string.view.template) を確認。借用した文字列の整列は Rust でも比較できた。呼出し元バッファの破棄後まで参照を持ち出さない管理が増え、今回の配布条件では別実装の利点を特定できない。C++ の速度や Apple 同梱版との同一性は未確認。

- **L08 Bend2 は比較に限定**　[固定版の一次資料と試作](proof.md#一次資料と測定範囲)を参照。2.0.41 の Bun ローダーで計算を再現した。[件数が同じで内容が異なる反例](proof.md#追加対照と配布条件)があり、入力変換を含めた優位や v1 全体の互換性は示せず、本番採用は見送った。

**Blood の配布条件を確認した別試験（2026-12-30）**　Suisui で [v0.0.26 の設定](https://github.com/anomalyco/blood/blob/v0.0.26/docs/blood-defaults.md#macos-version)を検証した。macOS arm64 静的ライブラリの全21オブジェクトで、14.0 指定時の `minos` は15.0、14.4 指定時は14.4。現行の14.0下限を満たさない。旧 OS での動作は未検証。対象は Yomikaji の判断関数で、SenseLint の性能は測っていない。原文の重複キー検査と確定判定は別に検証する。 記録は Satechi の `Codex/Research/suisui-languages-20261230-zZAmpLd3/results/targets.txt`。

## E5 判定と変換の実測

依頼 `suisui-lang-20261230-1244`。検証用の [Swift](../research/selection/Probe.swift)、[Rust](../research/selection/probe.rs)、[入力生成・照合・測定](../research/selection/run.py) は製品から呼ばない。SwiftPM のターゲット、契約、適合例、共通処理、依存は変更していない。

### 比較範囲

- **判定**　復号済みの入力から、形式・件数、主語、事実 ID、関係・型、確認の競合、網羅性、欠落、曖昧性、未確認を検査し、結果の3配列を整列するまで。Swift は現行 `FactValidation.evaluate` と一巡集約。Rust は複数走査の集合方式、一巡集約、配列の整列と隣接重複除去。「一巡」は各行から情報を集める回数を指す。前段の入力検査と最後の整列は全方式で測定に含めた。
- **計算量**　固定長の識別子として、集合方式は平均で行数 n に比例する集約に、各出力の要素数 k ごとの O(k log k) の整列が加わる。一巡で確認済み対象を最初の値と比べても、全候補と全出典を返すため保持量は最悪 O(n)。配列方式は事実 ID・対象・出典を各 O(n log n) で整列し、事実 ID の数が減れば拒否する。単一の候補だけ保持する方法では保留時の証拠が欠ける。
- **言語間の差**　Rust は専用入力上の `&str` を借用し、出力も借用した文字列のベクトル。Swift は `String` と配列。確保・文字列比較・破棄の差を含む。Rust は標準ライブラリだけを使用。両言語の「集合」「一巡」は同じ方針だが、確保戦略やループの細部まで統一した言語性能の比較ではない。
- **要求から応答まで**　Swift のみ。現行はメモリ上の `Product.respond`、試作は `ProductWire.respond(Fused.self, to:)`。同じ要求のバイト列、文脈と構造検査、ローカル呼出し前の再検査・要求の再符号化、判定、出力検査、応答符号化を含む。試作も呼出し前に現行の `validateInput` を維持した。CLI 起動・改行・IPC・交換先応答の再計算・Suisui 統合・出典照会を含まない。試作は外側の伝送エラー変換を持たない。Rust の v1 受入れ、全製品の適合、言語間の直結は未測定。

### 正しさと失敗

[既存18件](../contracts/v1/cases.json) と、両パックの3網羅状態、行の順列、エラーの競合、0・128・129行、1・256・257バイト、範囲外文字、空の根拠、未知の確度・パックなど263件、測定用8件。**289件、異なる入力253件**。適合例は既存の期待値、追加分は条件別に期待理由を先に指定し、Python が期待配列を生成した。Swift 2方式と Rust 3方式の判定、Swift 2方式の応答を比較し、各289件で不一致0件。順序を含む配列と理由を照合。Swift 応答では文脈・版、エラーのコードと理由も照合した。反例の派生を含むため独立した正解率の推定には使えない。

- 確定17。保留は incomplete 45、missing 3、ambiguous 9、unconfirmed 4。意味の違反は wrong_relation 38、type_mismatch 38、conflict 40。呼出し失敗は invalid 56、denied 37、limit 2。
- 例として、確認済み対象の競合と型違い、関係違いが揃えば網羅性にかかわらず wrong_relation。ID 重複と別主語が揃えば denied。別主語と空の根拠が揃えば形式検査で invalid。同じ対象・出典で別 ID が二つなら、完全かつ両方確認済みのとき両 ID を返す。
- 別枠で現行 Swift のみ元の JSON 8件を照合。重複キー、余分なキーと余分な null、必須値の null で invalid、別操作で unsupported、文脈欠落・壊れた JSON で伝送 invalid、1 MiB 超で伝送 limit。全て想定どおり。失敗時の時間は未測定。

### 時間と資源

Apple M4、macOS 27.0 arm64、Apple Swift 6.4.4、rustc 1.96.0、Python 3.13.5。1ジョブで10方式を順に実行し、先頭を1方式ずつ回して10周。1方式1周ごとに新規プロセスで8入力を同じ順に測定。入力ごとに3回予熱。判定・変換は1/16/128行で各1,024/512/64回、Swift 復号・応答は各128/64/8回。結果の長さ・個数などを消費し、同群の合計を照合した。Rust は [black_box](https://doc.rust-lang.org/std/hint/fn.black_box.html)、Swift はインラインを抑えた関数と積算値を使った。最適化の完全な同等性は保証しない。

表の単位は µs/要求。各バッチの時間を反復数で割った値の**10周の中央値**。括弧内は最小–最大。個別要求の p95 ではない。ほかの製品の検証が並行し得る環境で、CPU 固定や外れ値の除外はしていない。

- `same` は対象1件、出典最大4件、全て確認済み。`distinct` は全対象と全出典が異なる競合。`ordered` は同じ行を ID 順にした対照。通常の並びは Python の seed 42 で混ぜた。
- `partial` は全て推定・部分観測。`wrong` は競合に末尾の関係違い・網羅性不明を加えた。`long` は同じ対象で出典 ID が各256バイト。時間測定は contacts/v1。

| 入力 | Swift 現行 | Swift 一巡 | Rust 集合 | Rust 一巡 | Rust 整列 |
| --- | ---: | ---: | ---: | ---: | ---: |
| same1 | 0.66 (0.65–0.82) | 0.39 (0.38–0.52) | 0.24 (0.22–0.29) | 0.19 (0.17–0.26) | 0.12 (0.11–0.21) |
| same16 | 3.34 (3.16–3.94) | 3.21 (3.04–3.39) | 1.33 (1.29–1.57) | 1.51 (1.43–1.82) | 1.32 (1.26–1.66) |
| same128 | 26.43 (24.02–27.73) | 23.98 (22.84–26.32) | 9.18 (8.44–11.74) | 10.79 (9.68–11.78) | 10.44 (9.68–11.73) |
| distinct128 | 36.72 (36.36–46.36) | 41.45 (37.03–43.43) | 12.29 (11.30–16.56) | 16.92 (16.18–18.26) | 9.71 (9.15–11.03) |
| ordered128 | 35.69 (33.91–45.94) | 40.41 (39.82–45.82) | 12.27 (11.58–13.54) | 17.54 (16.81–18.06) | 5.14 (4.83–5.93) |
| partial128 | 31.40 (29.07–36.73) | 39.92 (37.52–42.34) | 10.83 (10.20–11.73) | 17.24 (16.60–22.36) | 9.57 (8.60–10.78) |
| wrong128 | 33.81 (32.11–35.07) | 39.94 (37.48–42.04) | 10.93 (10.39–11.97) | 17.25 (16.00–18.40) | 9.62 (8.93–11.51) |
| long128 | 102.46 (100.19–126.19) | 131.04 (127.43–144.62) | 29.76 (27.19–33.47) | 41.25 (38.87–48.62) | 24.45 (22.65–26.23) |

次の表の「復号」は検査付きの `ProductWire.decode` 単独で、再符号化を含む。「書出し」は型付き Swift 入力から実験専用のタブ区切りを作る時間、「読込み」は同じ形式から Rust の借用列を作る時間。試験入力でタブ・改行・カンマを使わず、Swift が書き出した行と Python の生成行を照合した。この制約は v1 に追加しない。全処理を別々に測ったため、列の足し引きから未測定の通信費や製品速度は推定しない。

| 入力 | Swift 復号 | Swift 現行応答 | Swift 一巡応答 | Swift 書出し | Rust 読込み |
| --- | ---: | ---: | ---: | ---: | ---: |
| same1 | 14.07 | 27.20 (26.47–31.81) | 26.73 (25.79–36.94) | 0.43 | 0.09 |
| same16 | 80.67 | 137.98 (135.58–152.51) | 139.33 (135.37–153.30) | 3.54 | 0.95 |
| same128 | 571.41 | 946.49 (933.61–1077.95) | 951.23 (926.80–1144.85) | 25.72 | 6.76 |
| distinct128 | 579.26 | 963.27 (946.35–1129.40) | 978.58 (952.50–1109.87) | 26.11 | 6.94 |
| ordered128 | 580.12 | 968.02 (943.47–1063.25) | 974.71 (955.36–3516.64) | 25.60 | 7.03 |
| partial128 | 580.19 | 959.57 (934.11–1112.60) | 974.18 (951.42–2698.29) | 24.98 | 6.68 |
| wrong128 | 573.14 | 964.66 (935.45–1051.27) | 964.46 (950.01–2061.78) | 25.66 | 6.58 |
| long128 | 1012.12 | 1858.95 (1832.00–2243.88) | 1887.56 (1864.81–3079.46) | 28.44 | 7.52 |

**判断**　same128 で Rust 集合は9.18、整列は10.44。多対象の競合では集合12.29、整列9.71、整列済みなら整列5.14。重複の多寡や並びを固定せずに順位はつけられない。Swift の一巡化で判定の中央値が下がった same128 でも応答の中央値は改善しなかった。この入力では Swift の書出しだけで25.72かかり、Swift 現行と Rust 集合の判定差17.25を上回った。この変換を挟む設計を採らず、次は元の JSON から同じ応答を返す処理全体を比較する。

**資源**　macOS `/usr/bin/time -l` の最大 RSS の10周中央値は Swift 現行判定7,634,944、同応答7,962,624、Rust 集合2,408,448、整列2,359,296バイト。試作実行ファイルは Swift 232,440、Rust 510,312バイト。プロセスには読込・試作・ランタイムの差があり、Swift のみ JSON と共通処理を含む。カーネル単独の追加メモリ、配布総量、保守費の優劣には換算しない。

## E6 変換で失われる不正

E5 の same1 を基に、先に別の値を持つ同名キーを1つ挿入し、正しい値を後ろに残した。対象は coverage（unknown）、certainty（inferred）、evidenceRef（空）、要求内の input.subject（outside）、targetType（document）、relation（general）。例えば `"certainty":"inferred","certainty":"confirmed"`。現行 Swift に直接渡すと **6/6 が error.code=invalid**。Python 3.13.5 の既定の `json.loads` と `json.dumps` を経由すると全て元の正常例になり、**6/6 が valid/confirmed**。変換後の入力だけで重複は復元できない。実運用のホストがこの変換を行うとする証拠はない。

副作用の確認として、8負荷を順方向と逆方向に同一プロセス内で渡し、入力ごとの結果が両言語で一致した。Swift の元 JSON 試験と両言語の照合の計3プロセスで標準エラーは空、作業ディレクトリ直下の項目名は前後一致。外部接続、任意のファイル変更、瞬間的な書込みが一切ないことまでは証明しない。検証は合成入力とローカル実行のみ。

## 言語比較の再現

[試作一覧](../research/selection/)を使う。実施時の検証領域は `v-14b4baf9ad994499`、集計先は次の通り。

```text
/Volumes/Satechi/Codex/Research/senselint-lang-20261230-14b4baf9ad994499/results/
```

- `comparison.json` は入力集合・ソース・契約の SHA-256、版、判定件数、バイナリサイズ、10周×10方式×8入力の800行、100プロセスの RSS、範囲と中央値を収録。`samples` は周、方式、入力、回数、合計 ns、検算値の順。`process_rss_bytes` は周、方式、最大 RSS。測定値は同じマシンでも揺れる。
- `boundary.json` は E6 の生入力6件、辞書経由後の共通入力、応答12件、順序と作業先の確認結果を収録。両ファイルは継続参照するローカルの研究記録。製品の実行には不要。

SenseLint 直下で次を順に実行する。再現先は検証 ID から新しく作る。ビルドと判定のみなら最後の引数を `--check` にする。外部取得や依存追加は不要。

```sh
set -e
V=$(~/.local/bin/verify-tmp new) || exit 1
R="/Volumes/Satechi/Codex/Research/senselint-lang-${V##*/}/results"
~/.local/bin/verify-tmp run "$V" swiftc -O -swift-version 6 -j 1 -whole-module-optimization -parse-as-library -module-cache-path "$V/target/modules" Sources/SenseLint/*.swift research/selection/Probe.swift -o "$V/target/probe-swift"
~/.local/bin/verify-tmp run "$V" rustc --edition=2021 -C opt-level=3 -C codegen-units=1 research/selection/probe.rs -o "$V/target/probe-rust"
~/.local/bin/verify-tmp run "$V" python3 -B research/selection/run.py "$R"
```

E6 の主要な反例は次で再現する。重複を保存した文字列を先に渡し、辞書化後の同じ入力と比べる。

```sh
~/.local/bin/verify-tmp run "$V" python3 -B - <<'PY'
import json, sys
sys.path.insert(0, 'research/selection')
import run
base = run.envelope(next(run.workloads())['input'])
pairs = [('"complete"', '"unknown","coverage":"complete"'),
         ('"confirmed"', '"inferred","certainty":"confirmed"'),
         ('"e0"', '"","evidenceRef":"e0"'),
         ('"subject":"s"', '"subject":"outside","subject":"s"'),
         ('"person"', '"document","targetType":"person"'),
         ('"billing_contact"', '"general","relation":"billing_contact"')]
raw = [base.replace(a, b, 1) for a, b in pairs]
converted = [json.dumps(json.loads(s), separators=(',', ':')) for s in raw]
assert converted == [base] * 6
ys = list(map(json.loads, run.invoke('swift', 'raw', raw + converted)[0]))
assert len(ys) == 12 and all(y['error']['code'] == 'invalid' for y in ys[:6])
assert all(y['output']['reason'] == 'confirmed' for y in ys[6:])
PY
```

全プロセス終了後、検証領域に秘密・ソース・恒久成果物がなく継続利用が不要なことを確認した場合だけ `~/.local/bin/verify-tmp finish "$V"` を実行する。

## 既存の連携案との対応

- **H01 限定採用**　[ActionPlanValidator.validate](https://github.com/albert-einshutoin/Suisui/blob/1f0d6f8ce79211064861bae2649fecd482508f12/Sources/SuisuiCore/Planning/ActionPlanValidator.swift#L10-L69) の項目別診断を参考にする。必須・リスク・承認の検査はホストに残し、意味判定の前後で [H02 既存テスト](https://github.com/albert-einshutoin/Suisui/blob/1f0d6f8ce79211064861bae2649fecd482508f12/Tests/SuisuiCoreTests/ActionPlanValidatorTests.swift) の期待を維持する。旧リンクは出発点。ローカルの該当箇所を読み、過去コミットとの同一性やテスト実行は未確認。
- **H03〜05**　既存の3件の Issue は[連携の比較対象](roadmap.md#既存計画との接続)。当初の候補として扱い、現時点の実装状況を根拠にしない。
- **H06 限定採用**　旧案 `validate(facts, schemaVersion, ruleset)` の出典・版・診断を将来案に残す。現行呼出しは [v1](contract.md) のみ。同名二人は保留して許可範囲で再観測、別会議の添付は対象依頼の受領に使わない。旧「担当者」の分割は元版を保持し、解決できない対応を自動移行しない。Q1/Q2 と版間試験で検証する。
