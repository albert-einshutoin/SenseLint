# SenseLint の判定規則を別処理系で検証する

[設計判断](design.md#実装言語と判定方法) · [次の判定条件](roadmap.md#言語と集約方法の再評価) · [前回の実験](references.md#e5-判定と変換の実測) · [再現手順](#再現手順)

最新の採否は [E10〜E12](#e10-規則変更時の検査)、開発時のコマンドは[規則変更時の再現手順](#規則変更時の再現手順)を参照。E7〜E9 は競合を集合で判定した旧版（2026-12-30 JST、`suisui-proof-20261230-1349`）の記録。これらの実測から言語間の製品性能の順位は決まらない。

## E7 対象数と重複率

[前回の試作](../research/selection/)を変更せず、[今回の比較器](../research/proof/compare.py)から実行。既存の[適合例18件](../contracts/v1/cases.json)、E5 の追加271件、複合反例3件、測定用17件の計309件（異なる270入力）。期待値は適合例と、理由を事前指定して候補・出典・確定 ID を合成した入力から得た。Swift 現行・一巡、Rust 集合・一巡・整列の5判定と、ローカルで Swift の共通処理を通した2応答で各309件一致。Swift と Rust では3配列の全要素と順番を含む。Rust は専用の型付き投影からで、JSON 境界は対象外。

- 確定21、競合51、関係違い40、型違い38、網羅性不足46、欠落3、曖昧10、未確認4。呼出しエラーは invalid 56、denied 38、limit 2。
- 複合反例は、別対象・型違い・関係違い・網羅性不明で関係違い、最後の128件目で別の確認済み対象が出た部分観測で競合、同一 ID が続いた後に別主語が出た場合は denied。途中で確定や保留にすると後続の違反を失う。
- 負荷名の n は行数、t は対象数、e は出典数。重複率はそれぞれ 1−t/n、1−e/n とし、事実 ID は一意。128行では対象1・2・8・64・128種類と出典1・128種類の直積。対象の重複率は99.22%、98.44%、93.75%、50%、0%。同じ n で並びは seed 42 に固定した。全行確認済みで t=1 のみ確定する。t=1 と複数の比較には確定 ID の出力差もある。
- 残り4群は n128t128e128 に対し、ID 昇順、全行推定かつ網羅性部分、確認済み1件と別対象の推定、末尾の関係違いと網羅性不明をそれぞれ試す。速度測定は contacts/v1、正しさの試験は両パック。

**表は µs/要求、10周のバッチ平均の中央値。** [E5 と同じ測定条件](references.md#時間と資源)で10方式の先頭を毎周交代し、各入力3回予熱後に反復した。1・16・128行で判定は1,024・512・64回、応答は128・64・8回。判定は形式検査と整列を含む。右端だけがメモリ上の現行 `Product.respond` で、CLI、他プロセスとの交換、ホストの業務処理は含まない。

| 負荷 | Swift 現行 | Swift 一巡 | Rust 集合 | Rust 一巡 | Rust 整列 | Swift 応答 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| n1t1e1 | 0.714 | 0.394 | 0.232 | 0.184 | 0.122 | 27.056 |
| n16t1e4 | 3.411 | 3.068 | 1.281 | 1.427 | 1.240 | 134.163 |
| n16t16e16 | 3.869 | 4.219 | 1.606 | 2.131 | 1.205 | 134.967 |
| n128t1e1 | 25.753 | 23.650 | 8.861 | 9.799 | 8.278 | 932.656 |
| n128t1e128 | 33.928 | 36.005 | 11.370 | 14.014 | 9.557 | 949.682 |
| n128t2e1 | 17.232 | 16.669 | 7.305 | 8.576 | 7.120 | 920.820 |
| n128t2e128 | 25.740 | 28.628 | 10.008 | 12.591 | 8.475 | 926.768 |
| n128t8e1 | 17.455 | 17.821 | 7.305 | 8.222 | 7.820 | 918.424 |
| n128t8e128 | 26.341 | 28.608 | 9.656 | 12.885 | 9.338 | 931.266 |
| n128t64e1 | 22.287 | 22.075 | 8.885 | 10.920 | 8.050 | 920.771 |
| n128t64e128 | 29.890 | 32.669 | 11.305 | 15.351 | 9.622 | 926.781 |
| n128t128e1 | 26.389 | 27.522 | 9.678 | 12.344 | 7.948 | 929.372 |
| n128t128e128 | 35.313 | 39.058 | 12.605 | 16.951 | 9.610 | 937.628 |
| ordered | 34.698 | 38.084 | 12.376 | 17.023 | 5.173 | 938.294 |
| partial-inferred | 29.952 | 38.134 | 10.819 | 16.898 | 8.956 | 938.974 |
| mixed | 30.421 | 38.168 | 10.856 | 16.643 | 9.184 | 930.315 |
| wrong | 31.935 | 38.828 | 10.623 | 16.761 | 9.315 | 943.755 |

**判断**　Rust 整列の中央値は17群中16群で集合より小さい。128対象・128出典では集合 12.60（11.64〜13.81）、整列 9.61（9.03〜10.07）、同じ行を ID 順にすると整列 5.17（4.56〜6.08）。一方、8対象・1出典では集合 7.31（6.78〜7.95）、整列 7.82（7.56〜8.55）で幅が重なる。これは単一の合成順列と短い測定の結果。Rust の次の対照には整列を残し、一律の一巡化や対象数に応じた切替は見送る。Swift に同じ整列方式を適用した結果はまだない。

## E8 可搬な意味判定

### 比較した計算

[MoonBit](../research/proof/decision.mbt) と [Bend2](../research/proof/decision.bend) は、[同じ JS アダプター](../research/proof/portable.mjs)が整数化した入力をそれぞれ走査する。文字列を ID・対象・出典の別々の表で初出順に 0〜127 に写し、等値関係を保つ。主語の一致と確認状態はホストが真偽値に変換。関係と型は各3区分に符号化し、両試作がパックとの一致を検査する。各行を走査して事実 ID の重複、対象・出典の種類数、確認済みの数、最初の確認済み対象との不一致を記録する。先頭の確認だけで結論を出さない。

- MoonBit は 1,024 個の Int32 スロットに `put` で行を書き込み、判定ごとに384要素の表を新しく作る。グローバルな入力領域は同一インスタンスの並行利用には向かない。Bend2 は行のリストと128要素の配列3個を使う。添字が循環するため、前段の行数上限と密な番号付けを外せない。どちらも計測用の内部呼出しで、外部から未検証の添字を渡す API ではない。
- 返値は下位4ビットが優先順に denied、ID 重複による invalid、関係、型、競合、網羅性、欠落、曖昧、未確認、確定の1〜10。さらに対象数・出典数・確定事実 ID 数を各8ビットで返す。エラーなら3件数は0。**配列の要素・順番、原文からの復号、ホストの confirmed の正当性はこの返値では検証できない。**
- 309件から、上限超過2件と項目不正19件を前段で除いた288件を照合。別主語38件、ID 重複37件もこの288件に含めた。Bun の Bend2 と Wasm、Node の同じ Wasm が、理由・3件数の全てで期待値と一致。各7周で、入力を準備済みの経路と毎回準備する経路を両方検査した。前段で除いた21件を移植版の成功数に含めない。

### 原文で失う情報

[前回 E6](references.md#e6-変換で失われる不正) の6種類に、同名キーをエスケープで書いた certainty と、別対象を先に書いた target を追加。例は `"target":"other","target":"t000"`。8件とも現行 Swift が元の要求を invalid とし、Python の既定の辞書化で正規化すると8件とも確定した。別対象の痕跡が消える。

同じ短い ASCII 原文を2ホストから Wasm 内の `@json.parse` に渡した。単独の構文試験で、型付き判定とは接続していない。

| 原文 | Swift 現行 | MoonBit 既定 | MoonBit 重複拒否指定 |
| --- | --- | --- | --- |
| 重複8件 | 全件 invalid | 8件を解析 | 8件を拒否 |
| 正常1件 | 確定 | 解析 | 解析 |
| 未知のキー1件 | invalid | 解析 | 解析 |
| 壊れた JSON 1件 | 伝送 invalid | 拒否 | 拒否 |

**E8 時点の判断**　重複拒否指定は必要。未知項目の例から、これだけでは現行の閉じたレコード検査を代替できない。Bend2 の原文復号は未実装。v1 交換先としての保留は [E12](#e12-原文と全配列の照合) と[追加対照](#追加対照と配布条件)で見送りに更新した。

### 初期化と変換の費用

Bun 1.5.0 と Node 24.22.1 を各7回、毎回別プロセスで交互に起動した。Bun 内では Wasm と Bend2 の読込順も交代。**初期化は ms の中央値（最小〜最大）**。Wasm はファイル読込後のモジュール化・import 検査・インスタンス生成で、Bun 0.481（0.426〜0.738）、Node 0.561（0.521〜0.604）。Wasm は52,003バイト、外部 import は0件。Bend2 は Bun 上でコンパイラと試作を動的 import するまで54.837（49.860〜59.684）。プロセス起動は除外。Bend2 のソース読込・コンパイルを含むため配布済み Wasm の初期化と直接比較しない。

**下表は µs/要求、7周のバッチ平均の中央値。** 「判定」は整数化したデータから返値を作る時間。「入力込」は復号済みオブジェクトから文字列を整数化し、Wasm にスロット単位で書き込むか Bend2 のリストを作り直して判定する時間。別々に計測し、差を正確な変換単体時間とみなさない。方式の先頭を周ごとに交代。各32回予熱し、1・16・128行で各4,096・2,048・256回。全返値を配列へ書き、時間外に全要素を期待値と照合した。入力順は固定で JIT やキャッシュの影響が残る。

| 負荷 | Bun Wasm 判定 | 同入力込 | Bun Bend2 判定 | 同入力込 | Node Wasm 判定 | 同入力込 |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| n1t1e1 | 0.111 | 0.289 | 0.767 | 0.642 | 0.199 | 0.491 |
| n16t1e4 | 0.098 | 1.179 | 1.017 | 1.877 | 0.101 | 2.295 |
| n16t16e16 | 0.101 | 1.218 | 0.559 | 1.689 | 0.101 | 2.160 |
| n128t1e1 | 0.514 | 7.303 | 2.264 | 7.720 | 0.551 | 13.382 |
| n128t1e128 | 0.560 | 8.857 | 3.139 | 8.664 | 0.589 | 15.575 |
| n128t2e1 | 0.526 | 7.103 | 2.293 | 7.114 | 0.526 | 13.586 |
| n128t2e128 | 0.519 | 8.702 | 1.737 | 8.633 | 0.559 | 15.519 |
| n128t8e1 | 0.563 | 7.260 | 2.341 | 6.396 | 0.551 | 13.679 |
| n128t8e128 | 0.525 | 8.706 | 2.191 | 8.956 | 0.531 | 15.627 |
| n128t64e1 | 0.506 | 6.698 | 2.122 | 7.547 | 0.529 | 14.169 |
| n128t64e128 | 0.520 | 8.883 | 2.403 | 8.773 | 0.539 | 16.016 |
| n128t128e1 | 0.578 | 8.294 | 2.000 | 8.287 | 0.579 | 16.030 |
| n128t128e128 | 0.534 | 9.737 | 1.943 | 9.298 | 0.576 | 14.235 |
| ordered | 0.535 | 9.431 | 2.361 | 9.441 | 0.539 | 14.102 |
| partial-inferred | 0.512 | 9.718 | 2.421 | 9.276 | 0.560 | 14.235 |
| mixed | 0.506 | 9.346 | 2.340 | 9.001 | 0.577 | 13.979 |
| wrong | 0.551 | 9.727 | 2.079 | 9.212 | 0.541 | 14.298 |

128対象・128出典で、Bun の Wasm 判定は0.534（0.526〜0.600）、Bend2 判定は1.943（1.681〜3.306）。入力込はそれぞれ9.737（8.548〜11.507）、9.298（8.218〜13.572）で幅が重なる。Node の Wasm 入力込は14.235（13.517〜19.513）。ホストと転送方式の差を無視できない。1行の Bend2 で入力込の中央値が判定単独を下回るなど短時間の揺れもあった。入力込の僅差から優劣を決めず、次は一括転送、全返却配列、厳格な原文検査を含める。E7 の文字列・全配列を扱う判定との速度比は算出しない。

## E9 Lean による機械検査

[Decision.lean](../research/proof/Decision.lean) は Lean 4.37.1 の Init のみを使う。型付き入力の形式・長さ検査が済み、ID と対象の等値、主語・関係・型の違い、確認状態が正しく渡ると仮定した。[Swift の判定](../Sources/SenseLint/FactValidation.swift)での確認済み対象集合の大きさが2以上という条件を、モデルでは異なる対象を持つ確認済みの2行が存在するかで表した。型や関係の違いが先に見つかれば、競合よりもそちらを報告する。

| 機械検査した命題 | 結論 | `#print axioms` の結果 |
| --- | --- | --- |
| `multiple_perm`、`order_independent` | 任意の有限リストの並べ替えで対象の多重性と判定理由が不変。事実 ID の重複と別主語によるエラーも含む | propext、Quot.sound |
| `valid_requires` | 確定なら確認済み対象は競合せず網羅性は完全 | なし |
| `conflict_rejects` | 異なる対象の確認済み2行があれば網羅状態や他の違反にかかわらず確定しない | propext、Classical.choice、Quot.sound |
| `incomplete_rejects` | 完全でなければ確定しない | なし |
| `conflict_precedes_coverage` | 別主語、ID 重複、関係違い、型違いがなければ、競合は網羅性不足に優先する | propext |
| `mutant_exposed` | 確認済みがあれば確定する誤った関数は2対象を誤確定する。モデルは完全・不完全の両方で競合 | なし |

7命題を `lean -j1` で検査。証明の穴・自作公理はない。依存する標準公理を表に記した。さらに同じ定義の末尾へ `example : firstWins clash ≠ .valid := by decide` を標準入力で足すと、Lean はこの偽の命題を拒否した。元の証明ファイルは変更していない。

**有限照合を区別する。** 288件中3行以下の262件は、別の Python 変換で Lean のリストを作り、期待する理由との等式を `by decide` で全件検査した。一般の順序不変性などは上表の定理による。262件の照合から全入力での実装との同値性は導けない。文字列からの変換、モデルの2行探索と実装の集合・一巡集約との同値性、返却する ID と出典の保存、実行系、証拠の真正性、送信権限は証明対象外。

## 一次資料と測定範囲

- **L03**　[Lean 公式の検査方法](https://lean-lang.org/doc/reference/latest/ValidatingProofs/)と[今回の Lean 版に対応する List.Perm](https://github.com/leanprover/lean4/blob/6be762c4573d467cf3159beda61a8e74cc269a36/src/Init/Data/List/Perm.lean#L559-L565) を参照。`map` の後の重複の有無、`filter` 後の並べ替え、[any_eq](https://github.com/leanprover/lean4/blob/6be762c4573d467cf3159beda61a8e74cc269a36/src/Init/Data/List/Perm.lean#L648-L649) で分岐条件を保存した。
- **L04**　MoonBit [外部公開関数の指定](https://docs.moonbitlang.com/en/latest/language/attributes.html#export-name)、[FFI](https://docs.moonbitlang.com/en/latest/language/ffi.html) と [JSON パーサの実装例](https://github.com/moonbitlang/core/blob/b379dd9053726c2e88a721c7a0ca78d1f9711a5c/json/parse.mbt#L166-L184) を参照。実際は準備済みの core `1.0.0-rc3+59b6157b9` の `json/parse.mbt` で `reject_duplicate_keys` の分岐を確認した。前回の公開版とのバイト一致は仮定しない。
- **L08**　[Bend2 固定版のガイド](https://github.com/bendlang/bend/blob/6dda2093ab084e21529e1906b3d0e55b8b5ebe50/guide/GUIDE.md#L172-L196)、[JS との受渡し](https://github.com/bendlang/bend/blob/6dda2093ab084e21529e1906b3d0e55b8b5ebe50/guide/GUIDE.md#L412-L417)、[配列アクセスの実装](https://github.com/bendlang/bend/blob/6dda2093ab084e21529e1906b3d0e55b8b5ebe50/bend2/comp.ts#L217-L225) を確認。Bend 2.0.41 の Bun ローダーが生成する JS を実行した。通常の `--check-only` は通過。ネイティブ・GPU 実行は未実施。`--verdict` は末尾の追試で確認した。旧 Bend/HVM の測定値は使っていない。

## 再現手順

Apple M4、macOS 27.0 arm64、Apple Swift 6.4.4、rustc 1.96.0、Python 3.13.5。処理系の版は上記と集計の `versions`、`portable.runs[].versions` に記録。各測定は直列で、他製品の作業が並行し得る。専有環境での個別要求の p95、常駐メモリ、統合先での消費資源は未評価。

SenseLint 直下で実行する。環境変数 `T` は準備済みの読取専用ツール群の親ディレクトリ（`lean/bin`、core を bundle 済みの `moon`、`bun/bin`、`bend/bend2` を含む）。`RUSTC` は隔離した HOME でも使えるコンパイラ実体の絶対パス。Swift、Node、Python は PATH 上に置く。処理系は再取得しない。集計不要の試験では最後の `"$R"` を `--check` にすると、移植版各1周と Lean の照合まで行う。

```sh
set -e
: "${T:?prepared tools required}" "${RUSTC:?absolute rustc path required}"
V=$(~/.local/bin/verify-tmp new) || exit 1
R="/Volumes/Satechi/Codex/Research/senselint-proof-${V##*/}/results"
~/.local/bin/verify-tmp run "$V" env V="$V" R="$R" T="$T" RUSTC="$RUSTC" /bin/sh -ec '
export BEND_NO_TELEMETRY=1
export MOON_HOME="$T/moon" PATH="$T/lean/bin:$T/moon/bin:$T/bun/bin:$PATH"
export HOME="$V/target/home" XDG_CACHE_HOME="$V/target/cache"
export CLANG_MODULE_CACHE_PATH="$V/target/modules" BUN_INSTALL_CACHE_DIR="$V/target/cache/bun"
mkdir -p "$HOME" "$XDG_CACHE_HOME"
"$RUSTC" --edition=2021 -C opt-level=3 -C codegen-units=1 research/selection/probe.rs -o "$V/target/probe-rust"
swiftc -O -swift-version 6 -j 1 -whole-module-optimization -parse-as-library -module-cache-path "$V/target/modules" Sources/SenseLint/*.swift research/selection/Probe.swift -o "$V/target/probe-swift"
(cd research/proof && moon build --release --target wasm --target-dir "$V/target/moon" -j 1 --frozen)
bun --no-env-file --no-install "$T/bend/bend2/main.ts" research/proof/decision.bend --check-only
lean -j1 research/proof/Decision.lean
python3 -B -m research.proof.compare "$R"
'
```

実施時の検証領域は `v-682093fee1f14fca`。終了後、秘密や保管対象がなく継続利用が不要な場合だけ `~/.local/bin/verify-tmp finish "$V"` を実行する。[比較器](../research/proof/compare.py)は既存の結果ディレクトリを上書きしない。

```text
/Volumes/Satechi/Codex/Research/senselint-proof-20261230-682093fee1f14fca/results/proof.json
SHA-256 822d83c32d2c46bbe08ac33638c578a40c7d9ea06587342919085c8b727db226
```

集計の `swift_rust.samples` は1,700バッチ、`portable.runs` は14プロセスで計714バッチ。各バッチの回数・時間・返値または検算値、`boundary` に原文と Swift 応答、各周の `parsed` に Wasm の解析結果、`lean` に標準公理と棄却結果、`sha256` に実行対象・契約・試作の指紋を保存した。測定値・集計ファイルの指紋は回ごとに変わる。

## BendTT による追加検査

2026-12-30、Suisui 側で `research/proof/decision.bend`（SHA-256 先頭 `0ff7f7c374718911`）を再検査した。Bend 2.0.41 の[指定版](https://github.com/bendlang/bend/blob/6dda2093ab084e21529e1906b3d0e55b8b5ebe50/bend2/safe.ts#L1629-L1674)に合わせて、単体の証明に使った Lean 4.37.1 と別に Lean 4.34.0 で BendTT を構築。`BEND_NO_TELEMETRY=1` で更新確認を止め、`--verdict` が `ALL PROOFS CHECK` を返した。 元の試作には業務条件を述べる `law` 宣言がない。ここで確認したのは定義の検査であり、業務条件は Lean のモデルと実行試験で別途検査した。生成した JavaScript の正しさまでは証明していない。

再現する場合は製品ルートから、隔離した HOME と指定版の `lean`、`leanc`、Bun 1.5.0 を使い、`BEND_NO_TELEMETRY=1 bun --no-env-file --no-install "$T/bend/bend2/main.ts" research/proof/decision.bend --verdict` を実行する。記録は Satechi の `Codex/Research/suisui-proof-20261230-qkisiqvR/results/bendtt.txt`。

## E10 規則変更時の検査

2026-12-30 JST、`suisui-apply-20261230-1707`。**確定してよい場合を狭めても広げても検出できるようにする。** [本体](../Sources/SenseLint/FactValidation.swift)の変更は確認済み対象の競合検査だけ。空なら競合なし。1件以上なら先頭の確認済み対象と異なる確認済み対象が一つでもあるかを見る。先頭の値は比較にだけ使う。確認済みの行は、確定時に全 ID を返すため保持する。

- [Swift 回帰試験](../Tests/SenseLintTests/FactValidationTests.swift)で、関係違い・型違い・競合を重ね、3通りの優先結果 × 網羅性3種 × 3行の全6順列の54通りで状態・理由・全配列を固定。推定や明示だけでは確定 ID を増やさない。未確認の別対象は候補に残す。末尾128行目の違反、交換応答の3配列の順序改変、重複・エスケープ重複・未知キーも検査する。
- [再検査](../research/apply/rules.py)で適合例と合成例の計317件を release CLI に渡し、期待する応答全体と復号値を照合した。差0件。うち形式検査後の3行以下264件は [E9 の変換](../research/proof/compare.py)で Lean の理由と照合。10分岐がすべて現れ、`by decide` で全件一致した。件数は入力の重複を含む。
- [E9 の7命題](#e9-lean-による機械検査)に [4命題](../research/apply/Rules.lean) を追加。Lean 4.37.1 の `pivot_eq` はリストの任意の要素を基準にした比較と全対探索の同値性、`valid_exact` は確定の必要十分条件を示す。主語一致、事実 ID 重複なし、関係・型一致、確認済み同士の競合なし、網羅、非空、対象が複数でない、確認済みありの9条件。`granted_iff` と `granted_perm` は確定時に限り確認済み ID を返し、並べ替えても多重集合を保存することを示す。
- 11命題の `#print axioms` は依存なし、または `propext`、`Classical.choice`、`Quot.sound` の部分集合。検査器は命題名と依存先を照合する。出力行の欠落、逆順、未知の公理を入れた負例を各1件拒否。先頭を無条件に採用する関数が競合例を確定しないという偽命題も Lean が棄却した。
- **検出力の対照**　E11 と同じカーネルを標準入力で差し替え、`Probe.swift` の `raw` で317件を再生。網羅性判定を関係検査の直前に移すと78件、確認済みの抽出条件を `certainty != "explicit"` にすると21件が期待応答と異なった。どちらも本体に残さない。

一般の証明は形式検査後、ID の等しさを保つ整数化を仮定したモデルに限る。Swift の全入力での同値性、原文からの変換、ASCII 整列、出典の真正性や権限は未証明。有限照合を独立の精度評価には含めない。

## E11 Swift の集合と整列

[比較器](../research/apply/swift_compare.py)で同一の Swift 6.4.4、`-O -j 1 -whole-module-optimization`、同じ [Probe](../research/selection/Probe.swift) を使った。旧方式は競合も集合で判定。今回の方式は競合だけ基準行と比較。整列方式は今回の方式から残りの3集合を整列と隣接重複除去に置換した。比較器は置換箇所が一意でなければ停止する。本体には切替処理を置かない。

317件と測定用24群を合わせた341件で、3方式とも型付き判定とメモリ上の `Product.respond` の復号値が期待値と一致。E7 の17群に3群の再シャッフル各2種（種7・90）と出典256文字の128行を追加。各入力3回予熱、3方式 × 2経路の先頭を交代して6周、計864バッチ。1・16・128行の判定は各1,024・512・64反復、応答は各128・64・8反復。計測時は回数と返値から作る検算値も比較した。

**µs/要求、各バッチ平均の中央値**。応答は原文から返却バイト列まで。プロセス起動や他プロセスとの交換は含まない。

| 128行の例 | 経路 | 旧方式 | 今回 | 整列 |
| --- | --- | ---: | ---: | ---: |
| 1対象・1出典 | 判定 | 35.444 | 31.716 | 38.959 |
| 128対象・128出典 | 判定 | 51.536 | 46.778 | 53.559 |
| 同じ行を ID 順 | 判定 | 49.862 | 47.483 | 22.445 |
| 1対象・1出典 | 応答 | 1676.227 | 1621.690 | 1526.042 |
| 128対象・128出典 | 応答 | 1380.273 | 1667.448 | 1594.161 |

今回の中央値が旧方式より小さい群は判定16/24、応答6/24。整列方式より小さい群は判定19/24、応答18/24。最下行の応答の範囲は旧方式 1333.99〜1512.81、今回 1261.23〜2165.65。他作業の並行負荷があり、応答の高速化は示せない。採用の理由は競合検査だけの追加領域を定数に抑え、E10 の証明と対応させられる点。全体の保持量は引き続き最大 O(n)。整列済みの一例から全面整列や適応的な切替を選ばない。

## E12 原文と全配列の照合

[MoonBit 試作](../research/apply/arrays.mbt)に UTF-8 の原文を渡し、[入力と期待値](../research/apply/portable.py)・[ホスト側の読戻し](../research/apply/arrays.mjs)で、理由・状態・3配列の全要素と順序、失敗時はコードを照合した。比較対象は release CLI。E8 の整数化と件数だけの比較を越えて、対象・出典・確定 ID を実際に取り出す。

**修正前の反例**　最初の337件で順序5件、深さ1件が不一致。用いた core の `builtin/string.mbt` では `String::compare` が長さを先に比較し、`e10` が `e2` より後になる。ASCII 検査後の3配列に `String::lexical_compare` を指定した。`json/parse.mbt` の深さ指定は深い入力の処理方法を切り替えるため、17段で期待した `limit` が `invalid` となった。引用符とエスケープを追って解析前に深さ16までに制限した。これらは試作側の修正。

**修正後**　317件に文字列内の括弧、重複12件（エスケープ表記を含む）、外側・入力・事実の未知項目3件、欠落、型、壊れた JSON、深さ16・17・空の17段、未対応スキーマを追加。Wasm と Wasm GC をそれぞれ Node 24.22.1 と Bun 1.5.0 に載せ、各340/340件一致した。重複は辞書化の前に `reject_duplicate_keys=true` で拒否し、未知項目は必須フィールドの型と個数を照合する。

- import はいずれも0。独立2インスタンスに別入力を交互に渡し、同一インスタンスの再入、書込不足・超過、負数・1 MiB 超の長さ、壊れた UTF-8、古い返値・範囲外の読出し、失敗後の再利用を検査した。同一インスタンスへの並行呼出し、安全な消去や資源隔離全般は保証しない。
- 初期化はモジュール生成と最初のインスタンス生成1回のみ。1・16・128行と確定 ID 128個の4群、4回予熱後7周、1行は128反復、他は16反復。各回とも返値を読み、時間測定後に全件照合。転送は UTF-8 化と4バイトずつの書込、処理は復号・判定・結果の JSON 化、読戻しは1文字ずつの取得と JS での復号。表は128対象・128出典の µs/要求。各列は独立したバッチ平均の中央値。合計には最小〜最大も示す。

| ホストと形式 | 初期化 ms | 転送 | 処理 | 読戻し | 合計 |
| --- | ---: | ---: | ---: | ---: | ---: |
| Node Wasm | 0.80 | 64.534 | 347.557 | 34.140 | 444.185（411.906〜510.023） |
| Node Wasm GC | 1.75 | 63.911 | 207.232 | 27.797 | 300.664（272.836〜360.401） |
| Bun Wasm | 0.87 | 77.888 | 219.258 | 20.771 | 325.211（307.206〜343.435） |
| Bun Wasm GC | 1.82 | 63.583 | 204.969 | 23.089 | 295.333（282.742〜357.831） |

本体サイズは Wasm 73,387、Wasm GC 91,190 バイト（ホストを除く）。失敗コードだけでは通信と業務エラーを区別できず、文脈・版を含む応答や交換検査もない。E11 の応答時間と直接比較できない。両形式とも移植検査に限る。

## 追加対照と配布条件

- Rust 1.96.0 の [3方式](../research/selection/probe.rs) は E10 のうち315件の型付き出力が各方式で一致。[実験用の文字列変換](../research/selection/run.py)でカンマを区切りに使い、`ascii-1-0` と `ascii-1-1` は表現できないため除外した。原文検査を含む同等性は主張しない。
- [E8 の件数比較](#e8-可搬な意味判定)を296件の型付き入力と追加1件で再実行。Bend2 2.0.41（Bun）と従来の MoonBit/Wasm（両ホスト）が一致した。しかし `f000/t000/e000` と `new/new/new` の異なる ID・対象・出典が同じ整数 `1052698` を返す。現試作の出力仕様では差し替えを検出できない。[BendTT](#bendtt-による追加検査)も再実行し `ALL PROOFS CHECK` を得た。判定規則の証明は E10 で扱う。
- [Blood 0.0.26 の既存の配布試験](references.md#言語と配布の一次資料)の静的ライブラリに `otool -l` を実行し、`swift package dump-package` の macOS 14.0 と比較した。14.0 指定では全21個が `minos 15.0`、14.4 指定では全21個が14.4。いずれも下限を維持できない。対象は別製品の既存ビルドで、SenseLint の移植・旧 OS 実行・速度は未測定。C++ の追加も今回の配布条件では不要と判断した。

## 規則変更時の再現手順

[前回と同じ計測環境](#再現手順)。SenseLint 直下で `T` に準備済み処理系の親を指定する。Lean 4.37.1 と Python 3.13.5 を使用。適合試験用に jsonschema 4（実測は 4.26.0）を隔離後も参照できる Python 環境を使う。今回の SwiftPM は `--build-system native` に非推奨警告を出した。

```sh
V=$(~/.local/bin/verify-tmp new) || exit 1
~/.local/bin/verify-tmp run "$V" env V="$V" T="${T:?prepared tools required}" /bin/sh -ec '
export HOME="$V/target/home" XDG_CACHE_HOME="$V/target/cache"
export CLANG_MODULE_CACHE_PATH="$V/target/modules" PATH="$T/lean/bin:$PATH"
mkdir -p "$HOME" "$XDG_CACHE_HOME"
swift test --scratch-path "$V/target/spm" --build-system native --jobs 1 --disable-automatic-resolution
swift build -c release --scratch-path "$V/target/spm" --build-system native --jobs 1 --disable-automatic-resolution
CLI="$V/target/spm/release/senselint"
python3 -B script/products/contracts.py
python3 -B verify.py "$CLI"
"$CLI" < examples/request.jsonl
python3 -B -m research.apply.rules "$CLI"
'
```

今回の結果は単体10件、生成契約照合、release ビルド、適合18件と境界15件、例の `valid / confirmed`、E10 の11命題と有限照合がすべて成功。規則変更時の再検査はここまで。既に対応版の release CLI があれば、同じ隔離環境で最後の1行だけで E10 の CLI・Lean 照合を実行できる。検査対象の CLI を古いままにしない。

**任意の追試**　E11 と E12 は新規結果領域を使う。MoonBit は `moonc v1.0.0-rc3+59b6157b9` と用意済み core を使用する。

```sh
R="/Volumes/Satechi/Codex/Research/senselint-apply-${V##*/}/results"
~/.local/bin/verify-tmp run "$V" env V="$V" T="$T" R="$R" /bin/sh -ec '
export HOME="$V/target/home" XDG_CACHE_HOME="$V/target/cache"
export CLANG_MODULE_CACHE_PATH="$V/target/modules" BUN_INSTALL_CACHE_DIR="$V/target/cache/bun"
export BEND_NO_TELEMETRY=1 DO_NOT_TRACK=1 BUN_CONFIG_NO_INSTALL=1
export MOON_HOME="$T/moon" PATH="$T/lean/bin:$T/moon/bin:$T/bun/bin:$PATH"
mkdir -p "$R"
python3 -B -m research.apply.swift_compare
(cd research/apply && for backend in wasm wasm-gc; do
  moon build --target "$backend" -j 1 --release --frozen --target-dir "$V/target/moon"
done)
python3 -B -m research.apply.portable "$V/target/spm/release/senselint"
'
```

追加対照は E7 の Rust と E8 の旧 Wasm を[前回の手順](#再現手順)で用意し、[BendTT の検査](#bendtt-による追加検査)では `BENDTT` に準備済み実行ファイルを指定する。Rust は `rules.cases()` からカンマを含む行のある2件を除き、`ref.project` → `ref.invoke("rust", "check", ...)` → `ref.unpack` で各入力の期待値と3方式を照合。件数比較は `compare.eligible` で選んだ入力と上記の1行の反例を `compare.packed` で符号化し、`compare.portable` を1周実行した。旧 Wasm の `probe.wasm` と E12 の `arrays.wasm` は別のビルド先を使う。

**保存先**　検証領域 `v-6e9a4ff8c2d64767`、Satechi の `Codex/Research/senselint-apply-20261230-6e9a4ff8c2d64767/results/`。再現検査に必要なソースは [research/apply](../research/apply/) にある。集計は `rules.json`（Lean）、`mutants.json`（故意の破壊）、`swift.json`（E11）、`shortlex.json`（修正前の反例）、`arrays.json`（E12）、`controls.json`（追加対照）、`manifest.json`（指紋・配布条件）。保管物は JSON のみ。
