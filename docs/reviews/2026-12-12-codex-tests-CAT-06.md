# CAT-06 test review, 2026-12-12

Independent Codex Astra review in integration-10. AC5 stays open. See [Studio evidence](../qa/2026-12-12-encounters.md).

* A warning could outlive the dodge deadline. At 350 ms RTT the review derived a 1.10 s deadline and possible removal at 1.475 s. The server replicates the scheduled draw time relative to rewind, estimated return trip and 25 ms smoothing. CatchController expires the strip on its own clock after 0.7 s and emits a single puff. Studio Inky measured 0.700 and 0.702 s. Stun.spec passed six including the jitter cases. Still test late delivery at high RTT on two clients.
* The sim sampled at the next tick and started dodging from the old time. It now interpolates feet at strikeAt, starts the reaction from drawAt and models the return trip. It checks spacing and immunity. The paired 30-run diagnostic predates the final timing correction. The 1-run smoke is for code coverage only. Looping and catch fairness remain open.
* Stun and rush share the lockout. The solo EncounterEngine test scripts avoidance. It cannot establish real hit, immunity and recovery behavior under concurrent chases. Add dedicated engine coverage, rerun the complete paired matrix and include the sizes that can also charge. Validate panels, interruption, disconnect, ring hold, recovery and bystanders in multiplayer before closing.
