# SAFE-07 | Integration checks

R256 reproduced two incidents for a single planted duplicate. bf5d5031 coalesced duplicate reports and R257 recorded one case with both copies contained. 607b2277 handles delayed lookup and b71ca0ad correlates overflow. Published three-account history and independent checks remain open.

Evidence in docs/qa/release-254 through release-258 and f0cacd0b. The integrated offline selection passed 295 tests with 5 skips. Both builds passed with zero warnings. This is a working record pending independent signoff.

Registry three-failure retry exercised. The reported 331-byte recovery regression came from an expanded transfer id. A compact persisted UUID now represents each recovery transfer, while the case-step key deduplicates retries. At 9b22a371 the six-hop evolved record in Recovery.spec passed through actual restitution with three parents and three revert keys under the 320-byte ceiling. Studio grant and settlement evidence pending.

R262 (docs/qa/release-262) exercised six origins via real grants, evolution, admin actions and seven journal commits on mock data. All 42 transitions passed. Maximum 307/320 bytes. No false positive. The published history view is pending.

## Independent regression review on 7ab91969 and follow-up fixes

A holder reacquiring the same UID after two later transactions was still eligible for reversal of the original trade. `8df1260e` now checks current history under both locks. The positive return records a single new hop and rejects replay. A restitution reversal is also refused. Test commit `60e2a960` adds these controls and checks unrelated pet queues progress while a prior ledger is unavailable.

The earlier duplicate fixture kept both holders online. Without the local scan, a single missed read could lose the second holder or the entire report. A mismatched ledger could identify an unrelated profile. A missing ancestry read also dropped a genuine divergence. `80dc9b6d` with test commit `95ce688a` passed all 12 PetReg cases, including wrong-ID preflight, immediate receiver protection, late holder coalescence, a single audit callback and bounded retry. A sustained outage leaves the unknown holder unresolved after six reads.

[Detailed findings and acceptance evidence](../qa/2026-12-13-safe-06-07-offline.md) separate the real registry callback from the simulated transport. No unresolved test finding in the offline scope. Published three-account admin history remains open under AC4.
