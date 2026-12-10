# x402 Authorization Weaknesses in TLA+

Machine-checked TLA+ models of three known authorization weaknesses in the
[x402](https://arxiv.org/abs/2605.11781) agentic-payment protocol — **payment replay**,
**resource-unbinding**, and **settlement-finality (revert-grant)** — each demonstrated as a
TLC counterexample, each repaired and re-verified, plus a **unified** model that proves the
fixes compose and a runnable **reference implementation** that reproduces the three
counterexamples as live exploits.

CS-4277 Cyber Security, Fall 2026. See [`REPORT.md`](REPORT.md) for the full write-up and
[`AI_USAGE.md`](AI_USAGE.md) for the AI-tool appendix.

## What's here

```
.
├── REPORT.md                  full project report
├── AI_USAGE.md                appendix: how AI tools were used
├── model/
│   ├── X402.tla               replay + resource-unbinding (broken)
│   ├── X402_Replay.cfg          checks NoDoubleGrant  -> exhibits replay
│   ├── X402_Binding.cfg         checks PaidForOnly    -> exhibits resource-unbinding
│   ├── X402Fixed.tla          replay + binding, fixed (checks Correct -> holds)
│   ├── X402Settlement.tla     revert-grant (broken)
│   ├── X402Settlement.cfg       checks PaidForDelivery -> exhibits revert-grant
│   ├── X402SettlementFixed.tla  revert-grant, fixed -> holds
│   ├── X402SettlementFixed.cfg
│   ├── X402Unified.tla        all three weaknesses + chain, integrated (broken)
│   ├── X402Unified.cfg          checks Correct -> violated
│   ├── X402UnifiedFixed.tla   integrated, fully fixed (checks Correct -> holds)
│   └── X402UnifiedFixed.cfg
├── impl/                      empirical reproduction: the counterexamples as live exploits
│   ├── x402_demo.py             broken vs fixed server + 3 attack scripts (python3, no deps)
│   └── README.md                how to run it and how it maps to the models
└── toy-tla/                   learning scaffold: a bank-account race used to learn TLA+/TLC
    ├── BankRace.tla
    └── BankRace.cfg
```

## Requirements

- **Java 11 or newer** (`java -version` to check) — for the TLA+ models.
- **`tla2tools.jar`** — the TLA+ tools, including the TLC model checker. It is **not**
  committed (a ~2 MB binary). Download the latest release into `model/`:

  ```
  curl -L -o tla2tools.jar https://github.com/tlaplus/tlaplus/releases/latest/download/tla2tools.jar
  ```
- **Python 3** — for the empirical demo in `impl/` (standard library only, no packages).

## How to reproduce the results

### The formal models (TLC)

From the `model/` directory, with `tla2tools.jar` present. In TLC's output,
`Error: Invariant ... is violated` is the intended result for a **broken** model (TLC found
and printed the exact breaking sequence), and `No error has been found` is the intended
result for a **fixed** model (the invariant holds over the whole reachable state space).

**The three weaknesses (expect VIOLATED):**

```
java -cp tla2tools.jar tlc2.TLC -config X402_Replay.cfg      X402.tla            # replay:  grants = 2
java -cp tla2tools.jar tlc2.TLC -config X402_Binding.cfg     X402.tla            # binding: resA voucher grants resB
java -cp tla2tools.jar tlc2.TLC -config X402Settlement.cfg   X402Settlement.tla  # revert-grant: Submit->Grant->Revert
```

**The fixes (expect No error):**

```
java -cp tla2tools.jar tlc2.TLC -config X402Fixed.cfg            X402Fixed.tla
java -cp tla2tools.jar tlc2.TLC -config X402SettlementFixed.cfg  X402SettlementFixed.tla
```

**The unified model — broken, then fixed:**

```
java -cp tla2tools.jar tlc2.TLC -config X402Unified.cfg       X402Unified.tla       # VIOLATED
java -cp tla2tools.jar tlc2.TLC -config X402UnifiedFixed.cfg  X402UnifiedFixed.tla  # No error (fixes compose)
```

### The empirical demo (Python)

From the repository root (no packages, no network):

```
python3 impl/x402_demo.py
```

It runs each of the three attacks against a broken server and a fixed server, prints a report
(broken = `EXPLOITED`, fixed = `blocked`), and is self-checking: it asserts every expected
outcome and exits non-zero if any attack fails to reproduce, so a clean run (exit 0) is the
proof. See [`impl/README.md`](impl/README.md) for how each attack maps to a model.

## The models in one paragraph

An x402 server sells resources for a signed, single-use payment voucher issued for one
resource (`VoucherFor`), carried over an HTTP `402` flow and settled on a blockchain
(`none → pending → confirmed | reverted`). A broken server grants too freely: it does not
re-check the voucher as spent (so one voucher is granted twice — **replay**), does not require
the delivered resource to match the voucher (**resource-unbinding**), and grants on a
merely-seen payment instead of waiting for finality (so a later revert leaves it unpaid —
**revert-grant**). Each weakness is shown as a TLC counterexample and closed by restoring the
missing guard on `Grant`; the `X402Unified*` models put the HTTP and chain layers together and
show that the broken protocol violates the combined invariant `Correct`, while the fully-fixed
one satisfies it in every ordering. The `impl/` demo then reproduces each counterexample as a
live exploit in ordinary Python, with the same results.
