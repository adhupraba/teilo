package money

import (
	"bytes"
	"errors"
	"fmt"
	"math"
	"math/bits"
	"sort"

	"github.com/google/uuid"
)

const (
	maxTotal   int64 = 999_999_999_999
	maxWeight  int64 = 1_000_000
	maxPercent int64 = 10_000
)

var (
	// ErrInvalidSplit reports malformed split input such as out-of-range
	// values, missing input_value, duplicate users or no participants.
	ErrInvalidSplit = errors.New("invalid split")

	// ErrAllocationMismatch reports declared amounts that do not match the
	// canonical allocation or the expense total.
	ErrAllocationMismatch = errors.New("allocation mismatch")
)

// Weight is one participant's non-negative weight for allocation.
type Weight struct {
	UserID uuid.UUID
	Weight int64
}

// SplitMode selects how an expense is divided among participants.
type SplitMode string

const (
	SplitEqual   SplitMode = "equal"
	SplitExact   SplitMode = "exact"
	SplitPercent SplitMode = "percent"
	SplitShares  SplitMode = "shares"
)

// SplitInput is one participant's declared share and optional weight input.
type SplitInput struct {
	UserID      uuid.UUID
	AmountMinor int64
	InputValue  *int64
}

// Allocate divides total minor units among weights using the largest-remainder
// method. Ties on remainder are broken by ascending UUID bytes. Every
// participant appears in the returned map, including zero weights.
func Allocate(total int64, weights []Weight) (map[uuid.UUID]int64, error) {
	if err := validateAllocate(total, weights); err != nil {
		return nil, err
	}
	return allocateUnchecked(total, weights)
}

func validateAllocate(total int64, weights []Weight) error {
	if total < 0 || total > maxTotal {
		return fmt.Errorf("%w: total out of range", ErrInvalidSplit)
	}
	if len(weights) == 0 {
		return fmt.Errorf("%w: no weights", ErrInvalidSplit)
	}
	seen := make(map[uuid.UUID]struct{}, len(weights))
	anyPositive := false
	for _, w := range weights {
		if _, duplicate := seen[w.UserID]; duplicate {
			return fmt.Errorf("%w: duplicate user", ErrInvalidSplit)
		}
		seen[w.UserID] = struct{}{}
		if w.Weight < 0 || w.Weight > maxWeight {
			return fmt.Errorf("%w: weight out of range", ErrInvalidSplit)
		}
		if w.Weight > 0 {
			anyPositive = true
		}
	}
	if !anyPositive {
		return fmt.Errorf("%w: no positive weight", ErrInvalidSplit)
	}
	return nil
}

func allocateUnchecked(total int64, weights []Weight) (map[uuid.UUID]int64, error) {
	var weightSum int64
	for _, w := range weights {
		weightSum += w.Weight
	}

	type share struct {
		id   uuid.UUID
		base int64
		rem  int64
	}
	shares := make([]share, len(weights))
	var allocated int64
	for i, w := range weights {
		base, rem, err := mulDivMod(total, w.Weight, weightSum)
		if err != nil {
			return nil, err
		}
		shares[i] = share{id: w.UserID, base: base, rem: rem}
		allocated += base
	}

	remaining := total - allocated
	sort.Slice(shares, func(i, j int) bool {
		if shares[i].rem != shares[j].rem {
			return shares[i].rem > shares[j].rem
		}
		return bytes.Compare(shares[i].id[:], shares[j].id[:]) < 0
	})

	out := make(map[uuid.UUID]int64, len(shares))
	for i, s := range shares {
		amount := s.base
		if int64(i) < remaining {
			amount++
		}
		out[s.id] = amount
	}
	return out, nil
}

// mulDivMod computes (a*b)/divisor and (a*b)%divisor without overflowing int64.
func mulDivMod(a, b, divisor int64) (int64, int64, error) {
	if a < 0 || b < 0 || divisor <= 0 {
		return 0, 0, fmt.Errorf("%w: invalid division inputs", ErrInvalidSplit)
	}
	hi, lo := bits.Mul64(uint64(a), uint64(b))
	if hi != 0 || lo > math.MaxInt64 {
		return 0, 0, fmt.Errorf("%w: multiplication overflow", ErrInvalidSplit)
	}
	// #nosec G115 -- hi == 0 and lo <= MaxInt64, and divisor > 0, so both results fit in int64.
	return int64(lo / uint64(divisor)), int64(lo % uint64(divisor)), nil
}

