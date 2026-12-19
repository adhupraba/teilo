package money

import (
	"encoding/json"
	"errors"
	"math"
	"os"
	"reflect"
	"testing"

	"github.com/google/uuid"
)

func uid(t *testing.T, s string) uuid.UUID {
	t.Helper()
	id, err := uuid.Parse(s)
	if err != nil {
		t.Fatalf("uuid.Parse(%q): %v", s, err)
	}
	return id
}

func user(n int) string {
	const digits = "0123456789abcdef"
	hex := []byte("000000000000")
	for i := len(hex) - 1; i >= 0 && n > 0; i-- {
		hex[i] = digits[n%16]
		n /= 16
	}
	return "00000000-0000-7000-8000-" + string(hex)
}

func u(t *testing.T, n int) uuid.UUID {
	t.Helper()
	return uid(t, user(n))
}

func ptr(v int64) *int64 { return &v }

func TestCurrenciesFixtureSchema(t *testing.T) {
	currencies := Currencies()
	if got, want := len(currencies), 178; got != want {
		t.Fatalf("len(Currencies()) = %d, want %d", got, want)
	}
	for code, c := range currencies {
		if c.Code != code {
			t.Errorf("currency key %q has Code %q", code, c.Code)
		}
		if len(c.Code) != 3 {
			t.Errorf("currency code %q is not 3 characters", c.Code)
		}
		if c.Name == "" || c.Symbol == "" {
			t.Errorf("currency %q has empty name or symbol: %+v", code, c)
		}
		if c.Exponent < 0 || c.Exponent > 4 {
			t.Errorf("currency %q has exponent %d", code, c.Exponent)
		}
	}
}

func TestLookup(t *testing.T) {
	cases := []Currency{
		{Code: "EUR", Name: "Euro", Symbol: "€", Exponent: 2},
		{Code: "USD", Name: "US Dollar", Symbol: "$", Exponent: 2},
		{Code: "JPY", Name: "Japanese Yen", Symbol: "¥", Exponent: 0},
		{Code: "KWD", Name: "Kuwaiti Dinar", Symbol: "KWD", Exponent: 3},
		{Code: "CLF", Name: "Chilean Unit of Account (UF)", Symbol: "CLF", Exponent: 4},
	}
	for _, want := range cases {
		got, ok := Lookup(want.Code)
		if !ok {
			t.Fatalf("Lookup(%q) not found", want.Code)
		}
		if got != want {
			t.Errorf("Lookup(%q) = %+v, want %+v", want.Code, got, want)
		}
	}
	if got, ok := Lookup("ZZZ"); ok || got != (Currency{}) {
		t.Errorf("Lookup(ZZZ) = %+v, %v; want zero, false", got, ok)
	}
}

func TestCurrenciesReturnsDefensiveCopy(t *testing.T) {
	got := Currencies()
	delete(got, "EUR")
	if _, ok := Lookup("EUR"); !ok {
		t.Fatal("mutating Currencies() result removed EUR from package table")
	}
	if len(Currencies()) != 178 {
		t.Fatalf("len(Currencies()) = %d after mutation, want 178", len(Currencies()))
	}
}

func TestParseCurrencies(t *testing.T) {
	valid := []byte(`{"cldr_version":"test","currencies":[{"code":"TST","name":"Test","symbol":"T","exponent":3}]}`)
	table, err := parseCurrencies(valid)
	if err != nil {
		t.Fatalf("parseCurrencies(valid) error = %v", err)
	}
	want := map[string]Currency{
		"TST": {Code: "TST", Name: "Test", Symbol: "T", Exponent: 3},
	}
	if !reflect.DeepEqual(table, want) {
		t.Fatalf("parseCurrencies(valid) = %+v, want %+v", table, want)
	}
	if parsed := mustParse(valid); !reflect.DeepEqual(parsed, want) {
		t.Fatalf("mustParse(valid) = %+v, want %+v", parsed, want)
	}
	if _, err := parseCurrencies([]byte("{")); err == nil {
		t.Fatal("parseCurrencies(corrupt) error = nil, want error")
	}
}

func TestMustParsePanicsOnCorruptFixture(t *testing.T) {
	defer func() {
		if r := recover(); r == nil {
			t.Fatal("mustParse(corrupt) did not panic")
		}
	}()
	mustParse([]byte("{"))
}

