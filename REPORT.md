# Verifying Two Authorization Weaknesses in the x402 Agentic-Payment Protocol with TLA+

**Yiding (Simon) Gou** · CS-4277 Cyber Security · Fall 2026 · Course Project

---

## Abstract

x402 is an open protocol that lets autonomous AI agents pay for web resources automatically: an HTTP `402 Payment Required` is answered with a signed, on-chain payment authorization. This project builds a small, faithful, machine-checked model of x402's server-side authorization logic in TLA+, and uses the TLC model checker to exhaustively demonstrate **two known, published weaknesses** of the protocol — payment **replay** and **resource-unbinding** — each as a concrete counterexample trace. The contribution is a single reproducible formal artifact that ties the informal "known weakness" claims in the x402 security literature to exhaustively-checked counterexamples, and that states, in one machine-checkable sentence, the correctness invariant the protocol violates: *a voucher grants at most one delivery, of the one resource it names.* The project is a direct instance of the course theme that a cryptographically valid payment can be perfectly verified yet still insecure — **verified ≠ secure**.

## 1. Motivation

Agentic payments let an AI agent hold spending authority and pay for services on its own. The rails are standardizing quickly: x402 is embedded in Google Cloud, Cloudflare, and Stripe and has processed over 130 million transactions ([Free-Riding the Agentic Web, 2026](https://arxiv.org/abs/2605.30998)). As agents gain the ability to spend, the security of the payment layer becomes a first-order concern: an agent that can be induced to pay twice, or to pay for the wrong thing, is a direct financial liability.

The core difficulty is structural. x402 bridges a **synchronous** HTTP request to **asynchronous, only-probabilistically-final** blockchain settlement, and it carries payment as a **signed bearer credential** — a voucher that, by itself, authorizes a transfer. This design produces a class of authorization bugs that are independent of the AI agent's reasoning: even a perfectly obedient, injection-proof agent still faces them, because the bugs live in how the *server* handles the voucher, not in how the agent decides to pay.

These bugs are **ordering and logic** bugs. A conventional test exercises some interleavings of events and some inputs, but the dangerous behavior often appears only in a specific ordering or a specific mismatched input that a sampling test is unlikely to hit. This is precisely the situation where **model checking** earns its place: rather than sampling, it exhaustively explores every reachable state and reports the exact sequence that breaks a stated property. The result is a proof that the weakness is reachable, not a lucky test.

## 2. Threat Model

**Assets.** The payer's funds, and the integrity of the exchange "a resource is delivered only to a payer who paid for *that* resource, and only once per payment."

**Attacker.** Not a prompt-injection author. The adversary is one of the ordinary parties in an x402 exchange: a malicious or cut-rate paid API (the server itself), a co-located observer that can see the payment header (for example a logging proxy or TLS terminator), or simply a client that retries. The attacker **cannot** forge signatures or rewrite finalized chain history. The attacker **can** replay a valid authorization, issue concurrent requests, and choose which resource to request.

**Trust boundaries.** The agent and its wallet are honest and obey the user. The HTTP layer, and the server's decision to grant, are the untrusted surface this project examines.

**Scope and modeling abstraction.** This project models the **server-side HTTP authorization logic** and the **binding properties of the voucher** — the layer in which replay and resource-unbinding occur. It deliberately **abstracts away the on-chain settlement layer** (block production, mempools, probabilistic finality). This abstraction is faithful for the two targeted weaknesses because neither depends on settlement mechanics: replay is "the server grants more than once for one payment," and resource-unbinding is "the signed authorization does not commit to the resource." Both are fully expressible without simulating the chain. A single payment is represented by a single voucher; "the chain settles it once" is represented by the voucher being consumable once. One weakness that *does* live in the settlement layer — settlement-finality / revert-grant — is therefore **out of scope** here and identified as future work (Section 6).

## 3. Related Work

**x402 security analyses.** Two systematic studies motivate this project. [Five Attacks on x402 (2026)](https://arxiv.org/abs/2605.11781) identifies and reproduces, on local chains and the Base Sepolia testnet, five weaknesses: revert-grant, settlement preemption, **replay**, **resource-unbound payments**, and cache leakage; it defines security invariants including replay resistance and payment–service correspondence. [Free-Riding the Agentic Web (2026)](https://arxiv.org/abs/2605.30998) formalizes five security invariants and finds cross-resource substitution, duplicate-settlement races, and allowance overdraft against official SDKs. Vendor disclosures corroborate these: an October 2026 review of the x402 codebase reported 25 vulnerabilities, three critical, including a default client with no spending limit ([Cloud Security Alliance, Oct 2026](https://labs.cloudsecurityalliance.org/research/csa-research-note-x402-agent-payment-sdk-flaws-20261025-csa/)).

**Agentic-payment protocol design and formal methods.** On the protocol-design side, work on Google's Agent Payments Protocol (AP2) — notably the "Whisper" / binding-defense line — makes the point that a signature binds the *transaction* but not the *decision* that produced it, and uses a TLA+/TLC model to check the proposed fix. This project applies the same formal tooling (TLA+ with the TLC model checker) to x402 rather than AP2.

**Formal background.** Model checking exhaustively explores a system's reachable states to decide whether a stated property (here, a safety invariant) can be violated. TLA+ is a specification language for describing a system as a state machine and its properties; TLC is its explicit-state model checker. The broader theme — that a system can be formally *verified* against a specification and still be *insecure* with respect to properties outside that specification — is the "verified ≠ secure" lesson that frames this project.

**Positioning.** The weaknesses modeled here are already known and reproduced in the literature. The contribution of this project is not a new attack, but a compact, self-contained formal artifact that re-derives two of these weaknesses as **exhaustively-checked counterexamples from a single stated correctness invariant**, suitable for teaching and for extension.

## 4. Approach: The Model

The model is one TLA+ specification, `X402.tla`, run under two configurations.

**What a state is.** The model has four state variables:

- `used` — a Boolean: has the voucher been recorded as spent?
- `grants` — a counter: how many times a resource has been delivered.
- `badGrant` — a Boolean: has any delivery been for a resource other than the one the voucher pays for?
- `rc` — a function mapping each request to its step: `"new"`, `"checked"`, or `"done"`.

**Parameters.** Three constants, supplied by the configuration: `Requests` (incoming requests, all carrying the same voucher), `Resources` (the resources the server offers), and `VoucherFor` (the single resource this voucher legitimately pays for).

**What the server does.** The server handles each request in two steps, modeled as two actions:

- `CheckVoucher(r)` — enabled when request `r` is `"new"` and `used = FALSE`; it moves `r` to `"checked"`. This is the server verifying the voucher looks unused.
- `Grant(r, res)` — enabled when `r` is `"checked"`; it increments `grants`, records the voucher as used (`used' = TRUE`), moves `r` to `"done"`, and sets `badGrant` if the delivered resource `res` is not `VoucherFor`. This is the server delivering a resource.

**How this encodes the two weaknesses.** `Grant` contains exactly two missing checks, and each missing check is one weakness:

1. `Grant` does **not** re-check `used` as part of granting. Because `CheckVoucher` and `Grant` are separate steps, two requests carrying the same voucher can both pass `CheckVoucher` (while `used` is still `FALSE`) before either `Grant` records the voucher as used. Both then grant — this is **replay**.
2. `Grant` does **not** require `res = VoucherFor`. A voucher issued for one resource can therefore be used to grant a different one — this is **resource-unbinding**.

**The correctness invariant.** The one-sentence correctness condition — "a voucher grants at most one delivery, of the one resource it names" — is written as two named invariants plus their conjunction:

```
NoDoubleGrant == grants <= 1              \ the replay property
PaidForOnly   == badGrant = FALSE         \ the resource-binding property
Correct       == NoDoubleGrant /\ PaidForOnly
```

**Why two configurations.** TLC halts at the first (shortest) violation it finds. Because resource-unbinding breaks in three steps and replay in five, checking the combined `Correct` invariant would only ever surface the shorter (binding) counterexample and hide replay. Checking each clause in its own configuration isolates each weakness: `NoDoubleGrant` can only be broken by replay, and `PaidForOnly` can only be broken by resource-unbinding. Each run therefore produces exactly one clean, unambiguous counterexample for its named weakness.

**Configuration.** Both runs use `Requests = {r1, r2}`, `Resources = {resA, resB}`, and `VoucherFor = resA`. This is a bounded, finite instance — enough to exhibit each weakness while letting TLC terminate in well under a second.

## 5. Evaluation

The project's claims are machine-checked. TLC was run on `X402.tla` under each configuration (TLC 2.19).

**Replay (checking** `NoDoubleGrant`**).** TLC reports `Invariant NoDoubleGrant is violated` and returns a five-state counterexample:

| State | Action | `rc` | `used` | `grants` |
|-------|--------|------|--------|----------|
| 1 | initial | r1,r2 = new | FALSE | 0 |
| 2 | `CheckVoucher(r1)` | r1 = checked | FALSE | 0 |
| 3 | `CheckVoucher(r2)` | r1,r2 = checked | FALSE | 0 |
| 4 | `Grant(r1, ...)` | r1 = done | TRUE | 1 |
| 5 | `Grant(r2, ...)` | r1,r2 = done | TRUE | **2** |

Both requests pass the check while `used` is still `FALSE` (states 2–3); each then grants (states 4–5), so one voucher yields two deliveries. The search covered 13 distinct states to depth 5.

**Resource-unbinding (checking** `PaidForOnly`**).** TLC reports `Invariant PaidForOnly is violated` and returns a three-state counterexample:

| State | Action | `rc` | `used` | `grants` | `badGrant` |
|-------|--------|------|--------|----------|------------|
| 1 | initial | r1,r2 = new | FALSE | 0 | FALSE |
| 2 | `CheckVoucher(r1)` | r1 = checked | FALSE | 0 | FALSE |
| 3 | `Grant(r1, resB)` | r1 = done | TRUE | 1 | **TRUE** |

A single request suffices: a voucher issued for `resA` is used to grant `resB`, with no concurrency involved. The search covered 5 distinct states to depth 3.

**What this demonstrates.** First, the protocol's stated correctness invariant is violated, in two distinct ways. Second, the two weaknesses have genuinely different structure: replay is an **ordering** failure (it requires two requests interleaved so both check before either grants), while resource-unbinding is a **logic** failure (a single request, no interleaving, a missing equality check). Because TLC is exhaustive over the reachable state space, each counterexample is a proof that the weakness is reachable — not a sampled test that happened to trigger it. The counterexamples are also minimal, since TLC's breadth-first search returns a shortest path to each violation.

## 6. Limitations

- **This is a model, not a running exploit.** It demonstrates the weaknesses abstractly; it does not reproduce them against a live x402 server. (The cited literature already reproduces them on testbeds; an on-chain reproduction is identified as future work.)
- **The settlement layer is abstracted away.** As discussed in Section 2, this is faithful for replay and resource-unbinding but means the model cannot express settlement-finality / revert-grant attacks, whose root cause is the chain's probabilistic finality. Capturing those requires extending the model with an explicit chain actor (pending / confirmed / reverted states and corresponding actions).
- **Bounded configuration.** The results are for a finite instance (two requests, two resources, one voucher). Model checking exhibits the weaknesses on this instance; it is not a general proof for all parameter values, though the structure of each counterexample generalizes directly.
- **Cryptography is abstracted.** Vouchers and resources are modeled as abstract tokens; the model assumes signatures are unforgeable rather than modeling the signature scheme (EIP-3009 / Permit2) itself.
- **No fix is verified yet.** The model demonstrates the weaknesses; it does not yet include and re-verify a corrected server. That is the immediate next step (Section 7).

## 7. Conclusion and Future Work

This project contributes a compact, faithful, exhaustively-checked TLA+ model of two known x402 authorization weaknesses, each demonstrated as a minimal counterexample derived from a single stated correctness invariant. It makes concrete the "verified ≠ secure" theme: the payment voucher is cryptographically valid in every one of these traces, yet the protocol still delivers resources incorrectly.

Three extensions follow naturally and are planned:

1. **Fix and re-verify.** Add the two missing checks to `Grant` (re-check `used`, and require `res = VoucherFor`). Because a TLA+ action is atomic, re-checking `used` within `Grant` closes the replay race; requiring `res = VoucherFor` closes the binding gap. Re-running TLC should then report no violation — completing a *verify → break → fix → re-verify* loop.
2. **Model settlement-finality.** Extend the model with an explicit chain actor to capture the revert-grant weakness, which is out of scope for the current abstraction.
3. **Empirical reproduction.** Stand up a local x402 stack (local chain, mock USDC, server, facilitator) and reproduce the replay counterexample as a live exploit, connecting the formal claim to running code.

## References

- *Five Attacks on x402 Agentic Payment Protocol* (2026). https://arxiv.org/abs/2605.11781
- *Free-Riding the Agentic Web: A Systematic Security Analysis of x402 Payments* (2026). https://arxiv.org/abs/2605.30998
- Cloud Security Alliance, *x402 Agent-Payment SDK Flaws* (Oct 2026). https://labs.cloudsecurityalliance.org/research/csa-research-note-x402-agent-payment-sdk-flaws-20261025-csa/
- L. Lamport, *The TLA+ Home Page* and TLA+ Tools (TLC model checker). https://lamport.azurewebsites.net/tla/tla.html
- *Learn TLA+* (introductory reference). https://learntla.com/
