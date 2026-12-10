# x402 Authorization Weaknesses in TLA+

A machine-checked TLA+ model of two known authorization weaknesses in the
[x402](https://arxiv.org/abs/2605.11781) agentic-payment protocol — **payment replay**
and **resource-unbinding** — each demonstrated as a TLC counterexample.

CS-4277 Cyber Security, Fall 2026. See [`REPORT.md`](REPORT.md) for the full write-up and
[`AI_USAGE.md`](AI_USAGE.md) for the AI-tool appendix.

## What's here

```
.
├── REPORT.md            full project report
├── AI_USAGE.md          appendix: how AI tools were used
├── model/
│   ├── X402.tla         the model (both weaknesses in one spec)
│   ├── X402_Replay.cfg  config: checks NoDoubleGrant (exhibits replay)
│   └── X402_Binding.cfg config: checks PaidForOnly (exhibits resource-unbinding)
└── toy-tla/             learning scaffold: a tiny bank-account race used to learn TLA+/TLC
    ├── BankRace.tla
    └── BankRace.cfg
```

The model (`X402.tla`) is a single specification; the two `.cfg` files check one invariant
each, so each produces a clean counterexample for its named weakness. See `REPORT.md` §4 for
why they are split.

## Requirements

- **Java 11 or newer** (`java -version` to check).
- **`tla2tools.jar`** — the TLA+ tools, including the TLC model checker. It is **not**
  committed to this repo (it is a ~2 MB binary). Download the latest release:

  ```
  curl -L -o tla2tools.jar https://github.com/tlaplus/tlaplus/releases/latest/download/tla2tools.jar
  ```

  Place `tla2tools.jar` in the `model/` directory (and in `toy-tla/` if you want to run the
  learning toy).

## How to reproduce the results

From the `model/` directory, with `tla2tools.jar` present:

**Replay** (one voucher granted twice):

```
java -cp tla2tools.jar tlc2.TLC -config X402_Replay.cfg X402.tla
```

Expected: `Error: Invariant NoDoubleGrant is violated`, with a 5-state trace ending in
`grants = 2`.

**Resource-unbinding** (a voucher for `resA` grants `resB`):

```
java -cp tla2tools.jar tlc2.TLC -config X402_Binding.cfg X402.tla
```

Expected: `Error: Invariant PaidForOnly is violated`, with a 3-state trace ending in
`badGrant = TRUE`.

In TLC's output, "Error: Invariant ... is violated" is the intended result: it means the
model checker found and printed the exact sequence of steps that breaks the property.

## The model in one paragraph

An x402 server sells resources for a signed, single-use payment voucher issued for one
resource (`VoucherFor`). It handles each request in two steps — `CheckVoucher` (verify the
voucher is unused) then `Grant` (deliver a resource and mark the voucher used). `Grant`
omits two checks: it does not re-check `used` at grant time (so two requests sharing a
voucher can both be granted — replay), and it does not require the delivered resource to
match `VoucherFor` (so a voucher for one resource can unlock another — resource-unbinding).
The invariant `Correct == (grants <= 1) /\ (badGrant = FALSE)` states the intended behavior;
TLC shows each clause can be violated.
