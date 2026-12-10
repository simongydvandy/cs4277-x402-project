# Appendix: Use of AI Tools

## Tools used

I used **Claude** as an interactive tutor and pair-modeler throughout the project.

## How it was used

- **Learning the method.** I started from no prior knowledge of TLA+ or model checking. I used
Claude to explain, from scratch, what TLA+ and TLC are, what states / actions / invariants
mean, and how the model checker explores the state space. I worked through a throwaway
bank-account model (`toy-tla/BankRace.tla`) first to see the whole loop on something trivial,
and I ran TLC on it myself before touching the real model.
- **Understanding x402.** I used Claude to distill how x402 works and which weaknesses are
documented, cross-referenced against the two papers cited in the report.
- **Building the model.** Claude drafted the TLA+ specification and the configurations. I
required a line-by-line walkthrough of every file and can explain each construct
(`/\`, primed variables, `EXCEPT`, `\E`, `UNCHANGED`, the invariants, and the `.cfg`
directives). I ran TLC myself to produce both counterexamples.
- **Writing.** Claude produced a first draft of this report. I reviewed and revised it.

## Decisions I made (not the AI)

- Scoping: committing to replay + resource-unbinding as the core, and treating the on-chain  
exploit, a fix, and settlement-finality as stretch goals.
- Choosing to model both weaknesses in a single unified specification rather than two separate  
ones, after weighing the trade-off.

## Where the AI stumbled / what had to be worked out

- **A spurious deadlock.** The first TLC run reported `Error: Deadlock reached` instead of the
invariant violation we wanted. A terminal state (every request `done`) legitimately has no
next step, which TLC flags as a deadlock by default. This had to be diagnosed and fixed by
adding `CHECK_DEADLOCK FALSE` to the configuration.
- **Pacing.** Early on the explanations were too dense and moved too fast; I had to stop and ask
for a slower, ground-up explanation before the concepts stuck.
- **A modeling-abstraction question I had to push on.** I questioned whether a model with no
blockchain in it is really "x402." Working through that clarified the key scoping point now in
the report (§2): replay and resource-unbinding live in the server's authorization logic and are
faithfully modeled without simulating settlement, whereas settlement-finality is the one
weakness that would require an explicit chain actor.
- **Redundant artifacts.** An initial suggestion to add a third configuration checking the
combined `Correct` invariant turned out to be redundant given the two per-clause checks; I
caught that it would add no new information.