func TestAllocateTable(t *testing.T) {
	cases := []struct {
		name    string
		total   int64
		weights []Weight
		want    map[uuid.UUID]int64
	}{
		{
			name:  "equal-three-way",
			total: 1000,
			weights: []Weight{
				{UserID: u(t, 1), Weight: 1},
				{UserID: u(t, 2), Weight: 1},
				{UserID: u(t, 3), Weight: 1},
			},
			want: map[uuid.UUID]int64{u(t, 1): 334, u(t, 2): 333, u(t, 3): 333},
		},
		{
			name:  "tie-ascending-uuid-ignores-input-order",
			total: 1,
			weights: []Weight{
				{UserID: u(t, 3), Weight: 1},
				{UserID: u(t, 1), Weight: 1},
				{UserID: u(t, 2), Weight: 1},
			},
			want: map[uuid.UUID]int64{u(t, 1): 1, u(t, 2): 0, u(t, 3): 0},
		},
		{
			name:  "zero-weight-never-gets-remainder",
			total: 1,
			weights: []Weight{
				{UserID: u(t, 1), Weight: 0},
				{UserID: u(t, 2), Weight: 1},
				{UserID: u(t, 3), Weight: 1},
			},
			want: map[uuid.UUID]int64{u(t, 1): 0, u(t, 2): 1, u(t, 3): 0},
		},
		{
			name:  "shares-rounding",
			total: 100,
			weights: []Weight{
				{UserID: u(t, 1), Weight: 1},
				{UserID: u(t, 2), Weight: 1},
				{UserID: u(t, 3), Weight: 1},
			},
			want: map[uuid.UUID]int64{u(t, 1): 34, u(t, 2): 33, u(t, 3): 33},
		},
		{
			name:  "weighted-remainders",
			total: 1000,
			weights: []Weight{
				{UserID: u(t, 1), Weight: 3333},
				{UserID: u(t, 2), Weight: 3333},
				{UserID: u(t, 3), Weight: 3334},
			},
			want: map[uuid.UUID]int64{u(t, 1): 333, u(t, 2): 333, u(t, 3): 334},
		},
		{
			name:  "zero-total-keeps-participants",
			total: 0,
			weights: []Weight{
				{UserID: u(t, 1), Weight: 5},
				{UserID: u(t, 2), Weight: 0},
			},
			want: map[uuid.UUID]int64{u(t, 1): 0, u(t, 2): 0},
		},
		{
			name:  "max-total-and-max-weight-single",
			total: 999_999_999_999,
			weights: []Weight{
				{UserID: u(t, 1), Weight: 1_000_000},
			},
			want: map[uuid.UUID]int64{u(t, 1): 999_999_999_999},
		},
		{
			name:  "max-total-max-weights-three-way",
			total: 999_999_999_999,
			weights: []Weight{
				{UserID: u(t, 1), Weight: 1_000_000},
				{UserID: u(t, 2), Weight: 1_000_000},
				{UserID: u(t, 3), Weight: 1_000_000},
			},
			want: map[uuid.UUID]int64{
				u(t, 1): 333_333_333_333,
				u(t, 2): 333_333_333_333,
				u(t, 3): 333_333_333_333,
			},
		},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			got, err := Allocate(tc.total, tc.weights)
			if err != nil {
				t.Fatalf("Allocate() error = %v", err)
			}
			if !reflect.DeepEqual(got, tc.want) {
				t.Fatalf("Allocate() = %v, want %v", got, tc.want)
			}
		})
	}
}

func TestAllocateValidatesInputs(t *testing.T) {
	cases := []struct {
		name    string
		total   int64
		weights []Weight
	}{
		{name: "negative-total", total: -1, weights: []Weight{{UserID: u(t, 1), Weight: 1}}},
		{name: "total-above-max", total: 1_000_000_000_000, weights: []Weight{{UserID: u(t, 1), Weight: 1}}},
		{name: "no-weights", total: 100, weights: nil},
		{name: "negative-weight", total: 100, weights: []Weight{{UserID: u(t, 1), Weight: -1}, {UserID: u(t, 2), Weight: 2}}},
		{name: "weight-above-max", total: 100, weights: []Weight{{UserID: u(t, 1), Weight: 1_000_001}}},
		{name: "all-zero-weights", total: 100, weights: []Weight{{UserID: u(t, 1), Weight: 0}}},
		{name: "duplicate-user", total: 100, weights: []Weight{{UserID: u(t, 1), Weight: 1}, {UserID: u(t, 1), Weight: 1}}},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			got, err := Allocate(tc.total, tc.weights)
			if !errors.Is(err, ErrInvalidSplit) {
				t.Fatalf("Allocate() error = %v, want ErrInvalidSplit", err)
			}
			if got != nil {
				t.Fatalf("Allocate() result = %v, want nil", got)
			}
		})
	}
}

