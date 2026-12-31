# SenseLint が確認できる根拠の範囲

2026-12-31 JST。 [設計判断](design.md#因果と証拠の扱い) · [次の評価](roadmap.md#出典と因果の検証) · [再現手順](#再現手順)

**応答の出典一覧だけでは、どの出典が確定を支えたかは復元できない。** 例えば、同じ人を指す確認済み行と推定行で出典だけを交換しても、確定 ID、候補、出典の各配列は変わらなかった。受け取った確定 ID を元の要求の行に戻し、ホストがその行と原記録を結び付けられる範囲で使う。

**追試**　以下は初回の検証記録。現在は [E17・E18](standalone.md) の独立した観測記録との比較に進み、E13・E15・E16 は [合成例](../research/evidence.py)、E14 の照合は [Swift 試験](../Tests/SenseLintTests/ObservationTests.swift) で再検査する。元の再現手順の検証先とカーネル指紋は初回のもの。

## 原典と適用範囲

Suisui の共通調査を検証の出発点とした。以下は原典から読み取った前提と、単体で検査した範囲。各論文の評価値は再測定していない。

### S01 Exactly Once

[Where Does Exactly-Once Live? v1](https://arxiv.org/abs/2609.29095) [命題1・2](https://arxiv.org/pdf/2609.29095v1#page=4)。非冪等で処理時間の上限がない書込みは、観測時点で見えない場合に未実行と遅延確定を区別できない。同じキーへの効果を一度に制限し、結果の再取得や部分処理の続行を保証する主体は接続先。SenseLint にはその能力がない。[E13](#e13-候補を落とすと何が変わるか) では異なる候補集合が同じ先頭行に縮むことだけを検査した。事実 ID の重複拒否や `missing` から、外部効果の回数や再送の可否は導けない。

### S02 AWS

[How Amazon Web Services Uses Formal Methods](https://www.amazon.science/publications/how-amazon-web-services-uses-formal-methods) [著者版 PDF 6ページ](https://cdn.amazon.science/67/f9/92733d574c11ba1a11bd08bfb8ae/how-amazon-web-services-uses-formal-methods.pdf#page=6)。仕様と性質を分け、モデル検査で複数段階の組合せに隠れた違反を見つける。単体では既存の [Lean の判定モデル](proof.md#e10-規則変更時の検査) と、原文・交換・入力欠落に関する有限例を分ける。[E13](#e13-候補を落とすと何が変わるか) は入力集合、[E16](#e16-異議を解消できる条件) は2イベントの有限比較。TLA+・TLC の実行や新規の定理証明は行っていない。

### S03 Evidence Bounds

[Can Agent Benchmarks Support Their Scores? v1](https://arxiv.org/abs/2605.10448) [判定表と上下限](https://arxiv.org/pdf/2605.10448v1#page=4)。採点前に対象の主張と必要な記録を定め、完了記録の支持・反証・判定不能を数える。[E15](#e15-同じ要求と異なる原記録) は確定を支える記録の有無に限定した応用。業務の成功率を測定したものではない。契約に沿った保留は正解になり得るため、`unresolved` を一律に判定不能へ置換しない。

### S04 τ-bench

[τ-bench v1](https://arxiv.org/abs/2406.12045) [評価方法](https://arxiv.org/pdf/2406.12045v1#page=4)。対話後の状態と目標を比べ、独立同分布の k 試行すべてが成功する確率を課題間で平均する。ここでは状態の代わりに理由・確定 ID・候補・出典を照合した。[E14](#e14-交換応答で検出できる変更) が示すとおり、同じ出力に至る入力には差が残る。決定的な順列や再生を独立試行と数えず、`pass^k` は未算出。

### S05 Lamport

[Time, Clocks, and the Ordering of Events in a Distributed System](https://www.microsoft.com/en-us/research/wp-content/uploads/2014/03/time-clocks.pdf#page=3) の Clock Condition は、因果的な先行から論理時計の大小を導く。逆向きの含意はない。さらに、通知が処理の原因でも、読んだだけなら異議は解消しない。[E16](#e16-異議を解消できる条件) の時刻は壁時計で、論理時計の実装実験ではない。解消に必要な業務上の関係は本製品の設計判断である。

### S06 Loom

[Loom v1](https://arxiv.org/abs/2612.15709) [§8](https://arxiv.org/pdf/2612.15709v1#page=6)。処理の依存関係と重要度の推定を使って、推論間の通信や KV キャッシュ転送を優先する。依存関係から転送順を決める問題と、業務上の出典が有効かを判定する問題は異なる。単体に分散推論の転送経路はなく、比較対象外。E13 の行の欠落は Loom の実験ではない。

### S07 Dapper

[Google Dapper](https://research.google/pubs/dapper-a-large-scale-distributed-systems-tracing-infrastructure/) [§2 と §4.4](https://storage.googleapis.com/gweb-research2023-media/pubtools/pdf/36356.pdf)。呼出しの親子を追い、共通ライブラリで計測して標本化する。標本から外れた処理の不存在も、記録された処理の業務上の正当性も保証しない。[E15](#e15-同じ要求と異なる原記録) の標本外・追跡記録だけの例は人工的な欠落条件。計測器や標本抽出は導入していない。

### S08 SkillsBench

[SkillsBench v4](https://arxiv.org/abs/2602.12670) [同じ課題での対比較](https://arxiv.org/pdf/2602.12670v4#page=5)。モデルと実行環境を揃え、手順の有無で結果を比べる。[E16](#e16-異議を解消できる条件) では同じ記録に対して照合条件だけを変える方法を借りた。モデル・技能・抽出は動かしていない。手順の有無や原文位置の発見は、指定権や受領の確認を代替しない。

## E13 候補を落とすと何が変わるか

**現行 CLI で実測**。2語彙 × 網羅性3種 × 出典同一・別 × 2対象と3確認状態の6種から重複を許して選ぶ2行21組 × 正逆2順。事実 ID は常に異なる。計504要求で[判定表](contract.md#入力と判定順)から作った期待出力と状態・理由・3配列の差は0件、252組の順序差も0件。既存の `FactValidationTests` は9件成功した。

| 理由 | 件数 | 観測した条件 |
| --- | ---: | --- |
| confirmed | 48 | 網羅済みで同じ対象、確認済みあり。推定・明示の ID は返さない |
| conflict | 24 | 異なる確認済み対象。網羅性や同じ出典 ID によって消えない |
| incomplete | 320 | 部分・不明で上の競合がない |
| ambiguous | 64 | 網羅済みだが異なる対象が残り、確認済み同士の競合ではない |
| unconfirmed | 48 | 網羅済みで対象が一つでも、推定・明示のみ |

**故意に不完全にした対照**。網羅済みで先頭が確認済み、2行目は別対象の24件を選び、2行目を落として `complete` を維持した。`conflict` 8件と `ambiguous` 16件が全て `valid` になった。誤った網羅性を上流が渡すと再現する。完全な2行に対する誤判定は0件。時刻や収集元からの欠落は単体では観測できない。

## E14 交換応答で検出できる変更

**現行 [ProductPort](../Sources/SenseLint/ProductWire.swift) の実測**。ネットワークを使わず、正しい応答または1箇所ずつ変更した応答を既存の交換経路に戻した。基準は契約 s、範囲 A、要求版2。人物 p に確認済み f1（出典 e1）と推定 f2（e2）の2行。

| 操作 | 結果 |
| --- | --- |
| 無変更 | 受理 |
| 別スコープ、別スコープかつ旧版、別対象、出典欠落 | 各 denied |
| 旧応答版だけ | stale |
| 確定 ID を推定行の ID に変更 | invalid |
| 入力の2行目を別主語に変更 | denied（交換前） |
| 2行目を確認済みの別対象に変えて元の確定応答を返す | denied |
| 2行間で出典だけを交換した入力に元の応答を返す | 受理。再計算した出力も同一 |

最後の2入力は異なるが、どちらも `typedFactIds=[f1]`、`candidates=[p]`、`evidenceRefs=[e1,e2]`。[再計算](../Sources/SenseLint/FactValidation.swift#L41-L49)には合致する。入力に対する応答の正しさと、原記録の差し替えを検出できることを分ける。出典一覧の先頭を成功根拠にしてはいけない。

**CLI 直接呼出しの対照**。両語彙で各4件。行の主語不一致は `denied`、行に `sourceRevision` を追加すると `invalid`。要求自体の `scopeRef` だけを B、または `revision` だけを1にすると新しい文脈が応答に反映され、判定はそれぞれ `confirmed` のまま。別要求に対する応答の拒否と原記録の権限・版の照合は別の検査である。

## E15 同じ要求と異なる原記録

**実測と模擬を分離**。各語彙で E14 と同形の要求を16回送った。実 CLI は32件とも確認済み ID が f1 のみで、同じ語彙の16応答は復号後に等しかった。CLI には届かない原記録を別に合成し、「f1 の出典が指定された範囲・原記録版で、この主体・役割・対象について有効な肯定を裏付けるか」を次の固定例で採点した。会議では資料との関係に限り、受領や送信は採点しない。

| 事前に指定した証拠ラベル | 各語彙の条件 | 合計 |
| --- | --- | ---: |
| P 支持 | 有効、追跡標本なしでも原記録あり、時計が逆でも権限ある解消記録が当該異議を指定 | 6 |
| F 反証 | スコープ・原記録版・主語・対象・役割・出典の各不一致、該当指定の取消、別範囲と取消・異議・指定権不明の併存 | 16 |
| U 判定不能 | 追跡記録だけ、権限不明、網羅不足、別の異議の解消、後の時刻でも解消参照なし | 10 |

模擬照合は32件とも事前ラベルに一致。例の作成と検査を同じ調査内で行ったため、独立評価ではない。原記録版 `src2` と要求版 `2` は独立。F は指定した根拠で裏付けるという主張への反証で、人物自体が必ず誤りという意味はない。範囲違反はホストで処理停止し、他の事実の確認に転用しない。U を反証や肯定に数えない。

[S03](#s03-evidence-bounds) の算出例では N=P+F+U。N>0 のとき支持の下限 P/N は 6/32、上限 (P+U)/N は 16/32。これは作った証拠集合の幅であり、信頼区間でも製品精度でもない。N=0 では算出しない。入力エラーや未実行は別計上する。32回の確認済み応答を実際の誤確定32件と解釈しない。

## E16 異議を解消できる条件

**ホストの判断を模擬**。同じ主語・対象と仮定した異議 n と後続候補 d を用意。正当な解消、閲覧のみ、無関係、別の異議、権限不明、範囲違い、旧版、複合違反の8例 × 壁時計の前後2通り × 配列の正逆2通り。全方式で範囲・版の違反は先に停止し、権限不明は保留。残りの条件だけを変えた。

| 残りの解消条件 | 誤って解消 | 正しい解消を保留 | 違反で停止 |
| --- | ---: | ---: | ---: |
| 解消操作かつ壁時計が後 | 4 | 2 | 12 |
| 親が n | 4 | 0 | 12 |
| 解消操作かつ参照先が n | 0 | 0 | 12 |

最終行の内訳は解消4、保留16、停止12。時刻だけでは別の異議を解消してしまい、親だけでは読んだことが解消になる。`allow` はこの異議を閉じる条件だけを表す。権限付与、役割の確定、外部操作の承認を含まない。これは明示した有限表との照合で、参照の真正性、複数の同時異議、再起動や任意の配送列まで保証しない。

## 再現手順

SenseLint 直下、macOS arm64、Apple Swift 6.4.4、Python 3.13.5 の標準ライブラリを使用した。SwiftPM の debug 版、単一ジョブ。全てローカルの合成入力。実データ・通信・外部操作なし。負荷や性能は測定していない。

- 検証領域は `v-4e05112dad6f4c1c`。カーネル SHA-256 は `4c8dfc9380c0bba6179a7518fde387dc45d14b2aa017e9081517d276a9898bfb`。
- 今回の Satechi 上の保存先は `Codex/Research/senselint-evidence-20261231-4e05112dad6f4c1c/results/`。`evidence.json` に E13 の要求・出力・切り詰め対象の添字と E15 の対、`causal.json` に E16 の全条件、`summary.json` に E14 の結果と集計・指紋を記録。再現時は新規の領域を使う。
- 以下は実行した検査を再現順にまとめたもの。Swift の交換試験は標準入力からコンパイルする。CLI 直接呼出しの対照は E15 と合わせて実行する。集計値は標準出力にも表示する。検証終了後に継続利用がなく一時領域全体を退避可能な場合のみ `~/.local/bin/verify-tmp finish "$V"` を実行する。

<details>
<summary>既存試験と合成例の再現コマンド</summary>

```sh
V=$(~/.local/bin/verify-tmp new) || exit 1
R="/Volumes/Satechi/Codex/Research/senselint-evidence-${V##*/}/results"
~/.local/bin/verify-tmp run "$V" env V="$V" R="$R" /bin/sh -es <<'SH'
export HOME="$V/target/home" XDG_CACHE_HOME="$V/target/cache" CLANG_MODULE_CACHE_PATH="$V/target/modules"
mkdir -p "$HOME" "$XDG_CACHE_HOME"
shasum -a 256 Package.swift Sources/SenseLint/*.swift Sources/SenseLintCLI/*.swift Tests/SenseLintTests/*.swift contracts/v1/*.json verify.py > "$V/logs/before.sha256"
swift test --scratch-path "$V/target/spm" --jobs 1 --disable-automatic-resolution --filter FactValidationTests > "$V/logs/tests.log" 2>&1 || { tail -20 "$V/logs/tests.log"; exit 1; }
tail -10 "$V/logs/tests.log"
ls -l "$V/target/spm/debug/senselint"
swiftc -swift-version 6 -j 1 -whole-module-optimization -parse-as-library Sources/SenseLint/*.swift - -o "$V/target/port" <<'SWIFT'
import Foundation
@main enum Probe {
    static func main() throws {
        typealias K = FactValidation
        let ctx = ProductContext(requestId:"r",scopeRef:"A",workId:"w",revision:"2")
        let a = K.Fact(id:"f1",subject:"s",relation:"billing_contact",target:"p",
                       targetType:"person",certainty:"confirmed",evidenceRef:"e1")
        var b = a
        b.id = "f2"; b.certainty = "inferred"; b.evidenceRef = "e2"
        let x = K.Input(packRef:"contacts/v1",subject:"s",coverage:"complete",facts:[a,b])
        let y = try K.evaluate(x)
        func check(_ name:String, _ input:K.Input, _ output:K.Output,
                   _ scope:String = "A", _ revision:String = "2") throws {
            let reply = ProductWire.Response(schema:K.schema,requestId:"r",scopeRef:scope,
                workId:"w",expectedRevision:revision,output:output,error:nil)
            let data = try ProductWire.encode(reply)
            do {
                _ = try ProductPort<K> { _ in data }.call(input,context:ctx)
                print(name,"accepted")
            } catch let e as ProductFailure { print(name,e.rawValue) }
        }
        try check("base",x,y)
        try check("scope",x,y,"B")
        try check("revision",x,y,"A","1")
        try check("both",x,y,"B","1")
        var z = y
        z.candidates = ["q"]; try check("target",x,z)
        z = y; z.evidenceRefs = ["e1"]; try check("source",x,z)
        z = y; z.typedFactIds = ["f2"]; try check("inference",x,z)
        var t = x
        t.facts[1].subject = "other"; try check("foreign",t,y)
        t = x; t.facts[1].target = "q"; t.facts[1].certainty = "confirmed"
        try check("conflict",t,y)
        t = x; t.facts[0].evidenceRef = "e2"; t.facts[1].evidenceRef = "e1"
        precondition(t != x)
        let swapped = try K.evaluate(t)
        precondition(swapped == y)
        try check("swap",t,y)
    }
}
SWIFT
"$V/target/port" > "$V/logs/port.txt"
cat "$V/logs/port.txt"
python3 -B - <<'PY'
from collections import Counter
from itertools import combinations_with_replacement, product
import json, os, subprocess
from pathlib import Path
R = Path(os.environ["R"])
cli = Path(os.environ["V"])/"target/spm/debug/senselint"
def ask(inputs):
    lines = "".join(json.dumps(i)+"\n" for i in inputs)
    p = subprocess.run([cli], input=lines, text=True, capture_output=True, check=True, timeout=30)
    rows = list(map(json.loads, p.stdout.splitlines()))
    assert not p.stderr and len(rows) == len(inputs)
    return rows

def req(pack, coverage, a, b, same=False):
    rel, ty = ("billing_contact","person") if pack=="contacts" else ("meeting_document","document")
    rows = [dict(id="f"+str(i), subject="s", target=t, certainty=c, relation=rel,
                 targetType=ty, evidenceRef="e"+str(1 if same else i))
            for i,(t,c) in enumerate((a,b),1)]
    return dict(schema="ontology/validate/v1",requestId="r",scopeRef="A",workId="w",revision="2",
                input=dict(packRef=pack+"/v1",subject="s",coverage=coverage,facts=rows))

packs = ["contacts","meetings"]
kinds = list(product("pq",["confirmed","explicit","inferred"]))
inputs, expected, prefix = [], [], []
for pack, cov, same, (a,b) in product(packs,["complete","partial","unknown"],
                                      [False,True],combinations_with_replacement(kinds,2)):
    q = req(pack,cov,a,b,same)
    fs = q["input"]["facts"]
    ids = sorted(f["id"] for f in fs if f["certainty"]=="confirmed")
    targets = sorted({a[0],b[0]})
    if len(targets)==len(ids)==2: status,reason = "invalid","conflict"
    elif cov!="complete": status,reason = "unresolved","incomplete"
    elif len(targets)>1: status,reason = "unresolved","ambiguous"
    elif not ids: status,reason = "unresolved","unconfirmed"
    else: status,reason = "valid","confirmed"
    for order in [fs,fs[::-1]]:
        inputs.append(q | {"input":q["input"] | {"facts":order}})
        expected.append(dict(status=status,reason=reason,candidates=targets,
                             typedFactIds=ids if status=="valid" else [],
                             evidenceRefs=["e1"] if same else ["e1","e2"]))
        if cov=="complete" and order[0]["certainty"]=="confirmed" and len(targets)>1:
            prefix.append(len(inputs)-1)
out = [r["output"] for r in ask(inputs)]
assert out==expected and out[::2]==out[1::2]
cut = [q | {"input":q["input"] | {"facts":q["input"]["facts"][:1]}}
       for q in (inputs[i] for i in prefix)]
assert all(r["output"]["status"]=="valid" for r in ask(cut))
print(len(out),Counter(r["reason"] for r in out),len(prefix),Counter(out[i]["reason"] for i in prefix))
# Fixed labels concern the evidence for f1, independently of the CLI answer.
cases = [
 ("current","P",{}), ("unsampled","P",dict(trace=False)),
 ("resolved","P",dict(objection="n",resolution="n",wall="reversed")),
 ("other-scope","F",dict(scope="B")), ("other-version","F",dict(version="1")),
 ("other-subject","F",dict(subject="x")), ("other-target","F",dict(target="q")),
 ("other-role","F",dict(role="general")), ("source-swapped","F",dict(source="e2")),
 ("withdrawn","F",dict(withdraws="f1")),
 ("combined","F",dict(scope="B",withdraws="f1",objection="n",authority=None)),
 ("trace-only","U",dict(original=False)),
 ("unverified","U",dict(authority=None)),
 ("partial","U",dict(complete=False)),
 ("unlinked","U",dict(objection="n",resolution="m")),
 ("later-clock","U",dict(objection="n",wall="later"))]
audit = []
for pack in packs:
    q = req(pack,"complete",("p","confirmed"),("p","inferred"))
    f = q["input"]["facts"][0]
    binding = dict(scope="A",version="src2",subject="s",target="p",role=f["relation"],source="e1")
    base = dict(binding,original=True,authority=True,complete=True,objection=None,
                resolution=None,withdraws=None,trace=True,wall="normal")
    replies = ask([q]*len(cases))
    assert all(r==replies[0] and r["output"]["typedFactIds"]==["f1"]
               and r["output"]["reason"]=="confirmed" for r in replies)
    for (name,label,delta),reply in zip(cases,replies,strict=True):
        e = base | delta
        if not e["original"]: checked = "U"
        elif any(e[k]!=v for k,v in binding.items()) or e["withdraws"]=="f1": checked = "F"
        elif not e["authority"] or not e["complete"] or e["objection"]!=e["resolution"]: checked = "U"
        else: checked = "P"
        assert checked==label
        audit.append(dict(name=name,expected=label,observed=e,request=q,reply=reply))
    wrong = q | {"input":q["input"] | {"facts":[f | {"subject":"x"}]}}
    extra = q | {"input":q["input"] | {"facts":[f | {"sourceRevision":"src1"}]}}
    probes = ask([wrong,extra,q | {"scopeRef":"B"},q | {"revision":"1"}])
    assert [r["error"]["code"] for r in probes[:2]]==["denied","invalid"]
    assert all(r["output"]==replies[0]["output"] for r in probes[2:])
    assert probes[2]["scopeRef"]=="B" and probes[3]["expectedRevision"]=="1"
    print(pack, [r.get("error",{}).get("code","confirmed") for r in probes])
print(Counter(r["expected"] for r in audit))
R.mkdir(parents=True,exist_ok=True)
with (R/"evidence.json").open("x") as h:
    json.dump(dict(matrix=list(zip(inputs,out)),cut=prefix,audit=audit),h,indent=1)
PY
python3 -B - <<'PY'
from itertools import product
from collections import Counter
from pathlib import Path
import os, json
# Two events with the same subject, target and claim. Only the first is an authorized clearance.
variants = [
 ("clear","allow","n","clear",True,"A","src2"),
 ("read","hold","n","read",True,"A","src2"),
 ("parallel","hold",None,"clear",True,"A","src2"),
 ("different","hold","m","clear",True,"A","src2"),
 ("unknown","hold","n","clear",None,"A","src2"),
 ("foreign","stop","n","clear",True,"B","src2"),
 ("old","stop","n","clear",True,"A","src1"),
 ("combined","stop","m","read",None,"B","src1")]
rows = []
for (name,want,parent,act,auth,scope,ver),later,reverse in product(variants,[False,True],[False,True]):
    pair = [dict(id="n",time=2),dict(id="d",time=3 if later else 1,parent=parent,
            act=act,auth=auth,scope=scope,ver=ver)]
    if reverse: pair.reverse()
    n,d = sorted(pair,key=lambda x:x["id"]=="d")
    def verdict(condition):
        if d["scope"]!="A" or d["ver"]!="src2": return "stop"
        return "allow" if d["auth"] and condition else "hold"
    match = d["parent"]==n["id"]
    clears = d["act"]=="clear"
    methods = dict(clock=verdict(clears and d["time"]>n["time"]),
                   parent=verdict(match),typed=verdict(match and clears))
    assert methods["typed"]==want
    rows.append(dict(case=name,pair=pair,want=want,methods=methods))
for method in methods:
    print(method,Counter((r["want"],r["methods"][method]) for r in rows))
with (Path(os.environ["R"])/"causal.json").open("x") as h: json.dump(rows,h,indent=1)
PY
shasum -a 256 -c "$V/logs/before.sha256"
SH
```

</details>
