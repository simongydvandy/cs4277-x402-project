# Verifying, Breaking, and Repairing the x402 Agentic-Payment Protocol in TLA+

**Yiding (Simon) Gou** · CS-4277 Cyber Security · Fall 2026 · Course Project

---

## Abstract

x402 is an open protocol that lets autonomous AI agents pay for web resources automatically: an HTTP `402 Payment Required` is answered with a signed, on-chain payment authorization. This project builds small, faithful, machine-checked TLA+ models of x402's authorization logic and uses the TLC model checker to exhaustively demonstrate **three known, published weaknesses** of the protocol — payment **replay**, **resource-unbinding**, and **settlement-finality (revert-grant)** — each as a concrete counterexample trace. For each weakness it then models a corrected server and re-verifies that the fix holds, completing a *verify → break → fix → re-verify* loop. It also builds a **unified model** that places the HTTP server flow and the on-chain payment lifecycle in one specification under a single combined correctness invariant; checking the composed fix there proves the three fixes do not conflict, and lets the model reach cross-layer interleavings the separate models cannot. Finally, a small dependency-free **reference implementation** reproduces all three counterexamples as live exploits — succeeding against a broken server and blocked by the fixed one — connecting the formal results to running code. The project is a direct instance of the course theme that a cryptographically valid payment can be perfectly verified yet still insecure — **verified ≠ secure** — and of its complement: that the repaired protocol can be exhaustively re-verified as correct.

## 1. Motivation