func TestAllocateInternalGuards(t *testing.T) {
	if q, r, err := mulDivMod(10, 3, 4); err != nil || q != 7 || r != 2 {
		t.Fatalf("mulDivMod(10,3,4) = %d,%d,%v; want 7,2,nil", q, r, err)
	}
	if _, _, err := mulDivMod(-1, 1, 1); !errors.Is(err, ErrInvalidSplit) {
		t.Fatalf("mulDivMod negative error = %v, want ErrInvalidSplit", err)
	}
	if _, _, err := mulDivMod(1, 1, 0); !errors.Is(err, ErrInvalidSplit) {
		t.Fatalf("mulDivMod zero divisor error = %v, want ErrInvalidSplit", err)
	}
	if _, _, err := mulDivMod(math.MaxInt64, math.MaxInt64, 1); !errors.Is(err, ErrInvalidSplit) {
		t.Fatalf("mulDivMod high-word overflow error = %v, want ErrInvalidSplit", err)
	}
	if _, _, err := mulDivMod(math.MaxInt64, 2, 1); !errors.Is(err, ErrInvalidSplit) {
		t.Fatalf("mulDivMod low-word overflow error = %v, want ErrInvalidSplit", err)
	}
	if _, err := allocateUnchecked(math.MaxInt64, []Weight{{UserID: u(t, 1), Weight: 2}}); !errors.Is(err, ErrInvalidSplit) {
		t.Fatalf("allocateUnchecked overflow error = %v, want ErrInvalidSplit", err)
	}
}

func TestRecomputeGuards(t *testing.T) {
	declared := map[uuid.UUID]int64{u(t, 1): 10}
	if _, err := recompute(10, []Weight{{UserID: u(t, 1), Weight: 0}}, declared); !errors.Is(err, ErrInvalidSplit) {
		t.Fatalf("recompute allocation error = %v, want ErrInvalidSplit", err)
	}
	if _, err := recompute(10, []Weight{{UserID: u(t, 1), Weight: 1}, {UserID: u(t, 2), Weight: 1}}, declared); !errors.Is(err, ErrAllocationMismatch) {
		t.Fatalf("recompute length mismatch error = %v, want ErrAllocationMismatch", err)
	}
	wrongKey := map[uuid.UUID]int64{u(t, 1): 5, u(t, 3): 5}
	if _, err := recompute(10, []Weight{{UserID: u(t, 1), Weight: 1}, {UserID: u(t, 2), Weight: 1}}, wrongKey); !errors.Is(err, ErrAllocationMismatch) {
		t.Fatalf("recompute key mismatch error = %v, want ErrAllocationMismatch", err)
	}
}

type splitVectorFile struct {
	Version int               `json:"version"`
	Members []string          `json:"members"`
	Cases   []splitVectorCase `json:"cases"`
}

type splitVectorCase struct {
	Name   string `json:"name"`
	Mode   string `json:"mode"`
	Total  int64  `json:"total"`
	Inputs []struct {
		UserID      string `json:"user_id"`
		Weight      *int64 `json:"weight"`
		AmountMinor *int64 `json:"amount_minor"`
	} `json:"inputs"`
	Expected map[string]int64 `json:"expected"`
}

