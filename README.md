# SenseLint

Check whether a host has supplied enough confirmed facts to identify one meeting document or billing contact.
SenseLint runs locally with Swift and Foundation. It needs no network, database, or other product.

**Ontology** · Swift 6 · macOS 14+ · [MIT](LICENSE)

The local development version is [0.1.0-dev](VERSION). The wire operation remains
`ontology/validate/v1`. No tag, signed binary or public release is implied.

v1 は会議資料と請求担当者の2種類を検査します。単体 Swift で使える[版付き語彙と出典の検査](docs/vocabulary.md)では、倉庫の検査報告など別の領域も扱えます。

[契約](docs/contract.md) · [設計書](docs/design.md) · [ロードマップ](docs/roadmap.md) · [参考資料](docs/references.md)

## 責任範囲

| Ontology · `ontology/validate/v1` | 分担 |
| --- | --- |
| やること | 事実の型、関係、確認状態、必須行と出典を照合します。現在の対象は会議資料と請求担当者です。 |
| やらないこと | 文書の探索、原文からの抽出、情報源への権限付与、次の行動の決定は行いません。 |

同じ資料IDでも必須行の出典が入れ替わっていれば、確認済みの事実として渡しません。

[入出力契約](docs/contract.md) · [設計と連携](docs/design.md) · [開発計画](docs/roadmap.md)

## Run the example

```sh
make release
.build/release/senselint < examples/request.jsonl
```

The CLI reads one UTF-8 JSON object per line and writes one reply per request, in order.
The [example](examples/request.jsonl) is the `confirmed` case in the [v1 fixtures](contracts/v1/cases.json).
It returns the following JSON (object key order may vary).

```json
{
  "schema": "ontology/validate/v1", "requestId": "confirmed", "scopeRef": "scope",
  "workId": "work", "expectedRevision": "v1",
  "output": {
    "status": "valid", "reason": "confirmed", "typedFactIds": ["f1"],
    "candidates": ["pdf1"], "evidenceRefs": ["src1"]
  }
}
```

## What v1 checks

Send `schema`, `requestId`, `scopeRef`, `workId`, `revision` and `input`. The input contains
`packRef`, `subject`, `coverage` and `facts`. Every fact supplies a unique `id`, the same
`subject`, a `relation`, a `target` ID, its `targetType`, `certainty` and a nonempty `evidenceRef`.

| Pack | Relation | Target type |
| --- | --- | --- |
| `meetings/v1` | `meeting_document` | `document` |
| `contacts/v1` | `billing_contact` | `person` |

Check `transportError` and `error` first. Match the operation, request, scope, work and revision before using an output.

| Status | Meaning |
| --- | --- |
| `invalid` | Wrong relation, wrong type or distinct confirmed targets. Known violations take priority over incomplete coverage. |
| `unresolved` | Coverage is `partial` or `unknown`, no facts exist, targets differ, or no fact is confirmed. An empty result cannot prove nonreceipt. |
| `valid` | Coverage is `complete`, all facts match the pack and one target, and at least one fact is `confirmed`. |

`explicit` and `inferred` facts count as candidates. Only confirmed IDs appear in `typedFactIds`, and only for `valid`.
`candidates` and `evidenceRefs` include all distinct input targets and sources. Arrays use ascending ASCII order.
With complete coverage, one confirmed contact plus an inferred **different** contact yields
`unresolved / ambiguous`. With partial coverage the same facts yield `unresolved / incomplete`.
The internal exchange checks the input before dispatch and recomputes every output field, including the reason.
A mismatched reply fails the call. See the [decision order and exchange checks](docs/contract.md).

The host must verify source authority, identity, versions, freshness, revocations and completeness before supplying facts.
IDs are case-sensitive. Resolve aliases under the source vocabulary's rules before assigning IDs.
See the [public registry comparison](docs/registry.md) for an example where changing evidence ID case must fail.
The validator does not fetch evidence, infer a missing cancellation, confirm receipt, authorize a send or execute actions.

## Limits and failures

