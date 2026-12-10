---------------------------- MODULE X402Unified ----------------------------
(***************************************************************************)
(* x402 - all three weaknesses in ONE integrated model: the HTTP server    *)
(* flow AND the on-chain payment lifecycle together.                       *)
(*                                                                         *)
(* The payment moves none -> pending -> (confirmed | reverted) on-chain.   *)
(* The server handles each request: CheckVoucher (verify the voucher is    *)
(* unused) then Grant (deliver a resource). The BROKEN server grants as    *)
(* soon as it sees the payment on-chain (pending or confirmed), and never  *)
(* (a) re-checks used, (b) checks the resource, or (c) waits for finality. *)
(*                                                                         *)
(* One combined correctness invariant captures all three weaknesses:       *)
(*   NoDoubleGrant     grants <= 1                      (replay)           *)
(*   PaidForOnly       no grant for another resource    (resource-binding) *)
(*   NoGrantOnReverted no delivery rests on a revert     (revert-grant)    *)
(*   Correct           all three together                                  *)
(*                                                                         *)
(* NoDoubleGrant and NoGrantOnReverted are two faces of payment-service    *)
(* correspondence (deliveries must match final settlements): replay =      *)
(* many grants / one settlement; revert-grant = one grant / zero final     *)
(* settlement. Because both layers are in one model, their interactions    *)
(* are reachable - which the separate models cannot express.               *)
(***************************************************************************)
EXTENDS Naturals

CONSTANT Requests        \* incoming requests, all carrying the same voucher
CONSTANT Resources       \* the resources the server offers
CONSTANT VoucherFor      \* the one resource the voucher pays for

VARIABLES
    payment,             \* on-chain lifecycle: "none"|"pending"|"confirmed"|"reverted"
    rc,                  \* rc[r] = request r's step: "new"|"checked"|"done"
    used,                \* has the server recorded the voucher as spent?
    grants,              \* how many deliveries have happened
    badResource          \* has any delivery been for a resource other than VoucherFor?

vars == <<payment, rc, used, grants, badResource>>

Init ==
    /\ payment = "none"
    /\ rc = [r \in Requests |-> "new"]
    /\ used = FALSE
    /\ grants = 0
    /\ badResource = FALSE

\* --- chain actions ---
Submit ==
    /\ payment = "none"
    /\ payment' = "pending"
    /\ UNCHANGED <<rc, used, grants, badResource>>

Confirm ==
    /\ payment = "pending"
    /\ payment' = "confirmed"
    /\ UNCHANGED <<rc, used, grants, badResource>>

Revert ==
    /\ payment = "pending"
    /\ payment' = "reverted"
    /\ UNCHANGED <<rc, used, grants, badResource>>

\* --- server actions ---
CheckVoucher(r) ==
    /\ rc[r] = "new"
    /\ used = FALSE
    /\ rc' = [rc EXCEPT ![r] = "checked"]
    /\ UNCHANGED <<payment, used, grants, badResource>>

\* BROKEN: grants once it merely SEES the payment (pending or confirmed),
\* without re-checking used, the resource, or finality.
Grant(r, res) ==
    /\ rc[r] = "checked"
    /\ payment \in {"pending", "confirmed"}
    /\ grants' = grants + 1
    /\ badResource' = (badResource \/ (res # VoucherFor))
    /\ used' = TRUE
    /\ rc' = [rc EXCEPT ![r] = "done"]
    /\ UNCHANGED payment

Next ==
    \/ Submit
    \/ Confirm
    \/ Revert
    \/ \E r \in Requests :
         \/ CheckVoucher(r)
         \/ \E res \in Resources : Grant(r, res)

Spec == Init /\ [][Next]_vars

NoDoubleGrant     == grants <= 1
PaidForOnly       == badResource = FALSE
NoGrantOnReverted == (grants >= 1) => (payment # "reverted")
Correct           == NoDoubleGrant /\ PaidForOnly /\ NoGrantOnReverted
============================================================================