func TestCanonicalSplitSharedVectors(t *testing.T) {
	data, err := os.ReadFile("testdata/split-vectors.json")
	if err != nil {
		t.Fatalf("read split vectors: %v", err)
	}
	var vectors splitVectorFile
	if err := json.Unmarshal(data, &vectors); err != nil {
		t.Fatalf("parse split vectors: %v", err)
	}
	if vectors.Version != 1 {
		t.Fatalf("vectors version = %d, want 1", vectors.Version)
	}
	if len(vectors.Members) != 4 {
		t.Fatalf("vectors members = %d, want 4", len(vectors.Members))
	}
	if len(vectors.Cases) == 0 {
		t.Fatal("vectors contain no cases")
	}
	for _, tc := range vectors.Cases {
		t.Run(tc.Name, func(t *testing.T) {
			mode := SplitMode(tc.Mode)
			expected := make(map[uuid.UUID]int64, len(tc.Expected))
			for rawID, amount := range tc.Expected {
				expected[uid(t, rawID)] = amount
			}
			inputs := make([]SplitInput, 0, len(tc.Inputs))
			weights := make([]Weight, 0, len(tc.Inputs))
			for _, in := range tc.Inputs {
				id := uid(t, in.UserID)
				switch mode {
				case SplitEqual:
					if in.Weight == nil {
						t.Fatalf("equal input %s missing weight", in.UserID)
					}
					inputs = append(inputs, SplitInput{UserID: id, AmountMinor: expected[id]})
					weights = append(weights, Weight{UserID: id, Weight: *in.Weight})
				case SplitPercent, SplitShares:
					if in.Weight == nil {
						t.Fatalf("%s input %s missing weight", tc.Mode, in.UserID)
					}
					inputs = append(inputs, SplitInput{UserID: id, AmountMinor: expected[id], InputValue: ptr(*in.Weight)})
					weights = append(weights, Weight{UserID: id, Weight: *in.Weight})
				case SplitExact:
					if in.AmountMinor == nil {
						t.Fatalf("exact input %s missing amount_minor", in.UserID)
					}
					inputs = append(inputs, SplitInput{UserID: id, AmountMinor: *in.AmountMinor})
				default:
					t.Fatalf("unknown vector mode %q", tc.Mode)
				}
			}
			got, err := CanonicalSplit(mode, tc.Total, inputs)
			if err != nil {
				t.Fatalf("CanonicalSplit(%s) error = %v", tc.Mode, err)
			}
			if !reflect.DeepEqual(got, expected) {
				t.Fatalf("CanonicalSplit(%s) = %v, want %v", tc.Mode, got, expected)
			}
			if mode != SplitExact {
				allocated, err := Allocate(tc.Total, weights)
				if err != nil {
					t.Fatalf("Allocate(%s) error = %v", tc.Mode, err)
				}
				if !reflect.DeepEqual(allocated, expected) {
					t.Fatalf("Allocate(%s) = %v, want %v", tc.Mode, allocated, expected)
				}
			}
		})
	}
}

func TestCanonicalSplitEqual(t *testing.T) {
	a, b := u(t, 1), u(t, 2)
	got, err := CanonicalSplit(SplitEqual, 1000, []SplitInput{
		{UserID: a, AmountMinor: 500},
		{UserID: b, AmountMinor: 500},
	})
	if err != nil {
		t.Fatalf("CanonicalSplit(equal) error = %v", err)
	}
	want := map[uuid.UUID]int64{a: 500, b: 500}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("CanonicalSplit(equal) = %v, want %v", got, want)
	}
	if _, err := CanonicalSplit(SplitEqual, 1000, []SplitInput{
		{UserID: a, AmountMinor: 501},
		{UserID: b, AmountMinor: 499},
	}); !errors.Is(err, ErrAllocationMismatch) {
		t.Fatalf("equal mismatch error = %v, want ErrAllocationMismatch", err)
	}
	if _, err := CanonicalSplit(SplitEqual, 1000, []SplitInput{
		{UserID: a, AmountMinor: 1000, InputValue: ptr(1)},
	}); !errors.Is(err, ErrInvalidSplit) {
		t.Fatalf("equal input_value error = %v, want ErrInvalidSplit", err)
	}
}

