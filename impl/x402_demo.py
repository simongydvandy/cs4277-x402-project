"""
x402_demo.py
============
A minimal, runnable reference implementation of the x402 server's authorization
logic, used to reproduce — as LIVE exploits — the three counterexamples that the
TLA+ models in ../model prove exist.

This is NOT a real x402 server and it talks to NO real blockchain. The "chain"
below is an in-memory object that mimics the on-chain payment lifecycle
    none -> pending -> confirmed | reverted
exactly as the TLA+ variable `payment` does in X402Settlement.tla / X402Unified.tla.
Vouchers are abstract, unforgeable tokens (signatures are assumed valid), exactly
as in the models. So every line here maps back to a construct in the specs; the
point is to show the paper-and-TLC counterexamples happening in ordinary code.

Run:   python3 x402_demo.py
It is self-checking: it asserts each expected outcome and prints a report.
"""

from dataclasses import dataclass, field
from typing import List, Tuple


# ---------------------------------------------------------------------------
# The payment "blockchain"  (mirrors the TLA+ variable `payment`)
# ---------------------------------------------------------------------------
class MockChain:
    """The settlement lifecycle, abstracted to four states — nothing more."""

    def __init__(self) -> None:
        self.status = "none"

    def submit(self) -> None:        # none -> pending   (TLA+ action Submit)
        assert self.status == "none"
        self.status = "pending"

    def confirm(self) -> None:       # pending -> confirmed  (TLA+ action Confirm)
        assert self.status == "pending"
        self.status = "confirmed"

    def revert(self) -> None:        # pending -> reverted   (TLA+ action Revert)
        # KEY FACT, same as the model: only a *pending* payment can revert.
        # A confirmed payment is final and can never flip to reverted.
        assert self.status == "pending"
        self.status = "reverted"


# ---------------------------------------------------------------------------
# A voucher  (abstract token; `pays_for` is the TLA+ constant VoucherFor)
# ---------------------------------------------------------------------------
@dataclass
class Voucher:
    id: str          # identity of the payment authorization
    pays_for: str    # the ONE resource this voucher authorizes


# ---------------------------------------------------------------------------
# The BROKEN server  (mirrors the broken Grant in X402.tla / X402Unified.tla)
# ---------------------------------------------------------------------------
class BrokenServer:
    name = "BROKEN"

    def __init__(self, chain: MockChain) -> None:
        self.chain = chain
        self.used: set = set()                       # TLA+ `used`
        self.grants: int = 0                         # TLA+ `grants`
        self.deliveries: List[Tuple[str, str]] = []  # (voucher id, resource delivered)

    # Step 1 of the HTTP flow: check the voucher is unused.
    def check_voucher(self, v: Voucher) -> bool:
        return v.id not in self.used                 # TLA+ CheckVoucher guard

    # Step 2: deliver. This is the BROKEN Grant — it omits three guards:
    #   (a) it never RE-checks `used` here  -> replay
    #   (b) it never checks resource == voucher.pays_for -> resource-unbinding
    #   (c) it grants on a merely-SEEN payment, not a final one -> revert-grant
    def grant(self, v: Voucher, requested_resource: str) -> bool:
        if self.chain.status in ("pending", "confirmed"):   # (c) too weak
            self.used.add(v.id)
            self.grants += 1
            self.deliveries.append((v.id, requested_resource))
            return True
        return False


# ---------------------------------------------------------------------------
# The FIXED server  (mirrors Grant in X402Fixed / ...SettlementFixed / ...UnifiedFixed)
# ---------------------------------------------------------------------------
class FixedServer:
    name = "FIXED"

    def __init__(self, chain: MockChain) -> None:
        self.chain = chain
        self.used: set = set()
        self.grants: int = 0
        self.deliveries: List[Tuple[str, str]] = []

    def check_voucher(self, v: Voucher) -> bool:
        return v.id not in self.used

    # The fixed Grant carries all three guards. In the TLA+ model these sit in a
    # single atomic action; here they sit in one function call that nothing can
    # interleave, which is the same guarantee.
    def grant(self, v: Voucher, requested_resource: str) -> bool:
        if v.id in self.used:                       # (a) atomic re-check  -> kills replay
            return False
        if requested_resource != v.pays_for:        # (b) resource binding -> kills unbinding
            return False
        if self.chain.status != "confirmed":        # (c) finality         -> kills revert-grant
            return False
        self.used.add(v.id)
        self.grants += 1
        self.deliveries.append((v.id, requested_resource))
        return True


