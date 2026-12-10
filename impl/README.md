# `impl/` — empirical reproduction of the TLA+ counterexamples

A minimal, dependency-free reference implementation of the x402 server's
authorization logic. It turns the three counterexamples that TLC finds in
[`../model`](../model) into **live exploits**: each attack succeeds against a
`BrokenServer` and is blocked by a `FixedServer`.

This is a reference model, **not** a real x402 server and **not** connected to any
blockchain. The on-chain payment lifecycle (`none → pending → confirmed | reverted`)
is a small in-memory `MockChain`, and vouchers are abstract unforgeable tokens —
the same abstractions the TLA+ specs make. It stands in for a real EVM testnet
(e.g. Base Sepolia) so the demo runs anywhere with no setup.

## Run

```
python3 x402_demo.py
```

No packages, no network. The script is self-checking: it asserts each expected
outcome and exits non-zero if any attack fails to reproduce.

## What maps to what

| Attack (in `x402_demo.py`) | TLA+ counterexample | Missing guard (restored in the fix) |
|---|---|---|
| `attack_replay`  | `X402.tla` + `X402_Replay.cfg`  | atomic re-check of `used` |
| `attack_binding` | `X402.tla` + `X402_Binding.cfg` | `requested == voucher.pays_for` |
| `attack_revert`  | `X402Settlement.tla`            | require `payment == "confirmed"` |

`BrokenServer.grant` omits all three guards; `FixedServer.grant` carries all three,
mirroring `X402UnifiedFixed.tla`. The `legit_happy_path` check shows the fix is not
vacuous — a confirmed payment for the correct resource is still served once.