func TestCanonicalSplitPercent(t *testing.T) {
	a, b, c := u(t, 1), u(t, 2), u(t, 3)
	got, err := CanonicalSplit(SplitPercent, 1000, []SplitInput{
		{UserID: a, AmountMinor: 333, InputValue: ptr(3333)},
		{UserID: b, AmountMinor: 333, InputValue: ptr(3333)},
		{UserID: c, AmountMinor: 334, InputValue: ptr(3334)},
	})
	if err != nil {
		t.Fatalf("CanonicalSplit(percent) error = %v", err)
	}
	want := map[uuid.UUID]int64{a: 333, b: 333, c: 334}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("CanonicalSplit(percent) = %v, want %v", got, want)
	}
	if _, err := CanonicalSplit(SplitPercent, 1000, []SplitInput{
		{UserID: a, AmountMinor: 334, InputValue: ptr(3333)},
		{UserID: b, AmountMinor: 333, InputValue: ptr(3333)},
		{UserID: c, AmountMinor: 333, InputValue: ptr(3334)},
	}); !errors.Is(err, ErrAllocationMismatch) {
		t.Fatalf("percent mismatch error = %v, want ErrAllocationMismatch", err)
	}
	invalid := []struct {
		name   string
		inputs []SplitInput
	}{
		{name: "missing-input-value", inputs: []SplitInput{{UserID: a, AmountMinor: 1000}, {UserID: b, AmountMinor: 0, InputValue: ptr(10000)}}},
		{name: "negative-input-value", inputs: []SplitInput{{UserID: a, AmountMinor: 0, InputValue: ptr(-1)}, {UserID: b, AmountMinor: 1000, InputValue: ptr(10001)}}},
		{name: "input-value-above-max", inputs: []SplitInput{{UserID: a, AmountMinor: 1000, InputValue: ptr(10001)}, {UserID: b, AmountMinor: 0, InputValue: ptr(0)}}},
		{name: "sum-below-10000", inputs: []SplitInput{{UserID: a, AmountMinor: 1000, InputValue: ptr(5000)}, {UserID: b, AmountMinor: 0, InputValue: ptr(4999)}}},
		{name: "sum-above-10000", inputs: []SplitInput{{UserID: a, AmountMinor: 1000, InputValue: ptr(5000)}, {UserID: b, AmountMinor: 0, InputValue: ptr(5001)}}},
	}
	for _, tc := range invalid {
		t.Run(tc.name, func(t *testing.T) {
			if _, err := CanonicalSplit(SplitPercent, 1000, tc.inputs); !errors.Is(err, ErrInvalidSplit) {
				t.Fatalf("CanonicalSplit(percent) error = %v, want ErrInvalidSplit", err)
			}
		})
	}
}

func TestCanonicalSplitShares(t *testing.T) {
	a, b, c := u(t, 1), u(t, 2), u(t, 3)
	got, err := CanonicalSplit(SplitShares, 100, []SplitInput{
		{UserID: a, AmountMinor: 0, InputValue: ptr(0)},
		{UserID: b, AmountMinor: 50, InputValue: ptr(1)},
		{UserID: c, AmountMinor: 50, InputValue: ptr(1)},
	})
	if err != nil {
		t.Fatalf("CanonicalSplit(shares) error = %v", err)
	}
	want := map[uuid.UUID]int64{a: 0, b: 50, c: 50}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("CanonicalSplit(shares) = %v, want %v", got, want)
	}
	if _, err := CanonicalSplit(SplitShares, 100, []SplitInput{
		{UserID: a, AmountMinor: 34, InputValue: ptr(1)},
		{UserID: b, AmountMinor: 33, InputValue: ptr(1)},
		{UserID: c, AmountMinor: 32, InputValue: ptr(1)},
	}); !errors.Is(err, ErrAllocationMismatch) {
		t.Fatalf("shares mismatch error = %v, want ErrAllocationMismatch", err)
	}
	got, err = CanonicalSplit(SplitShares, 100, []SplitInput{
		{UserID: a, AmountMinor: 50, InputValue: ptr(1_000_000)},
		{UserID: b, AmountMinor: 50, InputValue: ptr(1_000_000)},
	})
	if err != nil {
		t.Fatalf("CanonicalSplit(shares max input) error = %v", err)
	}
	if got[a] != 50 || got[b] != 50 {
		t.Fatalf("CanonicalSplit(shares max input) = %v, want a=50 b=50", got)
	}
	invalid := []struct {
		name   string
		inputs []SplitInput
	}{
		{name: "missing-input-value", inputs: []SplitInput{{UserID: a, AmountMinor: 100}, {UserID: b, AmountMinor: 0, InputValue: ptr(1)}}},
		{name: "negative-input-value", inputs: []SplitInput{{UserID: a, AmountMinor: 0, InputValue: ptr(-1)}, {UserID: b, AmountMinor: 100, InputValue: ptr(2)}}},
		{name: "input-value-above-max", inputs: []SplitInput{{UserID: a, AmountMinor: 100, InputValue: ptr(1_000_001)}}},
		{name: "all-zero-input-values", inputs: []SplitInput{{UserID: a, AmountMinor: 0, InputValue: ptr(0)}, {UserID: b, AmountMinor: 0, InputValue: ptr(0)}}},
	}
	for _, tc := range invalid {
		t.Run(tc.name, func(t *testing.T) {
			if _, err := CanonicalSplit(SplitShares, 100, tc.inputs); !errors.Is(err, ErrInvalidSplit) {
				t.Fatalf("CanonicalSplit(shares) error = %v, want ErrInvalidSplit", err)
			}
		})
	}
}