- At most 128 facts and 128 entries per output array. IDs use 1–256 printable non-space ASCII characters.
- Each message is at most 1 MiB excluding the line feed, with depth at most 16. No truncation.
- A foreign subject gives `error.code=denied`. Duplicate fact IDs, unknown packs or malformed fields give `invalid` when the request can be identified. Excess facts give `limit`.
- A decoded unsupported operation gives `unsupported`. An unidentifiable or oversized frame gives `transportError` (`invalid` or `limit`) without IDs. Processing resumes on the next line.

## Embed in Swift

Add `.package(path: "../SenseLint")` to the dependencies of a sibling Swift package and
`.product(name: "SenseLint", package: "SenseLint")` to the consuming target.

```swift
import Foundation
import SenseLint

func respond(to request: Data) -> Data {
    SenseLint.Product.respond(request)
}
```

The API takes **one** JSON request without a line delimiter. The [v1 schema](contracts/v1/schema.json)
defines the wire format. Identified replies always use `ontology/validate/v1`.

## Check the original observation before using a confirmation

Keep an independent, authorized snapshot of all observed rows **before** preparing a request.
Serialize that snapshot as a second v1 request with the same request, work, scope and revision.
Use the Swift helper after receiving the reply. The snapshot stays local.

```swift
func confirmedSources(request: Data, response: Data, snapshot: Data) throws -> [String] {
    try SenseLint.Product.confirmedFacts(request: request, response: response,
                                        observation: snapshot).map(\.evidenceRef)
}
```

The helper returns confirmed rows as `(id, target, evidenceRef)` in fact ID order. Two rows may
share a source. It checks the full reply and all original rows by ID, including inferred ones.
No rows means no confirmation. On error discard the result and resolve the mismatch at the host.
Do not fall back to the unchecked reply. Reusing the outgoing request as the snapshot cannot
detect an omitted row. The host still establishes source versions, authority, completeness and
unresolved objections. See the [counterexamples and comparison](docs/standalone.md).

## Check authority, withdrawals and objections

For decisions that depend on current authority, require an independent host review for every
observed row. Keep the host's current source revision separate from the request revision.

```swift
func reviewedSources(request: Data, response: Data, snapshot: Data,
                     review: SenseLintReview, currentSourceRevision: String) throws -> [String] {
    try SenseLint.Product.reviewedFacts(request: request, response: response, observation: snapshot,
                                       review: review, currentSourceRevision: currentSourceRevision)
        .map(\.evidenceRef)
}
```

The host constructs `SenseLintReview(scopeRef:workId:sourceRevision:complete:entries:)` locally.
Each entry binds a fact ID, subject, relation, target and evidence ID to the host's assessment
(`verified`, `unknown`, `forbidden` or `withdrawn`), objection IDs and the IDs explicitly cleared
by an authorized source. Never accept these assertions from an exchange adapter. If the review
is missing or fails, stop and reobserve. Do not retry through the original helper. Both the CLI
and the existing Swift methods retain their v1 behavior. See the [replay and limits](docs/authority.md).

## Reconcile observations after a disconnect

For work spanning devices, pin the required device IDs independently of incoming reports.
Issue a fresh round ID after reconnecting and obtain the current source revision from the
authority. Each witness supplies a device ID, round, local review and original row bindings.

```swift
func reconcile(request: Data, response: Data, observation: Data, revision: String,
               roster: [String], round: String, reports: [SenseLintReview.Witness]) throws -> [String] {
    try SenseLint.Product.reconciledFacts(request: request, response: response, observation: observation,
        currentSourceRevision: revision, requiredDevices: roster, round: round, witnesses: reports)
        .map(\.id)
}
```

Use `.table`, `.ocr` or `.unknown` for unverified evidence. Only use `.verifiedOriginal` after the
host has independently matched the original row, column, role, target and source. Missing
devices, stale rounds or conflicting evidence must stop confirmation. Never shrink the roster
or retry through the single-review helper on failure. See [reconnection tests](docs/reconnect.md).

## Check the evidence required by a stage

Before reading incoming reports, pin the expected request, scope, work, revision, vocabulary,
subject and each required fact ID with its source ID. Use a target ID for a specific claim or
`nil` to look up one unique target. For the meeting example above, the host could require
`f1` from `src1` in this way.

