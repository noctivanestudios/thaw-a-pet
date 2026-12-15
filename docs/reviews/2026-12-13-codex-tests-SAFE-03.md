# SAFE-03 independent test review, 2026-12-13

**Offline scoring and persistence passed. Full signoff remains open.** See [commands and results](../qa/2026-12-13-safe-03-05-offline.md). This updates the [December 10 review](2026-12-10-codex-tests-SAFE-03-SAFE-05.md) against the current tests in the SAFE-02 registry.

| Criterion | Verdict and evidence |
|---|---|
| AC1 | Pass. `Suspicion.spec` checks the 15 signals against literal weights and caps at 599/600 s, seven-day decay, tiers 20/50/100, independent category and session prerequisites, hard-only cases, invalid inputs and tuning refresh including retained prior values. |
| AC2 | Offline pass, engine coverage incomplete. Six 1,800 s lag profiles plus a stalled run each assert more than 8,000 samples, more than 10,000 reports, zero crossed tiers and only three old-client argument points. Stale, error, paused and trust comparisons and positive lag controls passed. The observations are simulated. |
| AC3 | Conditional. The fresh workload gives 12 forge + 10 return = 22, watch. A stored 30-point watch history at T−601, followed by the identical 11 refusals and 66 returns over 300 s, gives about 52 with default settings. Review is stored at T+60 exactly once with no hard case. The fresh stream alone cannot satisfy a review threshold of 50. See `docs/notes/ANTICHEAT-RBAC-166.md` lines 204–205. |
| AC4 | Review performed. Findings below still require engineering or engine evidence before closure. |

## Reproduced regressions and fixes

- **High impact, review omitted after decay.** On `25c3c3c7`, one 50-point hard signal, leave, step at T+1 persisted its count and case without the review entry. The test reported `expected true, got false`. `e1f6747c` retains the event-time peak independently of the current tier. Tests preserve restrict over a later review and distinguish a merge-only 46+4 crossing from the decayed watch tier.
- **High impact, review omitted after a lost acknowledgement.** With `e1f6747c`, two stale joins contributed 40 and 10 points. The second write committed at T+60 but returned failure. At T+120 the retry kept one count and no review entry, again `expected true, got false`. `644ea2e3` retains the committed peak at the session sequence. Rebase result four contains fresh crossings only. Result five recovers a matched sequence. Stale and unrelated sequences, mixed retries, and a discarded transform that would have reached 50 all have explicit controls.
- **Medium, incomplete size test.** The original synthetic record excluded persisted retry slots. Eight writer sessions with 50 log entries and 20 cases produced `expected 8619 bytes <= 8192: true, got 8619 bytes <= 8192: false`. With `6fe5bcb9` the repeated-reference fixture measured 6,812 bytes. Tests round-trip the input through the production reader, preserve raw cases, validate 12 reference groups through JSON and reject invalid dictionary substitutions. Changing all 50 log references to distinct 40-character values still measured **8,619 bytes**. Reproduce by measuring `#HttpService:JSONEncode(encoded)` for the distinct-reference control in `Suspicion.spec`. This exceeds the internal budget in section 11 of the design notes. It does not establish platform write failure. A general 8 KiB bound remains unverified.

## December 10 findings

| Finding | Disposition |
|---|---|
| S3-H1 | Fresh 22/watch is explicit and compared with the prior-history case above. `SuspicionEngine.spec` lines 426–514 separately exercise an added hard signal and a tuned threshold of 20. Run the prior-history case through the engine before treating it as AC3 evidence. |
| S3-H2, S3-M1 | Partial. [R259](../qa/release-259/README.md) recorded 6/6 engine cases and a 302.19 ms hitch. The five-minute walk and replay do not verify actual Ice and Catch producers across the full lag matrix. Compare live corrections, reach and scores on normal and delayed peers, including recovery after grace. Section 4.1's broad detector descriptions differ from its later implementation notes on scaled/drift corrections, bank excess and three seconds without reachable ground. |
| S3-H3 | Offline cases cover concurrent stale joins, distinct sessions and shared caps, pending reads during close, failed reads, throttling, unacknowledged writes and review-list retries. Both additional persistence failures above are now green. |
| S3-M2 | Prior engine case checked the audit, freeze and release. Offline tests verify refresh, failure retention and hard writes. Recheck actual disconnect and reconnect with the updated writer in a two-guest test. |
| S3-M3 | Interleaved simulated rate windows now prove isolation per player and remote. The engine helper resets rate buckets on individual dispatches. Peer ownership and three aggregated windows with continuous transport state remain unverified here. |
| S3-L1 | Hook scans now strip line comments. Lexical checks cannot establish callback delivery or indirect effects. The remaining producer and lifecycle checks above are still required. |