// CanonicalSplit validates split inputs for mode against total and returns the
// canonical amount per participant. Equal, percent and shares splits recompute
// the largest-remainder allocation and require the declared AmountMinor values
// to match. Exact splits accept the declared non-negative amounts when they sum
// to total.
func CanonicalSplit(mode SplitMode, total int64, inputs []SplitInput) (map[uuid.UUID]int64, error) {
	if total < 0 || total > maxTotal {
		return nil, fmt.Errorf("%w: total out of range", ErrInvalidSplit)
	}
	if len(inputs) == 0 {
		return nil, fmt.Errorf("%w: no participants", ErrInvalidSplit)
	}
	seen := make(map[uuid.UUID]struct{}, len(inputs))
	declared := make(map[uuid.UUID]int64, len(inputs))
	for _, in := range inputs {
		if _, duplicate := seen[in.UserID]; duplicate {
			return nil, fmt.Errorf("%w: duplicate user", ErrInvalidSplit)
		}
		seen[in.UserID] = struct{}{}
		declared[in.UserID] = in.AmountMinor
	}

	switch mode {
	case SplitEqual:
		weights := make([]Weight, len(inputs))
		for i, in := range inputs {
			if in.InputValue != nil {
				return nil, fmt.Errorf("%w: equal split must not set input_value", ErrInvalidSplit)
			}
			weights[i] = Weight{UserID: in.UserID, Weight: 1}
		}
		return recompute(total, weights, declared)

	case SplitPercent:
		weights := make([]Weight, len(inputs))
		var sum int64
		for i, in := range inputs {
			if in.InputValue == nil {
				return nil, fmt.Errorf("%w: percent split requires input_value", ErrInvalidSplit)
			}
			v := *in.InputValue
			if v < 0 || v > maxPercent {
				return nil, fmt.Errorf("%w: percent input_value out of range", ErrInvalidSplit)
			}
			sum += v
			if sum > maxPercent {
				return nil, fmt.Errorf("%w: percent input_value sum must equal 10000", ErrInvalidSplit)
			}
			weights[i] = Weight{UserID: in.UserID, Weight: v}
		}
		if sum != maxPercent {
			return nil, fmt.Errorf("%w: percent input_value sum must equal 10000", ErrInvalidSplit)
		}
		return recompute(total, weights, declared)

	case SplitShares:
		weights := make([]Weight, len(inputs))
		var sum int64
		for i, in := range inputs {
			if in.InputValue == nil {
				return nil, fmt.Errorf("%w: shares split requires input_value", ErrInvalidSplit)
			}
			v := *in.InputValue
			if v < 0 || v > maxWeight {
				return nil, fmt.Errorf("%w: share input_value out of range", ErrInvalidSplit)
			}
			sum += v
			weights[i] = Weight{UserID: in.UserID, Weight: v}
		}
		if sum <= 0 {
			return nil, fmt.Errorf("%w: shares input_value sum must be positive", ErrInvalidSplit)
		}
		return recompute(total, weights, declared)

	case SplitExact:
		out := make(map[uuid.UUID]int64, len(inputs))
		var sum int64
		for _, in := range inputs {
			if in.InputValue != nil {
				return nil, fmt.Errorf("%w: exact split must not set input_value", ErrInvalidSplit)
			}
			if in.AmountMinor < 0 {
				return nil, fmt.Errorf("%w: exact amount must be non-negative", ErrInvalidSplit)
			}
			if in.AmountMinor > total-sum {
				return nil, fmt.Errorf("%w: exact amounts exceed total", ErrAllocationMismatch)
			}
			sum += in.AmountMinor
			out[in.UserID] = in.AmountMinor
		}
		if sum != total {
			return nil, fmt.Errorf("%w: exact amounts do not sum to total", ErrAllocationMismatch)
		}
		return out, nil

	default:
		return nil, fmt.Errorf("%w: unknown split mode", ErrInvalidSplit)
	}
}

func recompute(total int64, weights []Weight, declared map[uuid.UUID]int64) (map[uuid.UUID]int64, error) {
	canonical, err := Allocate(total, weights)
	if err != nil {
		return nil, err
	}
	if len(canonical) != len(declared) {
		return nil, ErrAllocationMismatch
	}
	for id, amount := range canonical {
		declaredAmount, ok := declared[id]
		if !ok || declaredAmount != amount {
			return nil, fmt.Errorf("%w: declared amounts differ from canonical allocation", ErrAllocationMismatch)
		}
	}
	return canonical, nil
}