func TestCanonicalSplitExact(t *testing.T) {
	a, b := u(t, 1), u(t, 2)
	got, err := CanonicalSplit(SplitExact, 1000, []SplitInput{
		{UserID: a, AmountMinor: 400},
		{UserID: b, AmountMinor: 600},
	})
	if err != nil {
		t.Fatalf("CanonicalSplit(exact) error = %v", err)
	}
	want := map[uuid.UUID]int64{a: 400, b: 600}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("CanonicalSplit(exact) = %v, want %v", got, want)
	}
	got, err = CanonicalSplit(SplitExact, 0, []SplitInput{
		{UserID: a, AmountMinor: 0},
		{UserID: b, AmountMinor: 0},
	})
	if err != nil {
		t.Fatalf("CanonicalSplit(exact zero) error = %v", err)
	}
	if got[a] != 0 || got[b] != 0 {
		t.Fatalf("CanonicalSplit(exact zero) = %v, want zeros", got)
	}
	mismatch := []struct {
		name     string
		total    int64
		inputs   []SplitInput
		sentinel error
	}{
		{
			name:     "sum-below-total",
			total:    1000,
			inputs:   []SplitInput{{UserID: a, AmountMinor: 400}, {UserID: b, AmountMinor: 599}},
			sentinel: ErrAllocationMismatch,
		},
		{
			name:     "sum-above-total",
			total:    1000,
			inputs:   []SplitInput{{UserID: a, AmountMinor: 600}, {UserID: b, AmountMinor: 401}},
			sentinel: ErrAllocationMismatch,
		},
		{
			name:     "single-amount-above-total",
			total:    1000,
			inputs:   []SplitInput{{UserID: a, AmountMinor: 1001}, {UserID: b, AmountMinor: 0}},
			sentinel: ErrAllocationMismatch,
		},
		{
			name:     "negative-amount",
			total:    1000,
			inputs:   []SplitInput{{UserID: a, AmountMinor: -1}, {UserID: b, AmountMinor: 1001}},
			sentinel: ErrInvalidSplit,
		},
		{
			name:     "input-value-set",
			total:    1000,
			inputs:   []SplitInput{{UserID: a, AmountMinor: 1000, InputValue: ptr(10000)}},
			sentinel: ErrInvalidSplit,
		},
	}
	for _, tc := range mismatch {
		t.Run(tc.name, func(t *testing.T) {
			if _, err := CanonicalSplit(SplitExact, tc.total, tc.inputs); !errors.Is(err, tc.sentinel) {
				t.Fatalf("CanonicalSplit(exact) error = %v, want %v", err, tc.sentinel)
			}
		})
	}
}

func TestCanonicalSplitCommonValidation(t *testing.T) {
	modes := []SplitMode{SplitEqual, SplitExact, SplitPercent, SplitShares}
	a := u(t, 1)
	for _, mode := range modes {
		t.Run(string(mode)+"/no-participants", func(t *testing.T) {
			if _, err := CanonicalSplit(mode, 100, nil); !errors.Is(err, ErrInvalidSplit) {
				t.Fatalf("CanonicalSplit(%s, nil) error = %v, want ErrInvalidSplit", mode, err)
			}
		})
		t.Run(string(mode)+"/duplicate-user", func(t *testing.T) {
			inputs := []SplitInput{
				{UserID: a, AmountMinor: 100},
				{UserID: a, AmountMinor: 0},
			}
			if _, err := CanonicalSplit(mode, 100, inputs); !errors.Is(err, ErrInvalidSplit) {
				t.Fatalf("CanonicalSplit(%s, duplicate) error = %v, want ErrInvalidSplit", mode, err)
			}
		})
		t.Run(string(mode)+"/total-negative", func(t *testing.T) {
			inputs := []SplitInput{{UserID: a, AmountMinor: 0}}
			if _, err := CanonicalSplit(mode, -1, inputs); !errors.Is(err, ErrInvalidSplit) {
				t.Fatalf("CanonicalSplit(%s, -1) error = %v, want ErrInvalidSplit", mode, err)
			}
		})
		t.Run(string(mode)+"/total-above-max", func(t *testing.T) {
			inputs := []SplitInput{{UserID: a, AmountMinor: 0}}
			if _, err := CanonicalSplit(mode, 1_000_000_000_000, inputs); !errors.Is(err, ErrInvalidSplit) {
				t.Fatalf("CanonicalSplit(%s, above max) error = %v, want ErrInvalidSplit", mode, err)
			}
		})
	}
	t.Run("unknown-mode", func(t *testing.T) {
		inputs := []SplitInput{{UserID: a, AmountMinor: 100}}
		if _, err := CanonicalSplit(SplitMode("bogus"), 100, inputs); !errors.Is(err, ErrInvalidSplit) {
			t.Fatalf("CanonicalSplit(bogus) error = %v, want ErrInvalidSplit", err)
		}
	})
}

