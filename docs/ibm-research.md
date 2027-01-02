# E29 IBM関連資料の判断

[設計](design.md#因果と証拠の扱い) · [ロードマップ](roadmap.md#出典と因果の検証) · [回帰試験](../Tests/SenseLintTests/VocabularyTests.swift)

2027年1月の公開ページを確認。成果・手順を区別するが、SenseLintは外部操作の履歴を観測しない。監視されていない実行経路に違反がないという証明はできない。

## P0 規則と工程

[講演録](https://ai.engineer/talks/hUCn9ZnXujQ-build-coding-agent-harness-from-empty-loop)と[著者の解説](https://tej.as/blog/how-to-build-a-coding-agent-harness)は小さなループから機能を段階的に追加する。[企業方針の強制](https://research.ibm.com/publications/towards-enforcing-company-policy-adherence-in-agentic-workflows)は方針から検証可能なガードを作り、操作前に適用する。[OpenAPI契約](https://developer.ibm.com/tutorials/agent-harness-engineering-openapi-tool-contracts/)はツール境界の契約を扱う。[工程レベル評価](https://arxiv.org/abs/2610.01833)と[計画と行動](https://arxiv.org/abs/2604.12147)は最終結果だけでは工程違反を見落としうることを扱う。[ST-WebAgentBench](https://arxiv.org/abs/2410.06703)と[Governance by Construction](https://arxiv.org/abs/2605.20874)は安全性や操作ガバナンスも評価対象とする。SenseLintは事前固定の型・関係・必須事実・出典を検査する。自然文を自動で権威ある規則に変えること、操作の許可と順序監視は採用しない。

## P1 知識の汚染と矛盾

[IBM評価概説](https://www.ibm.com/jp-ja/think/topics/ai-agent-evaluation)と[評価ワークフロー](https://developer.ibm.com/learningpaths/watsonx-orchestrate-agentops/agent-evaluation-workflows/)は中間段階の評価を扱う。[異種データの検索研究のIBM配信版](https://d3ccyth396mz21.cloudfront.net/publications/efficient-context-retrieval-for-data-centric-agents-over-heterogeneous-sources)は検索と実行を分け、スキーマ・APIと実際の対象の対応付けを課題としている。検索順位で原本を確定しない。[CUGA](https://research.ibm.com/blog/cuga-agent-framework)と[BeeAI](https://research.ibm.com/blog/ai-agent-reliability-beeai)は実行段階の制御を論じる。SenseLintは原本・転載・抽出・AIを分けて検査し、異なる確認済み対象を矛盾とする。実行環境や外部ツールは導入しない。原本や指定権の真正性は独立したホスト観測に依存する。

## P2 変更の影響と評価

[Measuring Agents in Production](https://proceedings.mlr.press/v306/pan26a.html)は実運用の調査、[ITBench](https://research.ibm.com/blog/it-agent-benchmark)はIT業務の評価を扱う。[投資と価値](https://www.ibm.com/thought-leadership/institute-business-value/jp-ja/report/agentic-ai-profits)、[規模拡大](https://www.ibm.com/thought-leadership/institute-business-value/report/scale-agentic-ai)、[業務運用](https://www.ibm.com/thought-leadership/institute-business-value/report/agentic-ai-enterprise-operations)、[実行基盤](https://www.ibm.com/think/insights/beyond-conversational-ai-why-forward-deployed-engineers-need-harness-for-real-execution)は導入と運用の背景であり、本製品の精度や費用対効果を実証しない。版差を返す既存 `changes` は限定採用。影響先の全自動探索は、完全な依存関係と独立した正解集合がないため保留する。採用や撤回には新旧を同じ入力と採点版で評価し、誤確定・過剰保留を測る。

## 再現と未確認

`V=$(~/.local/bin/verify-tmp new) || exit 1` の後に `~/.local/bin/verify-tmp run "$V" make ci`。`VocabularyTests.testCorrectValueDoesNotMaskUnverifiedRouteOrRuleChange` は原本2件の正例1、同じ値のAI・抽出・転載3、矛盾1、旧版と変更後の出典不足を合成する。正常1件を確定し、3件を保留、矛盾を不正とし、旧版を拒否、再評価後の不足を保留する。競合実装や実運用の測定ではない。

動画 [1](https://youtu.be/hUCn9ZnXujQ)・[2](https://youtu.be/Ui3NfHhkhZI)・[3](https://youtu.be/NdrSPm6NCdk)・[4](https://youtu.be/BwXremQ-i6I)・[5](https://youtu.be/oWVmQDqZ7tw)・[6](https://youtu.be/iZX6d0OdZys)・[7](https://youtu.be/Ons1Fv3IE4U)・[8](https://youtu.be/ZVPlLaehjLk) は直接取得できず、1のみ上記講演録を確認した。4は[第三者の掲載した概要](https://agenteabierto.com/blog/videos/youtube-video/BwXremQ-i6I)から汚染と矛盾を話題にしていることを確認したが、映像は未確認。[AssetOps](https://research.ibm.com/blog/asset-ops-benchmark)も取得できず内容は未確認。未確認資料に固有の結論を割り当てない。全文や動画にアクセスできる環境で確認してから再評価する。
