# E23 失敗履歴から何を確定できるか

[設計](design.md#担当と連携) · [再評価条件](roadmap.md#出典と因果の検証) · [組込用の判定](../Sources/SenseLint/FactValidation.swift) · [回帰試験](../Tests/SenseLintTests/LearningTests.swift)

画面の報告と、その報告を転記したチケットは同じ出典である。転記を128件集めても仮説に留める。ホストが別に確認したログで同じ失敗と原因を裏付けたとき、初めて出典付きの既知事象にできる。対応規則の変更には別の承認が要る。

## LayerX の報告と採否

| 原典 | 記事にあること | SenseLint の採否 |
| --- | --- | --- |
| [背景と構成](https://tech.layerx.co.jp/entry/why-we-built-our-background-agent)（2026-10-22） | セッションを振り返り、プロンプトや技能へ改善を戻す構想。共有は閲覧権限に従う | 失敗と改善候補を対応付ける考えを採用。履歴の取得・共有・蓄積、規則の書換えは持たない |
| [アラート巡回](https://tech.layerx.co.jp/entry/haro-alert-loop)（2026-11-17） | 既知事象と運用手順を分ける。同じ学びが2回以上なら調査手順に反映できる一方、担当範囲等は提案に留める。約3週間半で手順5本を追加。同じ修正の重複を事前照合で抑えた | 知識と提案の分離を採用。反復回数だけで事実や判断規則を確定する方法は見送り。照合対象を決める権限や重複操作の防止はホストに残す |
| [探索的テスト](https://tech.layerx.co.jp/entry/haro-et-agent)（2026-11-16） | 操作担当の報告を別のモデルがログやコードで調べた。約10時間で47シナリオ、報告22件を5原因に整理。仕様13件中、画面で確認できたのは10件 | 裏取りと未確認の区別を採用。同じ根拠を複数モデルが読んでも独立とはみなさない。残りの仕様の正否を推定しない。モデル選定と起動は対象外 |

記事中の運用値と以下の合成実験を区別する。haro 本体、モデル、社内 Wiki は利用していない。記事の運用値も再測定していない。

## 組込用の使い方

```swift
let review = SenseLintReviewCore(scopeRef: "scope", workId: "work", sourceRevision: "src2",
    complete: true, entries: [
        ("o", "failure", "failure_observation", "cause", "screen", .verified, [], []),
        ("c", "failure", "independent_check", "cause", "log", .verified, [], [])
    ])
let finding = try review.assessLearning(
    context: context, currentSourceRevision: currentRevision,
    failureRef: "failure", causeRef: "cause", purpose: .diagnosis)
```

- 1回で同じ範囲・仕事・原記録版における失敗と原因の1組を検査する。`context` の範囲・仕事と独立に固定した `currentRevision` を照合する。要求版で原記録版を代用しない。`requestId` は原因 ID ではない。同じ原因の別報告を束ねて再検査する際は、ホストが同じ失敗に属することを確認してから `failureRef` を割り当てる。
- 行は順に一意の行 ID、失敗 ID、観測か裏取りの役割、原因 ID、原出典 ID、審査状態、異議、解消 ID。`evidenceRef` は転載先や配信の ID ではなくホストが同定した原出典 ID とする。原記録と役割を独立に照合できた場合にのみ `.verified` を与える。出典不明なら `.unknown` または不完全として扱う。2つの役割名はローカル専用で、v1 の関係に追加しない。
- `.diagnosis` は、全行の審査が完了し、観測があり、観測元の集合に含まれない裏取り元が1件以上あれば `.knownIssue(evidenceRefs:)` を返す。出典は一意・ASCII 昇順。同じ原出典の行を先に落とすと撤回を隠すため、全行を検査してから集約する。未確認・網羅不足・未解消異議・独立した裏取り不足は `.hypothesis`。ホストは未確認の行と理由を保持し、次回も範囲を縮めず再検査する。
- `.ruleChange` は正常な呼出しでも `.ruleChangeRequiresApproval` しか返さない。証明済みの印は付かない。診断も必要なら別に評価する。承認済みへの状態変更、業務事実の生成、実行許可、履歴の保存は行わない。
- 範囲・仕事・失敗・原因・役割が異なる、撤回・禁止・異議に対応しない解消がある場合は `denied`。旧原記録版は `stale`、行 ID 重複や識別子形式の違反は `invalid`、行・異議・解消の各合計が128件を超えると `limit`。エラーでは全体を破棄する。ホストが転記に別の原出典 ID を与えた、別原因を混ぜて同じ ID にした、撤回を伝えなかった場合は識別できない。

## 同じ履歴の再生

[比較器](../research/observation/Learning.swift)で期待結果を先に記述した24例を正順・逆順で実行した。異なる診断例は21件、変更案は3件。反転は独立した事例数に加えない。

| 判定を代用した場合 | 既知にできる5件で成立 | 既知にできない16件でも成立 |
| --- | ---: | ---: |
| 既存 E22 の工程で指定した文書2行が返る | 4 | 3 |
| 同じ失敗と原因の行が2件以上ある | 5 | 13 |
| 観測と別出典の確認済みの組が一つある | 5 | 9 |
| E23 の `knownIssue` | 5 | 0 |

- E22 は実装を呼んだ。v1 は失敗履歴を表現できないため、試験だけで主語と対象を会議と文書の ID に投影し、固定した `o→screen` と `c→log` を要求した。全候補は confirmed、原行照合済み、1端末。同じ審査状態・異議・網羅性・版を使った。観測だけ2行、確認だけ2行、観測元を裏取りにも使った場合を区別できず、別の正当な裏取り元 code は指定外となった。これは用途の差であり v1 の契約違反ではない。変更前の単独試験でも同一出典 A/A と別出典 A/B は両方2行を返し、どちらも撤回を拒否した。
- 中2行は記事から着想した代理規則。反復を調査の契機にする条件と、個別の裏取りの有無を切り出した。haro がこれらだけで事実や許可を決めるという主張ではない。1組でも一致すればよい方式では、別の行の撤回・競合・未確認や全体の旧版を見逃した。
- E23 は同じ履歴を直接処理し、出典の全配列と失敗区分も期待通り。規則変更は裏取りあり・根拠なしの2件を要承認とし、撤回混入1件を拒否した。変更の適用は0件。既存 [E22 の30例](guards.md) も保存済みの全出力と一致した。業務の完結率や実運用での精度は未測定。

## Node-API と C ABI

[パッケージ](../Package.swift)の利用口は Swift ライブラリと CLI。今回の組込先は Swift で、JavaScript や C のネイティブ呼出しを必要とする利用先は確認できなかった。**両方とも見送り**。

- [Node-API](https://nodejs.org/api/n-api.html#implications-of-abi-stability)（N-API）の ABI 保証は外部ライブラリへ自動的に及ばない。[ArrayBuffer](https://nodejs.org/api/n-api.html#napi_get_arraybuffer_info) の寿命、書換え可能なバイト列の保持、アドオンの配布管理が増える。JS オブジェクト化した後では重複キーを検出できない。
- C ABI でバイト列だけ渡しても閉じた形式の検査は残る。構造体で渡せば配列の長さ・所有権・解放・失敗表現が新たな境界となる。[Swift のポインタと寿命の説明](https://www.swift.org/documentation/cxx-interop/safe-interop/)を設計参考とした。C++ 相互運用の資料であり、SenseLint の C ABI の安全性を保証するものではない。
- [既存計測器](../research/observation/Timed.swift)で同一内容の v1 要求と観測の2フレームを読み、復号・再符号化を伴う検査と、文脈・判定・再検査・行照合を分離した。1負荷110組の先頭10組を除外し、各100組の最近順位 p50 / p95 を µs で示す。全件 confirmed。起動・転送・JSON 生成は含めない。

| 行数 | 1フレームのバイト数 | 復号と形式検査 | 判定と照合 |
| ---: | ---: | ---: | ---: |
| 2 | 446 | 39.833 / 85.375 | 2.542 / 5.709 |
| 128 | 18000 | 2199.750 / 3748.375 | 106.958 / 334.917 |

これは Swift 内で v1 を使う際の費用で、追加したローカル判定や FFI の速度ではない。並行負荷のある共有 Mac での単回測定。共通の ABI 比較は Suisui 担当。実際に非 Swift の利用先が生じ、形式検査・上限・エラーを維持した同条件の比較で変換と配布の費用を上回る利点が出たら再検討する。

## 再現

Apple Swift 6.4.4、arm64 macOS、Python 3.13.5。専用領域 `v-e711cebe28ac4086`。Satechi の `Codex/Research/senselint-haro-e711cebe28ac4086/results/` に `learning.json`、`timing.jsonl`、`checks.json` を保存。以下は専用領域の `verify-tmp run` 内で実行し、`OUT` にはその `target` を使う。

```sh
OUT="$VERIFY_TMP/target"
for probe in Learning Timed; do
  swiftc -j 1 -swift-version 6 -whole-module-optimization -parse-as-library -O \
    -sdk "$(xcrun --sdk macosx --show-sdk-path)" -module-cache-path "$OUT/module-cache" \
    Sources/SenseLint/ProductWire.swift Sources/SenseLint/FactValidation.swift \
    Sources/SenseLint/FactValidationContract.swift "research/observation/$probe.swift" -o "$OUT/$probe"
done
"$OUT/Learning"
python3 - "$OUT/Timed" <<'PY'
import json, math, subprocess, sys
for n in (2, 128):
    row = dict(subject="m", relation="meeting_document", target="pdf",
               targetType="document", certainty="confirmed")
    data = dict(packRef="meetings/v1", subject="m", coverage="complete",
                facts=[dict(row, id=str(i), evidenceRef="e"+str(i)) for i in range(n)])
    frame = json.dumps(dict(schema="ontology/validate/v1", requestId="r",
        scopeRef="s", workId="w", revision="1", input=data), separators=(",", ":"))
    output = subprocess.run([sys.argv[1]], input=(frame+"\n")*220,
        text=True, timeout=30, check=True, capture_output=True)
    rows = [line.split() for line in output.stdout.splitlines()]
    assert not output.stderr and len(rows)==110
    assert all(r[:2]==["confirmed","confirmed"] for r in rows)
    def quantiles(i):
        times = sorted(int(r[i])/1000 for r in rows[10:])
        return [times[math.ceil(len(times)*p)-1] for p in (.50,.95)]
    print(json.dumps(dict(rows=n, bytesPerFrame=len(frame), samples=100,
        decodeUS=quantiles(2), checkUS=quantiles(3))))
PY
make ci
```