```swift
func meetingSources(request: Data, response: Data, observation: Data, revision: String,
                    roster: [String], round: String, reports: [SenseLintReview.Witness]) throws -> [String] {
    let required = SenseLintReview.StageRequirement(
        requestId: "confirmed", scopeRef: "scope", workId: "work", revision: "v1",
        packRef: "meetings/v1", subject: "m1", target: nil, rows: [("f1", "src1")])
    return try SenseLint.Product.stageFacts(request: request, response: response, observation: observation,
        currentSourceRevision: revision, requiredDevices: roster, round: round, witnesses: reports,
        requirement: required).map(\.evidenceRef)
}
```

Provide 1–128 unique fact IDs. All rows undergo reconciliation before the helper returns only
the required confirmations. On an empty result or error, stop. A workflow label or a match on
one branch cannot replace missing evidence. See the [stage checks](docs/guards.md).

## Check a versioned vocabulary locally

The Swift library can check additional domains without extending the v1 CLI. Pin a
[vocabulary](examples/vocabulary.json), the [host snapshot](examples/inspection.json)
and an independent review. Keep model output in `basis: "ai"` even when it cites a real
source. A model must never supply the vocabulary, provenance, authority or clock.

```swift
func inspectLot(snapshot: Data, vocabulary: Data) throws -> Data {
    let review = SenseLintReview(scopeRef: "s", workId: "w", sourceRevision: "ledger",
        complete: true, entries: [
            ("a", "lot1", "inspection", "x", "A", .verified, [], []),
            ("b", "lot1", "inspection", "x", "B", .verified, [], []),
            ("c", "lot1", "inspection", "x", "C", .verified, [], [])
        ])
    return try SenseLint.Product.assess(snapshot: snapshot, vocabulary: vocabulary,
        review: review, requestId: "r", scopeRef: "s", workId: "w", revision: "req",
        subject: "lot1", currentSourceRevision: "ledger", at: "2026-12-01T00:00:00Z")
}
```

Only `a` and `b` qualify. The copied claim `c` stays a hypothesis. Consume only
`typedFactIds` on a valid result and discard errors. Use `Product.vocabularyChanges(from:to:)`
to compare rules before reobserving. See [limits, failures and comparison](docs/vocabulary.md).

## Development

Use Python 3.10+ with [development dependencies](requirements-dev.txt) for CLI conformance.
The Swift tests and the runtime have no external dependencies.

```sh
python3 -m venv .venv
. .venv/bin/activate
python3 -m pip install -r requirements-dev.txt
make ci
python3 bench.py .build/release/senselint
```

The [local CI reference](AGENTS.md) lists the checks, scratch directory and optional research tools.
With `VERIFY_TMP` set, the default build path is `$VERIFY_TMP/target/spm` instead of `.build`.
The public CLI, tests and archive require no sibling repository.
Both `verify.py` and `bench.py` use [the same pipe checks](script/stream.py).
Each exchange must finish within five seconds including the request write and the terminating LF.
The reply limit is 1 MiB before the LF. Duplicate keys at any nesting level fail the check.
The benchmark validates the first fixture on every reply. Its CSV fields are operation group,
first response and p50/p95/p99 in nanoseconds, requests per second and peak child RSS in bytes on macOS.
After an intentional schema change, run `python3 -B script/products/contracts.py --write`
and review the generated Swift changes alongside the fixtures. Breaking changes require a new version.

## Local distribution

`make dist` runs full checks and writes a macOS archive for the build machine's architecture
and a SHA-256 file to `dist/`. It refuses to replace an existing file. Check the checksum in that
directory with `shasum -a 256 -c <archive>.sha256`. Extract and run `bin/senselint` with
`examples/request.jsonl` as standard input. This is a local preview. Signing, notarization,
publication and testing on the minimum OS are separate steps.

## Origin

Extracted from the Suisui working tree on 2026-12-29 (base `1f0d6f8c`, including local changes).
This package contains one v1 operation. The design notes and roadmap describe additional goals.