func TestPairwiseNetEmpty(t *testing.T) {
	got := PairwiseNet([]uuid.UUID{u(t, 1), u(t, 2)}, nil, nil)
	if len(got) != 0 {
		t.Fatalf("PairwiseNet(empty) = %v, want empty map", got)
	}
}

func TestPairwiseNetSinglePayer(t *testing.T) {
	a, b, c := u(t, 1), u(t, 2), u(t, 3)
	got := PairwiseNet(
		[]uuid.UUID{a, b, c},
		[]ExpenseLedger{{
			Payers: map[uuid.UUID]int64{a: 1000},
			Splits: map[uuid.UUID]int64{a: 334, b: 333, c: 333},
		}},
		nil,
	)
	want := map[Pair]int64{
		{A: a, B: b}: -333,
		{A: a, B: c}: -333,
	}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("PairwiseNet(single payer) = %v, want %v", got, want)
	}
}

func TestPairwiseNetMultiPayerNestedLoop(t *testing.T) {
	a, b, c := u(t, 1), u(t, 2), u(t, 3)
	expenses := []ExpenseLedger{
		{
			Payers: map[uuid.UUID]int64{a: 15, b: 5},
			Splits: map[uuid.UUID]int64{a: 10, b: 5, c: 5},
		},
		{
			Payers: map[uuid.UUID]int64{a: 1, b: 1, c: 1},
			Splits: map[uuid.UUID]int64{a: 3},
		},
	}
	want := map[Pair]int64{
		{A: a, B: b}: -4, // B owes A 5 from the first expense, A owes B 1 from the second
		{A: a, B: c}: 1,  // A owes C 1 from the second expense
		{A: b, B: c}: -5, // C owes B 5 from the first expense
	}
	got := PairwiseNet([]uuid.UUID{c, a, b}, expenses, nil)
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("PairwiseNet(multi-payer) = %v, want %v", got, want)
	}
	gotReversed := PairwiseNet([]uuid.UUID{b, c, a}, expenses, nil)
	if !reflect.DeepEqual(gotReversed, want) {
		t.Fatalf("PairwiseNet(member permutation) = %v, want %v", gotReversed, want)
	}
}

func TestPairwiseNetSelfConsumptionMatchesCanonicalLoop(t *testing.T) {
	a, b, c := u(t, 1), u(t, 2), u(t, 3)
	got := PairwiseNet(
		[]uuid.UUID{a, b, c},
		[]ExpenseLedger{{
			Payers: map[uuid.UUID]int64{a: 15, b: 5},
			Splits: map[uuid.UUID]int64{a: 10, b: 5, c: 5},
		}},
		nil,
	)
	want := map[Pair]int64{
		{A: a, B: b}: -5,
		{A: b, B: c}: -5,
	}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("PairwiseNet(self consumption) = %v, want %v", got, want)
	}
}

