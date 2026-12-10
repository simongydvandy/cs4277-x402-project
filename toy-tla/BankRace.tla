---------------------------- MODULE BankRace ----------------------------
(***************************************************************************)
(* A tiny "check-then-act" race, the same shape as the x402 replay bug.   *)
(*                                                                         *)
(*   balance >= 100   is the analog of  "this payment is unused"          *)
(*   Withdraw         is the analog of  "grant the resource"              *)
(*                                                                         *)
(* Two clients each do it in TWO separate steps (Check, then Withdraw).   *)
(* Because the steps are separate, TLC can interleave them so BOTH pass   *)
(* the check before EITHER withdraws -> the balance goes negative, just   *)
(* as one payment can be granted twice.                                   *)
(***************************************************************************)
EXTENDS Integers

CONSTANT Clients          \* the set of clients, e.g. {c1, c2}

VARIABLES
    balance,              \* the shared account balance
    pc                    \* pc[c] = where client c is: "ready" | "checked" | "done"

vars == <<balance, pc>>

Init ==
    /\ balance = 100
    /\ pc = [c \in Clients |-> "ready"]

\* Step 1: client c checks there is enough money, then remembers it checked.
Check(c) ==
    /\ pc[c] = "ready"
    /\ balance >= 100
    /\ pc' = [pc EXCEPT ![c] = "checked"]
    /\ UNCHANGED balance

\* Step 2: client c actually takes the money.
Withdraw(c) ==
    /\ pc[c] = "checked"
    /\ balance' = balance - 100
    /\ pc' = [pc EXCEPT ![c] = "done"]

Next == \E c \in Clients : Check(c) \/ Withdraw(c)

Spec == Init /\ [][Next]_vars

\* The rule we want to ALWAYS hold. TLC will find an ordering that breaks it.
NoOverdraft == balance >= 0
=========================================================================