# ---------------------------------------------------------------------------
# The three attacks — each reproduces one TLC counterexample trace
# ---------------------------------------------------------------------------
def attack_replay(server) -> Tuple[bool, str]:
    """Counterexample from X402 + X402_Replay.cfg: one voucher, two requests,
    both pass the check before either grants -> double delivery (grants = 2)."""
    chain = server.chain
    chain.submit(); chain.confirm()                 # a real, confirmed payment
    v = Voucher("vch1", "resA")
    c1 = server.check_voucher(v)                    # worst-case interleaving:
    c2 = server.check_voucher(v)                    #   both checks happen first
    server.grant(v, "resA")                         # then both grants
    server.grant(v, "resA")
    exploited = server.grants >= 2
    return exploited, f"checks=({c1},{c2}) grants={server.grants}"


def attack_binding(server) -> Tuple[bool, str]:
    """Counterexample from X402 + X402_Binding.cfg: a voucher for resA is used
    to obtain resB."""
    chain = server.chain
    chain.submit(); chain.confirm()
    v = Voucher("vch1", "resA")                     # voucher authorizes resA ONLY
    server.check_voucher(v)
    server.grant(v, "resB")                         # client asks for resB
    exploited = any(res == "resB" for _id, res in server.deliveries)
    return exploited, f"deliveries={server.deliveries}"


def attack_revert(server) -> Tuple[bool, str]:
    """Counterexample from X402Settlement.cfg: grant on a PENDING payment, which
    then reverts -> resource delivered for a payment that never finalized."""
    chain = server.chain
    chain.submit()                                  # pending, NOT confirmed
    v = Voucher("vch1", "resA")
    server.check_voucher(v)
    server.grant(v, "resA")                         # broken server grants anyway
    chain.revert()                                  # pending -> reverted
    exploited = server.grants >= 1 and chain.status == "reverted"
    return exploited, f"grants={server.grants} chain={chain.status}"


def legit_happy_path() -> Tuple[bool, str]:
    """Proof the fix is not vacuous: a confirmed payment for the correct resource
    is still served exactly once by the FIXED server."""
    chain = MockChain()
    chain.submit(); chain.confirm()
    s = FixedServer(chain)
    v = Voucher("vch1", "resA")
    s.check_voucher(v)
    ok = s.grant(v, "resA")
    return (ok and s.grants == 1), f"granted={ok} grants={s.grants}"


# ---------------------------------------------------------------------------
# Driver
# ---------------------------------------------------------------------------
def run(label, fn):
    broken = BrokenServer(MockChain())
    fixed = FixedServer(MockChain())
    b_hit, b_info = fn(broken)
    f_hit, f_info = fn(fixed)
    print(f"=== {label} ===")
    print(f"  BROKEN : {'EXPLOITED':10s} {b_info}")
    print(f"  FIXED  : {'blocked':10s} {f_info}")
    print()
    # self-check: broken must be exploitable, fixed must not be
    assert b_hit is True,  f"expected BROKEN to be exploited in {label}"
    assert f_hit is False, f"expected FIXED to block {label}"


def main():
    print("x402 authorization weaknesses — live reproduction of the TLA+ counterexamples")
    print("(in-memory mock chain; vouchers abstract; mirrors ../model)\n")
    run("Attack 1 — Replay (same voucher, two requests)", attack_replay)
    run("Attack 2 — Resource-unbinding (voucher for resA, request resB)", attack_binding)
    run("Attack 3 — Revert-grant (grant on pending, then revert)", attack_revert)

    ok, info = legit_happy_path()
    print("=== Sanity — legitimate customer on FIXED server ===")
    print(f"  {info}")
    assert ok, "FIXED server must still serve a legitimate confirmed request"
    print()
    print("All outcomes matched expectations: broken server exploitable on all 3; "
          "fixed server blocks all 3 and still serves honest traffic.")


if __name__ == "__main__":
    main()
