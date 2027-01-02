# E29 IBM関連資料の判断

[設計](design.md#因果と証拠の扱い) · [ロードマップ](roadmap.md#出典と因果の検証) · [回帰試験](../Tests/SenseLintTests/VocabularyTests.swift)

2027年1月の公開ページを確認。成果・手順を区別するが、SenseLintは外部操作の履歴を観測しない。監視されていない実行経路に違反がないという証明はできない。

## P0 規則と工程

[講演録](https://ai.engineer/talks/hUCn9ZnXujQ-build-coding-agent-harness-from-empty-loop)と[著者の解説](https://tej.as/blog/how-to-build-a-coding-agent-harness)は小さなループから機能を段階的に追加する。[企業方針の強制](https://research.ibm.com/publications/towards-enforcing-company-policy-adherence-in-agentic-workflows)は方針から検証可能なガードを作り、操作前に適用する。[OpenAPI契約](https://developer.ibm.com/tutorials/agent-harness-engineering-openapi-tool-contracts/)はツール境界の契約を扱う。[工程レベル評価](https://arxiv.org/abs/2610.01833)と[計画と行動](https://arxiv.org/abs/2604.12147)は最終結果だけでは工程違反を見落としうることを扱う。[ST-WebAgentBench](https://arxiv.org/abs/2410.06703)と[Governance by Construction](https://arxiv.org/abs/2605.20874)は安全性や操作ガバナンスも評価対象とする。SenseLintは事前固定の型・関係・必須事実・出典を検査する。自然文を自動で権威ある規則に変えること、操作の許可と順序監視は採用しない。

## P1 知識の汚染と矛盾

[IBM評価概説](https://www.ibm.com/jp-ja/think/topics/ai-agent-evaluation)と[評価ワークフロー](https://developer.ibm.com/learningpaths/watsonx-orchestrate-agentops/agent-evaluation-workflows/)は中間段階の評価を扱う。[異種データの検索研究のIBM配信版](https://d3ccyth396mz21.cloudfront.net/publications/efficient-context-retrieval-for-data-centric-agents-over-heterogeneous-sources)は検索と実行を分け、スキーマ・APIと実際の対象の対応付けを課題としている。検索順位で原本を確定しない。[CUGA](https://research.ibm.com/blog/cuga-agent-framework)と[BeeAI](https://research.ibm.com/blog/ai-agent-reliability-beeai)は実行段階の制御を論じる。SenseLintは原本・転載・抽出・AIを分けて検査し、異なる確認済み対象を矛盾とする。実行環境や外部ツールは導入しない。原本や指定権の真正性は独立したホスト観測に依存する。

## P2 変更の影響と評価

[Measuring Agents in Production](https://proceedings.mlr.press/v306/pan26a.html)は実運用の調査、[ITBench](https://research.ibm.com/blog/it-agent-benchmark)はIT業務の評価を扱う。[投資と価値](https://www.ibm.com/thought-leadership/institute-business-value/jp-ja/report/agentic-ai-profits)、[規模拡大](https://www.ibm.com/thought-leadership/institute-business-value/report/scale-agentic-ai)、[業務運用](https://www.ibm.com/thought-leadership/institute-business-value/report/agentic-ai-enterprise-operations)、[実行基盤](https://www.ibm.com/think/insights/beyond-conversational-ai-why-forward-deployed-engineers-need-harness-for-real-execution)は導入と運用の背景であり、本製品の精度や費用対効果を実証しない。版差を返す既存 `changes` は限定採用。影響先の全自動探索は、完全な依存関係と独立した正解集合がないため保留する。採用や撤回には新旧を同じ入力と採点版で評価し、誤確定・過剰保留を測る。

[AssetOpsBench論文v4](https://arxiv.org/abs/2506.03828v4)は人が作成した産業業務の問い合わせと模擬IoT環境でエージェントの構成を比較する。[ITBench論文v1](https://arxiv.org/abs/2502.05352v1)はIT業務のシナリオと指標を示す。論文の要旨を確認した範囲では、いずれもSenseLintの出典認証や変更影響の網羅性を保証しない。業務別評価の参考に留め、模擬環境の結果を実業務の成績にしない。両ベンチマークは今回実行していない。

## 再現と未確認

`V=$(~/.local/bin/verify-tmp new) || exit 1` の後に `~/.local/bin/verify-tmp run "$V" make ci`。`VocabularyTests.testCorrectValueDoesNotMaskUnverifiedRouteOrRuleChange` は原本2件の正例1、同じ値のAI・抽出・転載3、矛盾1、旧版と変更後の出典不足を合成する。正常1件を確定し、3件を保留、矛盾を不正とし、旧版を拒否、再評価後の不足を保留する。競合実装や実運用の測定ではない。

動画 [1](https://youtu.be/hUCn9ZnXujQ)・[2](https://youtu.be/Ui3NfHhkhZI)・[3](https://youtu.be/NdrSPm6NCdk)・[4](https://youtu.be/BwXremQ-i6I)・[5](https://youtu.be/oWVmQDqZ7tw)・[6](https://youtu.be/iZX6d0OdZys)・[7](https://youtu.be/Ons1Fv3IE4U)・[8](https://youtu.be/ZVPlLaehjLk) の映像・音声は未取得。1の講演録は直接確認し、以下は親側から提供された公式概要・章立てに基づく。1は予算・権限と工程、2は段階読込と別文脈への委任、3は採点器の偏りと人の判定との校正、4は汚染と矛盾、5は重大反例と経路評価、6はツール実行記録、7はMCPと業務連携、8はフレームワーク選定を扱う。

この概要は既存の採否を支持する。P0は独立して固定された規則と証拠を検査し、P1は汚染・矛盾を確定に使わない。P2は規則の版差を示し、影響先の自動探索は保留する。権限・工程・実行記録・MCP・委任・フレームワーク選定はホスト側。重大反例と正常例の両方を回帰に残し、評価器の人による校正は統合評価で実施する。概要だけでは映像全編の具体的な手法や性能を検証できず、動画・ベンチマークの実行も未測定。追加の一次資料や独立評価を得た場合に再評価する。
