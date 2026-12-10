------------------------- MODULE X402Settlement -------------------------
(***************************************************************************)
(* x402 payment protocol - the SETTLEMENT-FINALITY (revert-grant) weakness. *)
(*                                                                         *)
(* An x402 payment is carried on a blockchain, where "seen" is not the     *)
(* same as "final": a submitted payment sits pending (in the mempool /     *)
(* shallowly included) before it either reaches finality (confirmed) or is *)
(* undone (reverted - a reorg, or the transaction replaced).               *)
(*                                                                         *)
(* The weakness: the server delivers the resource as soon as it SEES the   *)
(* payment, without waiting for finality. If it grants on a pending        *)
(* payment that then reverts, the resource has been delivered for a        *)
(* payment that never settled.                                             *)
(*                                                                         *)
(* Unlike replay (an ordering bug) and resource-binding (a logic bug),     *)
(* this weakness lives in the settlement layer, so this model includes the *)
(* chain as an actor (the payment lifecycle) - the layer earlier models    *)
(* deliberately abstracted away.                                           *)
(*                                                                         *)
(* Invariant PaidForDelivery: if the resource was granted, the payment is  *)
(* not in a reverted state. TLC finds a Submit -> Grant -> Revert trace    *)
(* that violates it.                                                       *)
(***************************************************************************)

VARIABLES
    payment,   \* the payment lifecycle: "none" | "pending" | "confirmed" | "reverted"
    granted    \* has the resource been delivered? (TRUE/FALSE)

vars == <<payment, granted>>

Init ==
    /\ payment = "none"
    /\ granted = FALSE

\* The client submits the payment; it enters the mempool (pending, not final).
Submit ==
    /\ payment = "none"
    /\ payment' = "pending"
    /\ UNCHANGED granted

\* The payment reaches finality.
Confirm ==
    /\ payment = "pending"
    /\ payment' = "confirmed"
    /\ UNCHANGED granted

\* The payment is undone before finality (a reorg, or a replacement).
Revert ==
    /\ payment = "pending"
    /\ payment' = "reverted"
    /\ UNCHANGED granted

\* The server delivers the resource. FLAW: it grants once it merely SEES the
\* payment (pending or confirmed), without waiting for finality.
Grant ==
    /\ granted = FALSE
    /\ payment \in {"pending", "confirmed"}
    /\ granted' = TRUE
    /\ UNCHANGED payment

Next == Submit \/ Confirm \/ Revert \/ Grant

Spec == Init /\ [][Next]_vars

\* Safety: a delivered resource must never rest on a reverted payment.
PaidForDelivery == granted => (payment # "reverted")
=========================================================================
