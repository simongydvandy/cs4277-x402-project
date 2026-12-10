# Appendix: Use of AI Tools

## Tools used

- **Claude** — interactive tutor and pair-modeler throughout the project: explaining  
the method, drafting the TLA+ specifications and configurations, and drafting the report.

## How it was used

- **Learning the method.** I started from no prior knowledge of TLA+ or model checking. I used
Claude to explain, from scratch, what TLA+ and TLC are, what states / actions / invariants
mean, and how the model checker explores the state space. I worked through a throwaway
bank-account model (`toy-tla/BankRace.tla`) first to see the whole loop on something trivial,
and I ran TLC on it myself before touching the real model.
- **Understanding x402.** I used Claude to distill how x402 works and which weaknesses are
documented, cross-referenced against the two papers cited in the report.
- **Building the models.** Claude drafted the TLA+ specifications and the configurations. I
required a line-by-line walkthrough of every file and can explain each construct
(`/\`, primed variables, `EXCEPT`, `\E`, `=>` and vacuous truth, `UNCHANGED`, the invariants,
and the `.cfg` directives). I applied the fixes (`X402Fixed`, `X402SettlementFixed`,
`X402UnifiedFixed`) myself in the IDE and ran TLC to produce every counterexample and every
clean re-verification.
- **The empirical demo.** Claude built the reference implementation (`impl/x402_demo.py`) that
reproduces the three counterexamples as live exploits against a broken server and shows a fixed
server blocking them. I had Claude walk me through it, ran it myself, checked its output against
the TLC traces, and can explain how each attack maps to a model.
- **Writing.** Claude produced a first draft of the report. I reviewed and revised it, and I can  
explain every claim and result it contains.

## Decisions I made (not the AI)

- **Scope.** Committing to replay + resource-unbinding as the core, then deciding to stretch into  
a verified fix for each weakness, a settlement-finality (revert-grant) model, a unified  
model, and finally a runnable empirical reproduction once the models were done.
- **The unified model.** I pushed for folding all three weaknesses and the blockchain layer into  
one specification under a single combined `Correct` invariant, because I was not satisfied that  
three separate models faithfully represented one protocol (see below). That came from my own  
concern, not an AI suggestion.

## Where the AI stumbled / what I had to work out

- **A spurious deadlock.** The first TLC run reported `Error: Deadlock reached` instead of the
invariant violation I wanted. A terminal state (every request `done`) legitimately has no next
step, which TLC flags as a deadlock by default. This had to be diagnosed and fixed by adding
`CHECK_DEADLOCK FALSE` to the configuration.
- **Pacing.** Early on the explanations were too dense and moved too fast; I had to stop and ask
for a slower, ground-up explanation before the concepts stuck.
- **The abstraction question I pushed on.** I questioned whether a model with no blockchain in it
is really "x402," and whether splitting the HTTP and chain layers into separate models made the
whole thing less trustworthy. Pushing on this is what led to building the unified model (§4),
which keeps both layers in one spec and verifies that the three fixes compose.
- **Replay vs. revert-grant — my instinct was right.** I asked early on whether replay and
revert-grant were "the same vulnerability." I was first given only half the answer (different
mechanisms, different fixes). When I pressed, we settled on the accurate picture: they are
distinct mechanisms but violate the *same* correctness property — payment–service correspondence
— which is now the framing in the report (§4). The AI had under-answered this at first; my
original question was the correct intuition.
- **A redundant artifact I caught.** An early suggestion to add a third configuration checking the
combined `Correct` invariant on the *single* model turned out to be redundant given the two
per-clause checks, and I caught that it added no new information. (The combined `Correct`
invariant *is* meaningful in the unified model, where it is the natural top-level property.)
