------------------------------ MODULE X402Fixed ------------------------------
(***************************************************************************)
(* x402 payment protocol - two weaknesses in one model.                    *)
(*                                                                         *)
(* An x402 server sells resources for signed payment vouchers. A voucher   *)
(* is a bearer credential issued for ONE resource (VoucherFor) and meant   *)
(* to be spent ONCE. The server handles each request in two steps: it      *)
(* CHECKS the voucher is unused, then GRANTS the requested resource and    *)
(* records the voucher as used - but it never (a) re-checks "used" at grant *)
(* time, nor (b) checks that the requested resource matches the voucher's.  *)
(*                                                                         *)
(* Those two missing checks are two different weaknesses:                  *)
(*   - REPLAY: two requests carrying the same voucher both pass the check   *)
(*     before either grant records it used -> one voucher, two deliveries.  *)
(*   - RESOURCE-BINDING: a voucher issued for one resource is accepted to   *)
(*     grant a DIFFERENT resource -> you get something you did not pay for.  *)
(*                                                                         *)
(* The correctness condition is one sentence: a voucher grants at most one  *)
(* delivery, of the one resource it names. It is split into two named       *)
(* invariants so each weakness can be exhibited on its own, plus their      *)
(* conjunction Correct.                                                     *)
(***************************************************************************)
EXTENDS Naturals

CONSTANT Requests        \* incoming requests, all carrying the same voucher, e.g. {r1, r2}
CONSTANT Resources       \* the resources the server offers, e.g. {resA, resB}
CONSTANT VoucherFor      \* the one resource this voucher actually pays for, e.g. resA

VARIABLES
    used,                \* has the voucher been recorded as spent? (TRUE/FALSE)
    grants,              \* how many times a resource has been delivered
    badGrant,            \* has any delivery been for a resource other than VoucherFor?
    rc                   \* rc[r] = where request r is: "new" | "checked" | "done"

vars == <<used, grants, badGrant, rc>>

Init ==
    /\ used = FALSE
    /\ grants = 0
    /\ badGrant = FALSE
    /\ rc = [r \in Requests |-> "new"]

\* Step 1: the server checks the voucher has not been used.
CheckVoucher(r) ==
    /\ rc[r] = "new"
    /\ used = FALSE
    /\ rc' = [rc EXCEPT ![r] = "checked"]
    /\ UNCHANGED <<used, grants, badGrant>>

\* Step 2: the server delivers resource "res" and records the voucher as used.
\* It does NOT re-check "used", and does NOT check res against VoucherFor.
Grant(r, res) ==
    /\ rc[r] = "checked"
    /\ used = FALSE        \* re-check voucher unused (closes replay)
    /\ res = VoucherFor    \* only grant the paid-for resource (closes binding)
    /\ grants' = grants + 1
    /\ badGrant' = (badGrant \/ (res # VoucherFor))
    /\ used' = TRUE
    /\ rc' = [rc EXCEPT ![r] = "done"]

Next == \E r \in Requests :
            \/ CheckVoucher(r)
            \/ \E res \in Resources : Grant(r, res)

Spec == Init /\ [][Next]_vars

\* The correctness condition, as two named invariants plus their conjunction.
NoDoubleGrant == grants <= 1
PaidForOnly   == badGrant = FALSE
Correct       == NoDoubleGrant /\ PaidForOnly
=========================================================================