Agentic payments let an AI agent hold spending authority and pay for services on its own. The rails are standardizing quickly: x402 is embedded in Google Cloud, Cloudflare, and Stripe and has processed over 130 million transactions ([Free-Riding the Agentic Web, 2026](https://arxiv.org/abs/2605.30998)). As agents gain the ability to spend, the security of the payment layer becomes a first-order concern: an agent that can be induced to pay twice, to pay for the wrong thing, or to receive a resource for a payment that never settles is a direct financial liability.

The core difficulty is structural. x402 bridges a **synchronous** HTTP request to **asynchronous, only-probabilistically-final** blockchain settlement, and it carries payment as a **signed bearer credential** — a voucher that, by itself, authorizes a transfer. This design produces a class of authorization bugs that are independent of the AI agent's reasoning: even a perfectly obedient, injection-proof agent still faces them, because the bugs live in how the *server* handles the voucher and when it trusts the chain, not in how the agent decides to pay.

These are **ordering, logic, and timing** bugs. A conventional test exercises some interleavings and some inputs, but the dangerous behavior often appears only in a specific ordering, a specific mismatched input, or a specific race against on-chain finality that a sampling test is unlikely to hit. This is precisely the situation where **model checking** earns its place: rather than sampling, it exhaustively explores every reachable state and reports the exact sequence that breaks a stated property. The result is a proof that the weakness is reachable — not a lucky test — and, for a repaired model, a proof that no reachable sequence breaks the property at all.

## 2. Threat Model

**Assets.** The payer's funds, and the integrity of the exchange: a resource is delivered only to a payer who paid for *that* resource, only once per payment, and only against a payment that actually, finally settles.

**Attacker.** Not a prompt-injection author. The adversary is one of the ordinary parties in an x402 exchange: a malicious or cut-rate paid API (the server itself), a co-located observer that can see the payment header, or simply a client that retries. The attacker **cannot** forge signatures or rewrite finalized chain history. The attacker **can** replay a valid authorization, issue concurrent requests, choose which resource to request, and cause a *pending* (not-yet-final) payment to revert — via a chain reorg or a transaction replacement.

**Trust boundaries.** The agent and its wallet are honest and obey the user. The untrusted surface this project examines is the server's decision logic — *what* it checks before granting and *when* it trusts a payment as final.

**Scope and modeling abstraction.** This project models the server-side authorization logic, the binding properties of the voucher, and the on-chain payment lifecycle (`none → pending → confirmed | reverted`). It does **not** model the cryptographic signature scheme (EIP-3009 / Permit2) — vouchers are abstract, unforgeable tokens — and it checks **bounded, finite** instances. The single-weakness models are each faithful *projections* of the full system: replay and resource-unbinding are modeled without the chain layer (they do not depend on settlement mechanics), while settlement-finality is modeled with an explicit chain actor. The unified model combines both layers, which is what lets it reach cross-layer interleavings and verify that the fixes compose.

## 3. Related Work

**x402 security analyses.** Two systematic studies motivate this project. [Five Attacks on x402 (2026)](https://arxiv.org/abs/2605.11781) identifies and reproduces, on local chains and the Base Sepolia testnet, five weaknesses: **revert-grant**, settlement preemption, **replay**, **resource-unbound payments**, and cache leakage; it defines security invariants including replay resistance and **payment–service correspondence** (deliveries must match final settlements). [Free-Riding the Agentic Web (2026)](https://arxiv.org/abs/2605.30998) formalizes five invariants and finds cross-resource substitution, duplicate-settlement races, and allowance overdraft against official SDKs. Vendor disclosures corroborate these: an October 2026 review of the x402 codebase reported 25 vulnerabilities, three critical, including a default client with no spending limit ([Cloud Security Alliance, Oct 2026](https://labs.cloudsecurityalliance.org/research/csa-research-note-x402-agent-payment-sdk-flaws-20261025-csa/)).

**Agentic-payment protocol design and formal methods.** On the protocol-design side, work on Google's Agent Payments Protocol (AP2) — notably the "Whisper" / binding-defense line — makes the point that a signature binds the *transaction* but not the *decision* that produced it, and uses a TLA+/TLC model to check the proposed fix. This project applies the same formal tooling to x402 rather than AP2.

**Formal background.** Model checking exhaustively explores a system's reachable states to decide whether a stated safety invariant can be violated. TLA+ is a specification language for describing a system as a state machine and its properties; TLC is its explicit-state model checker. The broader theme — that a system can be formally *verified* against a specification and still be *insecure* with respect to properties outside it — is the "verified ≠ secure" lesson that frames this project.

**Positioning.** The weaknesses modeled here are already known and reproduced in the literature. The contribution is not a new attack, but a compact, self-contained formal artifact that (i) re-derives three known weaknesses as exhaustively-checked counterexamples from stated correctness invariants, (ii) verifies a fix for each, (iii) unifies them in one model that proves the fixes compose and exposes a single correspondence invariant linking replay and revert-grant, and (iv) reproduces each counterexample as a live exploit in a runnable reference implementation.

## 4. Approach: The Models

The project is a set of small TLA+ specifications: three single-weakness models (each with a corrected counterpart) and one unified model (likewise).

| Weakness | Broken model | Fixed model | Invariant |
|---|---|---|---|
| Replay | `X402.tla` + `X402_Replay.cfg` | `X402Fixed.tla` | `NoDoubleGrant == grants <= 1` |
| Resource-unbinding | `X402.tla` + `X402_Binding.cfg` | `X402Fixed.tla` | `PaidForOnly == badGrant = FALSE` |
| Revert-grant | `X402Settlement.tla` | `X402SettlementFixed.tla` | `PaidForDelivery == granted => payment # "reverted"` |
| **Integrated** | `X402Unified.tla` | `X402UnifiedFixed.tla` | `Correct` (all three) |

**Replay and resource-unbinding (`X402.tla`).** The server handles each request in two steps: `CheckVoucher(r)` verifies the voucher is unused (`used = FALSE`), then `Grant(r, res)` delivers a resource. The broken `Grant` omits two checks: it does **not** re-check `used` at grant time, and it does **not** require `res = VoucherFor`. The first makes replay possible (two requests both pass the check while `used` is still `FALSE`, then both grant); the second makes resource-unbinding possible (a voucher for `resA` grants `resB`). Because TLC halts at the shortest violation, each weakness is checked in its own configuration so each produces a clean, isolated counterexample.

**Revert-grant (`X402Settlement.tla`).** This model adds the on-chain payment lifecycle as an actor: `Submit` (`none → pending`), `Confirm` (`pending → confirmed`), `Revert` (`pending → reverted`). The broken server grants once it merely *sees* the payment (`pending` or `confirmed`), without waiting for finality. The invariant `PaidForDelivery == granted => (payment # "reverted")` states "if the resource was granted, the payment is not reverted"; the attacker grants on a pending payment that then reverts.

**The fixes.** Each fix restores the missing check as a guard on `Grant`. Replay: add `used = FALSE` — because a TLA+ action is *atomic*, the re-check and the subsequent `used' = TRUE` occur in one indivisible step, so once one request grants, the other is disabled. Resource-unbinding: add `res = VoucherFor`. Revert-grant: add `payment = "confirmed"` — a confirmed payment can never revert. Re-running TLC on each fixed model reports no violation.

**The unified model (`X402Unified.tla`).** This places *both* layers in one specification: the chain lifecycle (`payment`) and the server flow (`rc`, `used`, `grants`, `badResource`). The broken `Grant` is gated on both layers — the HTTP check must be done *and* the payment must be seen on-chain (`payment ∈ {"pending", "confirmed"}`) — and still omits all three fixes. The correctness condition is the conjunction of all three properties:

```
NoDoubleGrant     == grants <= 1
PaidForOnly       == badResource = FALSE
NoGrantOnReverted == (grants >= 1) => (payment # "reverted")
Correct           == NoDoubleGrant /\ PaidForOnly /\ NoGrantOnReverted
```

Two of these — `NoDoubleGrant` and `NoGrantOnReverted` — are two faces of **payment–service correspondence**: replay is *many deliveries, one settlement*; revert-grant is *one delivery, zero final settlement*. The unified fix carries all three guards at once (`used = FALSE` ∧ `res = VoucherFor` ∧ `payment = "confirmed"`). Verifying it answers a question the separate models cannot: whether the three fixes **compose** — whether a single server with all of them satisfies the whole correctness property, including interleavings where the HTTP and chain layers interact.

## 5. Evaluation

All claims are machine-checked with TLC 2.19 on a bounded instance (`Requests = {r1, r2}`, `Resources = {resA, resB}`, `VoucherFor = resA`). Each run completes in well under a second.

| Model + config | Invariant | Result | Trace / search |
|---|---|---|---|
| `X402` + `X402_Replay` | `NoDoubleGrant` | **violated** | 5-state trace, `grants = 2`; 13 states |
| `X402` + `X402_Binding` | `PaidForOnly` | **violated** | 3-state trace, voucher for `resA` grants `resB`; 5 states |
| `X402Fixed` | `Correct` | **holds** | no error; 8 states, queue empty |
| `X402Settlement` | `PaidForDelivery` | **violated** | `Submit → Grant → Revert`, 4-state trace; 7 states |
| `X402SettlementFixed` | `PaidForDelivery` | **holds** | no error; 5 states, queue empty |
| `X402Unified` | `Correct` | **violated** | 4-state trace (grant on a pending payment for the wrong resource); 15 states |
| `X402UnifiedFixed` | `Correct` | **holds** | no error; 20 states, queue empty |
| `impl/x402_demo.py` | 3 attack scripts | broken: all 3 exploited; fixed: all 3 blocked | runs clean, exit 0 |

**The three weaknesses.** Replay requires two requests interleaved so both pass the check before either grants (an **ordering** failure). Resource-unbinding needs a single request and a missing equality check (a **logic** failure). Revert-grant needs the chain to revert a payment the server already granted on (a **timing / finality** failure). Three genuinely different failure shapes in one protocol.

**The fixes re-verify.** For each fixed model, TLC reports "No error has been found" with the queue empty — the entire reachable state space explored with the invariant holding at every state. These are not vacuous: the fixed servers still grant the correct resource once (a legitimate grant appears in the explored states); they only disable the illegitimate transitions.

**Composition.** The headline formal result is `X402UnifiedFixed`: with all three guards together and both layers present, TLC explores the whole space (20 states, queue empty) and finds `Correct` holds. This is a proof — over the bounded instance — that the three fixes do not conflict and that the integrated, repaired server is correct in every ordering, cross-layer interleavings included. The broken `X402Unified`, by contrast, violates `Correct`, confirming the integrated protocol is incorrect as specified.

**Empirical cross-check.** Beyond the model checker, the three counterexamples are also reproduced as live exploits in a runnable reference implementation (Section 6); it reproduces all three on the broken server and blocks all three on the fixed one.

## 6. Empirical Reproduction

To connect the formal results to running code, the project includes a small, dependency-free reference implementation (`impl/x402_demo.py`, pure Python, no packages, no network). It is deliberately **not** a real x402 server and talks to no real blockchain: the on-chain payment lifecycle is an in-memory `MockChain` with the same four states as the model (`none → pending → confirmed | reverted`, where — crucially — only a *pending* payment may revert), and vouchers are abstract unforgeable tokens. In other words, the implementation makes exactly the abstractions the TLA+ specifications make, which is why the two agree. It stands in for a real EVM testnet such as Base Sepolia so that anyone can reproduce the results instantly with only a Python interpreter.

The implementation defines a `BrokenServer` whose `grant` omits the three guards and a `FixedServer` whose `grant` carries all three — mirroring `X402.tla` and `X402UnifiedFixed.tla` respectively. Three attack scripts replay the exact traces from the TLC counterexamples:

| Attack | Reproduces counterexample | Guard restored in the fix |
|---|---|---|
| Replay | `X402` + `X402_Replay.cfg` | atomic re-check of `used` |
| Resource-unbinding | `X402` + `X402_Binding.cfg` | `requested = VoucherFor` |
| Revert-grant | `X402Settlement.cfg` | require `payment = "confirmed"` |

Each attack is run against both servers. On the broken server all three succeed — a double grant (`grants = 2`), a wrong-resource grant (`resA` voucher delivers `resB`), and a grant on a payment that then reverts; on the fixed server all three are refused, and a final sanity check confirms the fixed server still serves a legitimate confirmed request exactly once, so the fix is not vacuous. The script is **self-checking**: it asserts each expected outcome and exits non-zero if any attack fails to reproduce, so a clean run (exit 0) is itself the evidence. This closes the verify → break → fix → re-verify loop in running code, not only in the model, and the empirical outcomes match the formal ones exactly.

## 7. Limitations

- **Mock chain, not a live EVM.** The empirical reproduction (§6) executes the attacks as real code, but against an in-memory mock of the payment lifecycle rather than a real EVM or the Base Sepolia testnet. The cited literature reproduces these weaknesses on real testbeds; a live-chain reproduction remains future work (§8).
- **Bounded configuration.** All formal results are for a finite instance (two requests, two resources, one voucher). Model checking exhibits the weaknesses and verifies the fixes *on this instance*; it is not a general proof for all parameter values, though each counterexample's structure generalizes directly. The unified model closes the *layer-separation* gap but not this *finite-model* gap.
- **Cryptography is abstracted.** Vouchers and resources are abstract tokens; signatures are assumed unforgeable rather than modeled (EIP-3009 / Permit2 are not represented).
- **Faithfulness is per-abstraction.** Each single model is faithful to its slice; the unified model is faithful to the integrated flow at the chosen level of abstraction. Neither claims to be a bit-exact replica of a deployed server.

## 8. Conclusion and Future Work

This project contributes a set of compact, faithful, exhaustively-checked TLA+ models of three known x402 authorization weaknesses — replay, resource-unbinding, and revert-grant — each demonstrated as a minimal counterexample and each repaired and re-verified, plus a unified model that proves the three fixes compose and exposes the single payment–service correspondence invariant linking replay and revert-grant, and a runnable reference implementation (§6) that reproduces all three counterexamples as live exploits. Together they make concrete both halves of the course theme: cryptographically valid payments can be perfectly verified yet insecure (the broken models and exploits), and a repaired protocol can be exhaustively re-verified as correct (the fixed models).

The main remaining extension is a reproduction against a **real chain**: standing up a local EVM (or Base Sepolia) with a mock USDC contract, an x402 server, and a facilitator, so the counterexamples are exercised on genuine settlement with real finality rather than an in-memory mock. Further afield, parametric or unbounded verification (removing the finite-instance limitation) and modeling the signature scheme itself would each narrow the remaining faithfulness gap.

## References

- *Five Attacks on x402 Agentic Payment Protocol* (2026). https://arxiv.org/abs/2605.11781
- *Free-Riding the Agentic Web: A Systematic Security Analysis of x402 Payments* (2026). https://arxiv.org/abs/2605.30998
- Cloud Security Alliance, *x402 Agent-Payment SDK Flaws* (Oct 2026). https://labs.cloudsecurityalliance.org/research/csa-research-note-x402-agent-payment-sdk-flaws-20261025-csa/
- L. Lamport, *The TLA+ Home Page* and TLA+ Tools (TLC model checker). https://lamport.azurewebsites.net/tla/tla.html
- *Learn TLA+* (introductory reference). https://learntla.com/
