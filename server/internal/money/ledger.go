package money

import (
	"bytes"
	"sort"

	"github.com/google/uuid"
)

// ExpenseLedger is the minimal validated expense data needed for balances.
type ExpenseLedger struct {
	Payers map[uuid.UUID]int64
	Splits map[uuid.UUID]int64
}

// SettlementLedger records a payment From → To in minor units.
type SettlementLedger struct {
	From        uuid.UUID
	To          uuid.UUID
	AmountMinor int64
}

// Pair is an unordered user pair with A < B by UUID bytes.
type Pair struct {
	A, B uuid.UUID
}

// PairwiseNet computes canonical net pairwise obligations for members and every
// user referenced by the supplied ledger rows. Including ledger participants
// that are no longer in members (for example a payer who has since left the
// group) keeps expense edges from being dropped while settlements involving
// those users are still applied.
//
// For each expense, split members (debtors) and payers (creditors) are walked in
// ascending UUID byte order. The nested loop moves min(remaining split,
// remaining payer) from the split member s to the payer p, producing an integer
// edge s -> p meaning s owes p that amount. The diagonal s == p is part of the
// loop and consumes matching amounts without creating an edge.
//
// Each settlement From -> To subtracts its amount from the directed edge
// From -> To; an overpayment therefore produces a negative directed edge, which
// reverses the obligation. Every unordered pair is keyed as Pair{A, B} with
// A < B lexicographically: a positive value means A owes B and a negative value
// means B owes A. Pairs with zero net are omitted from the returned map.
func PairwiseNet(members []uuid.UUID, expenses []ExpenseLedger, settlements []SettlementLedger) map[Pair]int64 {
	participants := make(map[uuid.UUID]struct{}, len(members))
	for _, id := range members {
		participants[id] = struct{}{}
	}
	for _, expense := range expenses {
		for id := range expense.Payers {
			participants[id] = struct{}{}
		}
		for id := range expense.Splits {
			participants[id] = struct{}{}
		}
	}
	for _, settlement := range settlements {
		participants[settlement.From] = struct{}{}
		participants[settlement.To] = struct{}{}
	}
	sorted := make([]uuid.UUID, 0, len(participants))
	for id := range participants {
		sorted = append(sorted, id)
	}
	sort.Slice(sorted, func(i, j int) bool {
		return bytes.Compare(sorted[i][:], sorted[j][:]) < 0
	})

	net := make(map[Pair]int64)
	for _, expense := range expenses {
		remainingOwed := make(map[uuid.UUID]int64, len(sorted))
		remainingPaid := make(map[uuid.UUID]int64, len(sorted))
		for _, id := range sorted {
			remainingOwed[id] = expense.Splits[id]
			remainingPaid[id] = expense.Payers[id]
		}
		for _, splitMember := range sorted {
			for _, payer := range sorted {
				move := remainingOwed[splitMember]
				if remainingPaid[payer] < move {
					move = remainingPaid[payer]
				}
				if move > 0 {
					remainingOwed[splitMember] -= move
					remainingPaid[payer] -= move
					addEdge(net, splitMember, payer, move)
				}
			}
		}
	}
	for _, settlement := range settlements {
		addEdge(net, settlement.From, settlement.To, -settlement.AmountMinor)
	}
	for pair, amount := range net {
		if amount == 0 {
			delete(net, pair)
		}
	}
	return net
}

// addEdge adds amount to the directed debt edge from -> to, folded into the
// canonical Pair{A, B} where A < B and positive means A owes B.
func addEdge(net map[Pair]int64, from, to uuid.UUID, amount int64) {
	if from == to {
		return
	}
	if bytes.Compare(from[:], to[:]) < 0 {
		net[Pair{A: from, B: to}] += amount
		return
	}
	net[Pair{A: to, B: from}] -= amount
}
