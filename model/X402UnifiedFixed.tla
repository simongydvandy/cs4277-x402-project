------------------------- MODULE X402UnifiedFixed -------------------------
(***************************************************************************)
(* The FIXED integrated server: the same model as X402Unified, but Grant   *)
(* now carries all three missing checks AT ONCE:                           *)
(*   used = FALSE          - atomic re-check of the voucher (closes replay) *)
(*   res = VoucherFor      - deliver only the paid-for resource (binding)   *)
(*   payment = "confirmed" - wait for finality (closes revert-grant)        *)
(*                                                                         *)
(* Checking the combined Correct invariant here yields NO violation, which *)
(* proves the three fixes COMPOSE: a single server with all three guards   *)
(* satisfies the full correctness property in every ordering, including    *)
(* the cross-layer interleavings the separate models could not reach.      *)
(***************************************************************************)
EXTENDS Naturals

CONSTANT Requests
CONSTANT Resources
CONSTANT VoucherFor

VARIABLES payment, rc, used, grants, badResource

vars == <<payment, rc, used, grants, badResource>>

Init ==
    /\ payment = "none"
    /\ rc = [r \in Requests |-> "new"]
    /\ used = FALSE
    /\ grants = 0
    /\ badResource = FALSE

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

CheckVoucher(r) ==
    /\ rc[r] = "new"
    /\ used = FALSE
    /\ rc' = [rc EXCEPT ![r] = "checked"]
    /\ UNCHANGED <<payment, used, grants, badResource>>

\* FIXED: all three guards together.
Grant(r, res) ==
    /\ rc[r] = "checked"
    /\ used = FALSE
    /\ res = VoucherFor
    /\ payment = "confirmed"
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