func TestPairwiseNetSettlementsAndReversal(t *testing.T) {
	a, b := u(t, 1), u(t, 2)
	expense := ExpenseLedger{
		Payers: map[uuid.UUID]int64{b: 500},
		Splits: map[uuid.UUID]int64{a: 500},
	}
	got := PairwiseNet([]uuid.UUID{a, b}, []ExpenseLedger{expense}, []SettlementLedger{
		{From: a, To: b, AmountMinor: 200},
	})
	want := map[Pair]int64{{A: a, B: b}: 300}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("PairwiseNet(partial settlement) = %v, want %v", got, want)
	}
	got = PairwiseNet([]uuid.UUID{a, b}, []ExpenseLedger{expense}, []SettlementLedger{
		{From: b, To: a, AmountMinor: 800},
	})
	want = map[Pair]int64{{A: a, B: b}: 1300}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("PairwiseNet(reversed settlement) = %v, want %v", got, want)
	}
	got = PairwiseNet([]uuid.UUID{a, b}, []ExpenseLedger{expense}, []SettlementLedger{
		{From: a, To: b, AmountMinor: 500},
	})
	if len(got) != 0 {
		t.Fatalf("PairwiseNet(full settlement) = %v, want empty map", got)
	}
	got = PairwiseNet([]uuid.UUID{a, b}, nil, []SettlementLedger{
		{From: b, To: a, AmountMinor: 100},
	})
	want = map[Pair]int64{{A: a, B: b}: 100}
	if !reflect.DeepEqual(got, want) {
		t.Fatalf("PairwiseNet(settlement only) = %v, want %v", got, want)
	}
	got = PairwiseNet([]uuid.UUID{a, b}, nil, []SettlementLedger{
		{From: a, To: a, AmountMinor: 100},
	})
	if len(got) != 0 {
		t.Fatalf("PairwiseNet(self settlement) = %v, want empty map", got)
	}
}

func TestPairwiseNetIncludesLedgerParticipantsMissingFromMemberList(t *testing.T) {
	// Regression: B paid 100 for A and C, and A and C each settled 50 to B.
	// B then left the group, so the active member list no longer contains B.
	// The expense edges must still be allocated across its payer/split users so
	// the B-related obligations cancel the settlements and C has zero net.
	a, b, c := u(t, 1), u(t, 2), u(t, 3)
	expenses := []ExpenseLedger{{
		Payers: map[uuid.UUID]int64{b: 100},
		Splits: map[uuid.UUID]int64{a: 50, c: 50},
	}}
	settlements := []SettlementLedger{
		{From: a, To: b, AmountMinor: 50},
		{From: c, To: b, AmountMinor: 50},
	}
	got := PairwiseNet([]uuid.UUID{a, c}, expenses, settlements)
	if len(got) != 0 {
		t.Fatalf("PairwiseNet(active members without departed payer) = %v, want empty map", got)
	}
}

func TestFormat(t *testing.T) {
	cases := []struct {
		minor int64
		code  string
		want  string
	}{
		{minor: 4500, code: "EUR", want: "€45.00"},
		{minor: 0, code: "EUR", want: "€0.00"},
		{minor: 5, code: "EUR", want: "€0.05"},
		{minor: 12, code: "EUR", want: "€0.12"},
		{minor: 12_345_600, code: "EUR", want: "€123,456.00"},
		{minor: -4500, code: "EUR", want: "−€45.00"},
		{minor: 1234, code: "USD", want: "$12.34"},
		{minor: 123_456, code: "USD", want: "$1,234.56"},
		{minor: 3030, code: "GBP", want: "£30.30"},
		{minor: 120_000, code: "INR", want: "₹1,200.00"},
		{minor: 500, code: "JPY", want: "¥500"},
		{minor: 4400, code: "JPY", want: "¥4,400"},
		{minor: -500, code: "JPY", want: "−¥500"},
		{minor: 12_345, code: "KWD", want: "KWD 12.345"},
		{minor: 5250, code: "BHD", want: "BHD 5.250"},
		{minor: 1, code: "CLF", want: "CLF 0.0001"},
		{minor: 12_345, code: "CLF", want: "CLF 1.2345"},
		{minor: 4500, code: "CAD", want: "CA$45.00"},
		{minor: 123_456, code: "AUD", want: "A$1,234.56"},
		{minor: 4500, code: "ZZZ", want: "ZZZ 45.00"},
		{minor: -4500, code: "ZZZ", want: "−ZZZ 45.00"},
		{minor: 4500, code: "CODE", want: "CODE 45.00"},
		{minor: math.MinInt64, code: "USD", want: "−$92,233,720,368,547,758.08"},
	}
	for _, tc := range cases {
		if got := Format(tc.minor, tc.code); got != tc.want {
			t.Errorf("Format(%d, %q) = %q, want %q", tc.minor, tc.code, got, tc.want)
		}
	}
}
