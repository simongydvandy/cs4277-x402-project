----------------------- MODULE X402SettlementFixed -----------------------
(***************************************************************************)
(* The FIXED settlement model: the same as X402Settlement, but Grant now   *)
(* waits for finality - it requires payment = "confirmed" instead of       *)
(* granting on a merely-seen (pending) payment. A confirmed payment can    *)
(* never revert, so no delivery can rest on a reverted payment.            *)
(*                                                                         *)
(* Checking PaidForDelivery here yields NO violation.                      *)
(***************************************************************************)

VARIABLES
    payment,   \* "none" | "pending" | "confirmed" | "reverted"
    granted    \* has the resource been delivered?

vars == <<payment, granted>>

Init ==
    /\ payment = "none"
    /\ granted = FALSE

Submit ==
    /\ payment = "none"
    /\ payment' = "pending"
    /\ UNCHANGED granted

Confirm ==
    /\ payment = "pending"
    /\ payment' = "confirmed"
    /\ UNCHANGED granted

Revert ==
    /\ payment = "pending"
    /\ payment' = "reverted"
    /\ UNCHANGED granted

\* FIXED: grant only after finality.
Grant ==
    /\ granted = FALSE
    /\ payment = "confirmed"
    /\ granted' = TRUE
    /\ UNCHANGED payment

Next == Submit \/ Confirm \/ Revert \/ Grant

Spec == Init /\ [][Next]_vars

PaidForDelivery == granted => (payment # "reverted")
=========================================================================
